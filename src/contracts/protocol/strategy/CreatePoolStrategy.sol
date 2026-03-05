// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20}           from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20}        from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Math}             from "@openzeppelin/contracts/utils/math/Math.sol";
import {IUniversalRouter} from "@uniswap/universal-router/contracts/interfaces/IUniversalRouter.sol";
import {Currency}         from "@uniswap/v4-core/src/types/Currency.sol";
import {IHooks}           from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {Actions}          from "@uniswap/v4-periphery/src/libraries/Actions.sol";
import {IPositionManager} from "@uniswap/v4-periphery/src/interfaces/IPositionManager.sol";
import {LiquidityAmounts} from "@uniswap/v3-periphery/contracts/libraries/LiquidityAmounts.sol";

import {Strategy}                   from "./common/Strategy.sol";
import {FullRange}                  from "./libraries/FullRange.sol";
import {SwapExecutor}               from "./libraries/SwapExecutor.sol";
import {PoolKeyHelper}              from "./libraries/PoolKeyHelper.sol";
import {DynamicSlot}                from "../../common/DynamicSlot.sol";
import {IProtocolHook}                 from "../../../interfaces/protocol/IProtocolHook.sol";
import {ICreatePoolStrategy}        from "../../../interfaces/protocol/strategy/ICreatePoolStrategy.sol";
import {IIncreaseLiquidityStrategy} from "../../../interfaces/protocol/strategy/IIncreaseLiquidityStrategy.sol";
import "../../../interfaces/common/structs.sol";

/// @notice Implements creating pools and initializing them with liquidity positions
/// @dev Implementation contract to be delegate-called from ProtocolToken
contract CreatePoolStrategy is ICreatePoolStrategy, Strategy {

    using SafeERC20 for IERC20;
    using DynamicSlot for AddressOf;
    using SwapExecutor for IUniversalRouter;

    // ------------------------------ Constructor -----------------------------

    /// @notice Deploys the create pool strategy contract and sets the dynamic addresses for the Uniswap V4 contracts
    /// @param addresses_  The addresses of the Uniswap V4 contracts
    constructor(IntegrationAddresses memory addresses_) Strategy(addresses_) {}

    // ---------------------- Public & external functions ---------------------

    /// @inheritdoc ICreatePoolStrategy
    function approveUniswapIntegration(CollateralInfo[] calldata infos_) external
        onlyProxy
    {
        address router = AddressOf.IUniversalRouter.getDynamic();
        address posMan = AddressOf.IPositionManager.getDynamic();

        // Approve the protocol token
        _approveTokenFor(address(this), type(uint256).max, posMan);

        for (uint256 i; i < infos_.length; i++) {
            // Approve all the collateral tokens
            address collateralToken = infos_[i].token;
            _approveTokenFor(collateralToken, type(uint256).max, router);
            _approveTokenFor(collateralToken, type(uint256).max, posMan);
        }
    }

    /// @inheritdoc ICreatePoolStrategy
    function initPoolsAndLiquidities(
        uint256 amountMint_,
        CollateralInfo[] calldata infos_,
        uint256[] memory transfers_,
        UniversalRouterParams[] memory swaps_,
        address tokenIn_,
        uint256 amountIn_
    )
        external
        onlyProxy
        returns (CollateralPool[] memory pools)
    {
        // Prepare variables
        bool doSwaps = swaps_.length > 0;
        pools = new CollateralPool[](infos_.length);

        // Either swaps or transfers must be provided
        require(
            (transfers_.length == 0 && swaps_.length == pools.length) ||
            (transfers_.length == pools.length && swaps_.length == 0),
            LengthMismatchOfParams()
        );

        require(pools.length <= Const.MAX_COLLATERAL_POOLS, LengthMismatchOfParams());

        // Verify total weight is 100%
        uint16 sumRatios;
        for (uint256 i; i < pools.length; i++) {
            // Non-wrapped native token is not supported to be part of the protocol
            require(infos_[i].token != address(0),    TokenZeroAddress());
            require(infos_[i].uniLpFee <= Const.MAX_FEE,    FeeTooHigh());
            sumRatios += infos_[i].weightBps;
        }
        require(sumRatios == Const.BPS_DENOMINATOR, InvalidWeightSum(sumRatios));
        uint256 inputBalanceOffset;
        IUniversalRouter router;
        if (doSwaps) {
            // Save the initial offset and take the input tokens
            router = IUniversalRouter(AddressOf.IUniversalRouter.getDynamic());
            inputBalanceOffset = IERC20(tokenIn_).balanceOf(address(this));
            IERC20(tokenIn_).safeTransferFrom(msg.sender, address(this), amountIn_);
            _approveTokenFor(tokenIn_, amountIn_, address(router));
        }

        // Prepare variables for the loop
        uint256 remainingInputAmount = amountIn_; // tracks the remaining amount (after each swap)
        uint256 remainingProtocolAmount = amountMint_; // tracks the remaining protocol amount
        uint256[] memory collateralsReceived = new uint256[](infos_.length);
        uint256[] memory protocolAmounts        = new uint256[](infos_.length);
        address protocolHook = AddressOf.IProtocolHook.getDynamic();

        // Initialize the pools with the infos
        for (uint256 i; i < pools.length; i++) {

            // 1) Obtain the collateral tokens
            if (doSwaps) {
                uint256 amountToSwap;
                if (i == pools.length - 1) { // if last iteration
                    amountToSwap = remainingInputAmount; // use the remaining input amount
                } else {
                    // Precision loss here is fine - see above
                    // wake-disable-next-line divide-before-multiply
                    amountToSwap = (amountIn_ * infos_[i].weightBps) / Const.BPS_DENOMINATOR;
                }
                remainingInputAmount -= amountToSwap;

                // Execute the swap while verifying the spent amount - only exactly `amountToSwap` can be spent
                uint256 tokenInBalanceAfter = remainingInputAmount + inputBalanceOffset;
                collateralsReceived[i] = router.swapExactInputByPath(
                    tokenIn_, infos_[i].token, amountToSwap, tokenInBalanceAfter, swaps_[i]
                );
            } else {
                // Transfer the collateral tokens from the owner to the contract
                IERC20(infos_[i].token).safeTransferFrom(msg.sender, address(this), transfers_[i]);
                collateralsReceived[i] = transfers_[i];
            }

            // 2) Create the pool key and collateral pool
            {
                (PoolKey memory poolKey, bool token0IsProtocol) = PoolKeyHelper.createPoolKey(address(this), infos_[i].token, infos_[i].uniLpFee, protocolHook);
                pools[i] = CollateralPool(poolKey, token0IsProtocol, infos_[i].weightBps, 0);
            }

            // 3) Calculate the protocol amount
            {
                if (i == pools.length - 1) { // if last iteration
                    protocolAmounts[i] = remainingProtocolAmount; // use the remaining protocol amount
                } else {
                    // Precision loss here is fine - see above
                    // wake-disable-next-line divide-before-multiply
                    protocolAmounts[i] = (amountMint_ * infos_[i].weightBps) / Const.BPS_DENOMINATOR;
                }
                remainingProtocolAmount -= protocolAmounts[i];
            }
        }

        // Allow the pools to be used by the protocol hook
        // @note OK: ProtocolHook is deployed and set by the factory
        // wake-disable-next-line reentrancy
        IProtocolHook(protocolHook).allowPools(pools);

        // Initialize the pool with the liquidity & save tokenId of the minted LP
        {
            IPositionManager positionManager = IPositionManager(AddressOf.IPositionManager.getDynamic());
            for (uint256 i; i < pools.length; i++) {
                pools[i].tokenId = _initPoolAndLiquidity(positionManager, pools[i], protocolAmounts[i], collateralsReceived[i]);
            }
        }

        return pools;
    }

    // --------------------------- Private functions --------------------------

    /// @notice Initializes a pool and mints initial liquidity
    /// @param pool_              The collateral pool to initialize
    /// @param protocolAmount_    The amount of the protocol token
    /// @param collateralAmount_  The amount of the collateral token
    /// @return tokenId_          The tokenId of the minted position
    /// @dev based on the guide:  https://docs.uniswap.org/contracts/v4/quickstart/create-pool#guide-create-a-pool--add-liquidity
    function _initPoolAndLiquidity(IPositionManager positionManager_, CollateralPool memory pool_, uint256 protocolAmount_, uint256 collateralAmount_) private
        returns (uint256 tokenId_)
    {
        // 1) Initialize the pool
        (uint256 token0Amount, uint256 token1Amount) = _sortTokenAmounts(pool_.token0IsProtocolToken, protocolAmount_, collateralAmount_);
        uint160 startPriceQX96 = _calculatePriceQ96(token0Amount, token1Amount);

        // @note OK: PositionManager is set by the factory
        // wake-disable-next-line reentrancy
        int24 currentTick = positionManager_.initializePool(pool_.poolKey, startPriceQX96);
        // If type(int24).max is returned, the pool can't be created
        require(currentTick < type(int24).max, PoolAlreadyExists());

        // 2) Mint liquidity
        // Specify actions to be executed, prepare params for them
        bytes memory actions = abi.encodePacked(uint8(Actions.MINT_POSITION), uint8(Actions.SETTLE_PAIR));
        bytes[] memory params = new bytes[](2);

        (int24 tickLower, int24 tickUpper) = FullRange.getFullRangeTicks(pool_.poolKey.tickSpacing);
        (uint160 lowerPriceQX96, uint160 upperPriceQX96) = FullRange.getFullRangePrices(tickLower, tickUpper);

        uint128 liquidity = LiquidityAmounts.getLiquidityForAmounts(startPriceQX96, lowerPriceQX96, upperPriceQX96, token0Amount, token1Amount);

        // Parameters for MINT_POSITION - PoolKey, tickLower, tickUpper, liquidity, amount0Max, amount1Max, owner, hookData
        params[0] = abi.encode(pool_.poolKey, tickLower, tickUpper, liquidity, token0Amount, token1Amount, address(this), "");

        // Parameters for SETTLE_PAIR - currency0, currency1
        params[1] = abi.encode(pool_.poolKey.currency0, pool_.poolKey.currency1);

        // Save the tokenId of the minted position before the execution
        tokenId_ = positionManager_.nextTokenId();

        // @note OK: PositionManager is set by the factory
        // wake-disable-next-line reentrancy
        positionManager_.modifyLiquidities(abi.encode(actions, params), block.timestamp);

        emit IIncreaseLiquidityStrategy.LiquidityIncreased(address(this), protocolAmount_, _getCollateralToken(pool_.poolKey, pool_.token0IsProtocolToken), collateralAmount_);
    }

    // ---------------------------- Pure functions ----------------------------

    /// @notice Gets the price (in sqrt X96 format) for the pool based on ratio protocol and collateral tokens amounts
    /// @param token0Amount_       The amount of the token0
    /// @param token1Amount_       The amount of the token1
    /// @return currentPriceQX96_  The price calculated from the token amounts (in sqrt X96 format)
    function _calculatePriceQ96(uint256 token0Amount_, uint256 token1Amount_) private pure
        returns (uint160 currentPriceQX96_)
    {
        // Calculate the initial price: floor(sqrt(token1 / token0) * 2^96)
        // https://docs.uniswap.org/contracts/v4/quickstart/create-pool#3-encode-the-initializepool-parameters

        // First calculate the ratio token1/token0
        uint256 ratio = Math.mulDiv(token1Amount_, Const.Q192, token0Amount_);

        // Then take the square root of the ratio
        currentPriceQX96_ = uint160(Math.sqrt(ratio));
    }

    /// @notice Gets the amounts of token0 and token1 based on the token0IsProtocolToken_ parameter
    /// @param token0IsProtocolToken_  Whether the token0 is the protocol token
    /// @param protocolTokenAmount_    The amount of the protocol token
    /// @param collateralTokenAmount_  The amount of the collateral token
    /// @return amount0_               The amount of the token0
    /// @return amount1_               The amount of the token1
    function _sortTokenAmounts(bool token0IsProtocolToken_, uint256 protocolTokenAmount_, uint256 collateralTokenAmount_) private pure
        returns (uint256 amount0_, uint256 amount1_)
    {
        if (token0IsProtocolToken_)
            return (protocolTokenAmount_, collateralTokenAmount_);
        else
            return (collateralTokenAmount_, protocolTokenAmount_);
    }
}
