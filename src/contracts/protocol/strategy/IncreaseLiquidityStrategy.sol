// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20}           from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20}        from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {IUniversalRouter} from "@uniswap/universal-router/contracts/interfaces/IUniversalRouter.sol";
import {IPoolManager}     from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {Actions}          from "@uniswap/v4-periphery/src/libraries/Actions.sol";
import {IPositionManager} from "@uniswap/v4-periphery/src/interfaces/IPositionManager.sol";

import {LiquidityStrategy}          from "./common/LiquidityStrategy.sol";
import {LiquidityCalculator}        from "./libraries/LiquidityCalculator.sol";
import {SwapExecutor}               from "./libraries/SwapExecutor.sol";
import {DynamicSlot}                from "../../common/DynamicSlot.sol";
import {IIncreaseLiquidityStrategy} from "../../../interfaces/protocol/strategy/IIncreaseLiquidityStrategy.sol";
import "../../../interfaces/common/structs.sol";

/// @notice Implements increasing the liquidities of all positions the ProtocolToken holds
/// @dev Implementation contract to be delegate-called from ProtocolToken
contract IncreaseLiquidityStrategy is IIncreaseLiquidityStrategy, LiquidityStrategy {

    using SafeERC20 for IERC20;
    using DynamicSlot for AddressOf;
    using SwapExecutor for IUniversalRouter;
    using LiquidityCalculator for IPoolManager;

    // ------------------------------ Constructor -----------------------------

    /// @notice Deploys the decrease liquidity strategy contract and sets the dynamic addresses for the Uniswap V4 contracts
    /// @param addresses_  The addresses of the Uniswap V4 contracts
    constructor(IntegrationAddresses memory addresses_) LiquidityStrategy(addresses_) {}

    // ---------------------- Public & external functions ---------------------

    /// @inheritdoc IIncreaseLiquidityStrategy
    function calculateLiquiditiesIncrease(
        CollateralPool[] memory pools,
        address sender_,
        uint16 mintDiffLimit_,
        uint256[] memory transfers_,
        UniversalRouterParams[] memory swaps_,
        address tokenIn_,
        uint256 amountIn_
    )
        external
        onlyProxy
        returns (uint256 mintedToLPs_, uint256 mintedToUser_, LiquidityCalculator.Params[] memory params_)
    {
        // Cache variables
        bool doSwaps = swaps_.length > 0;

        // Either swaps or transfers must be provided
        require(
            (transfers_.length == 0 && swaps_.length == pools.length) ||
            (transfers_.length == pools.length && swaps_.length == 0),
            LengthMismatchOfParams()
        );

        // 1) Take the input tokens from the sender, prepare params for dividing it into individual LPs
        uint256 remainingAmountCounter;
        uint256 inputBalanceOffset;
        IUniversalRouter router;
        IPoolManager poolManager = IPoolManager(AddressOf.IPoolManager.getDynamic());
        if (doSwaps) {
            // Save the initial offset and take the input tokens
            router = IUniversalRouter(AddressOf.IUniversalRouter.getDynamic());
            remainingAmountCounter = amountIn_; // tracks the remaining amount (after each swap)
            inputBalanceOffset = IERC20(tokenIn_).balanceOf(address(this));
            IERC20(tokenIn_).safeTransferFrom(sender_, address(this), amountIn_);
            _approveTokenFor(tokenIn_, amountIn_, address(router));
        }
        params_ = new LiquidityCalculator.Params[](pools.length);

        // 2) Perform the swaps and calculate the parameters for the liquidity increase
        for (uint256 i; i < pools.length; i++) {
            address collateralToken = _getCollateralToken(pools[i].poolKey, pools[i].token0IsProtocolToken);

            // 2.1) Obtain and approve the collateral tokens
            uint256 collateralReceived;
            if (doSwaps) {
                // 2.1.1) Calculate the weighted amount for the swap
                uint256 amountToSwap;
                if (i == pools.length - 1) { // if last iteration
                    amountToSwap = remainingAmountCounter; // use the remaining input amount
                } else {
                    // Precision loss here is fine - see above
                    // wake-disable-next-line divide-before-multiply
                    amountToSwap = (amountIn_ * pools[i].weightBps) / Const.BPS_DENOMINATOR;
                }
                remainingAmountCounter -= amountToSwap;

                // 2.1.2) Execute the swap while verifying the spent amount - only exactly `amountToSwap` can be spent
                uint256 tokenInBalanceAfter = remainingAmountCounter + inputBalanceOffset;
                collateralReceived = router.swapExactInputByPath(
                    tokenIn_, collateralToken, amountToSwap, tokenInBalanceAfter, swaps_[i]
                );
            } else {
                // 2.1.3) Transfer the collateral tokens from the sender to the contract
                IERC20(collateralToken).safeTransferFrom(sender_, address(this), transfers_[i]);
                collateralReceived = transfers_[i];
            }

            // 2.2) Calculate the parameters for the liquidity increase
            if (pools[i].token0IsProtocolToken) {
                // token0 = protocol token, so we calculate from token1, but we add token0
                params_[i] = poolManager.getLiquidityFromToken1(pools[i], collateralReceived, true);
                mintedToLPs_ += params_[i].token0Amount;
            } else {
                // token1 = protocol token, so we calculate from token0, but we add token1
                params_[i] = poolManager.getLiquidityFromToken0(pools[i], collateralReceived, true);
                mintedToLPs_ += params_[i].token1Amount;
            }
        }

        // 3) Calculate the amount of protocol tokens for user
        remainingAmountCounter = mintedToLPs_; // we will divide the real minted by weight

        for (uint256 i; i < pools.length; i++) {

            // 3.1) Calculate the mint amount if we would use the defined weight
            uint256 weightedMint;
            if (i == pools.length - 1) { // if last iteration
                weightedMint = remainingAmountCounter; // use the remaining input amount
            } else {
                // Precision loss here is fine - see above
                // wake-disable-next-line divide-before-multiply
                weightedMint = (mintedToLPs_ * pools[i].weightBps) / Const.BPS_DENOMINATOR;
            }
            remainingAmountCounter -= weightedMint;

            // 3.2) Get the actual minted amount for
            uint256 mintedToSingleLP = pools[i].token0IsProtocolToken ? params_[i].token0Amount : params_[i].token1Amount;

            // 3.3) Verify the difference between the actual minted and the minted by weight is within the limit
            uint256 nominalDifference;
            if (mintedToSingleLP > weightedMint) {
                nominalDifference = mintedToSingleLP - weightedMint;
                mintedToUser_ += weightedMint; // we give user the smaller amount
            } else {
                nominalDifference = weightedMint - mintedToSingleLP;
                mintedToUser_ += mintedToSingleLP; // we give user the smaller amount
            }
            uint256 mintRelativeDiff = (nominalDifference * Const.BPS_DENOMINATOR) / weightedMint;
            require(mintRelativeDiff < mintDiffLimit_, LiquidityCalculator.LPDifferenceExceeded(mintRelativeDiff, mintDiffLimit_));
        }

        return (mintedToLPs_, mintedToUser_, params_);
    }

    /// @inheritdoc IIncreaseLiquidityStrategy
    function executeLiquiditiesIncrease(
        CollateralPool[] memory pools_,
        LiquidityCalculator.Params[] memory p_
    )
        external
        onlyProxy
    {
        IPositionManager positionManager = IPositionManager(AddressOf.IPositionManager.getDynamic());

        for (uint256 i; i < pools_.length; i++) {
            _increaseLiquidity(positionManager, pools_[i], p_[i]);
        }
    }

    // --------------------------- Private functions --------------------------

    /// @notice Increases the full range liquidity by adding tokens to the position (defined by the tokenId) on already initialized pool
    /// @dev Pull rewards must be called before increasing the liquidity, otherwise the rewards will be automatically spent for the increase
    /// @param positionManager_  The position manager to increase the liquidity on
    /// @param pool_             The pool to increase the liquidity on
    /// @param p_                The parameters for the liquidity increase
    /// @dev based on the guide:  https://docs.uniswap.org/contracts/v4/guides/position-manager#increasing-liquidity
    function _increaseLiquidity(IPositionManager positionManager_, CollateralPool memory pool_, LiquidityCalculator.Params memory p_) private {
        // Specify actions to be executed, prepare params for them
        bytes memory actions = abi.encodePacked(uint8(Actions.INCREASE_LIQUIDITY), uint8(Actions.SETTLE_PAIR));
        bytes[] memory params = new bytes[](2);

        // Parameters for INCREASE_LIQUIDITY - tokenId, liquidity, amount0Max, amount1Max, hookData
        params[0] = abi.encode(pool_.tokenId, p_.liquidity, p_.token0Amount, p_.token1Amount, "");

        // Parameters for SETTLE_PAIR - currency0, currency1
        params[1] = abi.encode(pool_.poolKey.currency0, pool_.poolKey.currency1);

        // @note OK: PositionManager is set by the factory
        // wake-disable-next-line reentrancy
        positionManager_.modifyLiquidities(abi.encode(actions, params), block.timestamp);

        (uint256 tokenAmount, uint256 collateralAmount) = _getTokenAmounts(p_.token0Amount, p_.token1Amount, pool_.token0IsProtocolToken);
        emit LiquidityIncreased(address(this), tokenAmount, _getCollateralToken(pool_.poolKey, pool_.token0IsProtocolToken), collateralAmount);
    }
}
