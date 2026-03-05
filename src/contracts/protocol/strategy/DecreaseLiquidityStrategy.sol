// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20}           from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20}        from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Math}             from "@openzeppelin/contracts/utils/math/Math.sol";
import {IPoolManager}     from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {Actions}          from "@uniswap/v4-periphery/src/libraries/Actions.sol";
import {IPositionManager} from "@uniswap/v4-periphery/src/interfaces/IPositionManager.sol";
import {LiquidityAmounts} from "@uniswap/v3-periphery/contracts/libraries/LiquidityAmounts.sol";

import {LiquidityStrategy}          from "./common/LiquidityStrategy.sol";
import {LiquidityCalculator}        from "./libraries/LiquidityCalculator.sol";
import {DynamicSlot}                from "../../common/DynamicSlot.sol";
import {IDecreaseLiquidityStrategy} from "../../../interfaces/protocol/strategy/IDecreaseLiquidityStrategy.sol";
import "../../../interfaces/common/structs.sol";

/// @notice Implements decreasing the liquidities of all positions the ProtocolToken holds
/// @dev Implementation contract to be delegate-called from ProtocolToken
contract DecreaseLiquidityStrategy is IDecreaseLiquidityStrategy, LiquidityStrategy {

    using SafeERC20 for IERC20;
    using DynamicSlot for AddressOf;
    using LiquidityCalculator for IPoolManager;

    // ------------------------------ Constructor -----------------------------

    /// @notice Deploys the decrease liquidity strategy contract and sets the dynamic addresses for the Uniswap V4 contracts
    /// @param addresses_  The addresses of the Uniswap V4 contracts
    constructor(IntegrationAddresses memory addresses_) LiquidityStrategy(addresses_) {}

    // ---------------------- Public & external functions ---------------------

    /// @inheritdoc IDecreaseLiquidityStrategy
    function calculateLiquiditiesDecrease(
        CollateralPool[] memory pools_,
        uint256 protocolTotalSupply_,
        uint256 amountIn_,
        uint16 burnDiffLimit_
    )
        external view
        onlyProxy
        returns (uint256 burnedFromLPs_, LiquidityCalculator.Params[] memory params_)
    {
        // 1) Get the token amounts in the positions and their total sum
        uint256 totalProtocolInLPs;
        uint256[] memory actualProtocolInLP = new uint256[](pools_.length); // cache protocol token amounts in the LPs
        IPoolManager poolManager = IPoolManager(AddressOf.IPoolManager.getDynamic());
        {
            IPositionManager positionManager = IPositionManager(AddressOf.IPositionManager.getDynamic());

            for (uint256 i; i < pools_.length; i++) {
                actualProtocolInLP[i] = _getPositionProtocolAmount(poolManager, positionManager, pools_[i]);
                totalProtocolInLPs += actualProtocolInLP[i];
            }
        }

        // 2) Calculate the total amount of protocol tokens to be unlocked, prepare params for dividing it into individual LPs
        // alter amount to burn with `market disbalance coefficient` := totalProtocolInLPs / totalProtocolInMarket
        uint256 totalBurnFromLPs = Math.mulDiv(amountIn_, totalProtocolInLPs, protocolTotalSupply_ - totalProtocolInLPs);
        // in most cases no precision loss (we mint 2x the amount), in worst case we lose precision of 0.5 wei (acknowledged)
        // wake-disable-next-line divide-before-multiply
        uint256 equalDistribution = protocolTotalSupply_ / 2; // := 1/2 of supply in LPs, and 1/2 in users wallet (we mint 2x the amount)
        uint256 remainingAmountByWeight = equalDistribution;
        uint256 remainingAmountToBurn = totalBurnFromLPs;
        params_ = new LiquidityCalculator.Params[](pools_.length);

        // 3) Decrease the liquidity and swap (or transfer) the collaterals for receiver_
        for (uint256 i; i < pools_.length; i++) {

            // 3.1) Calculate the amount of protocol tokens to be unlocked from single LPs and equal distribution
            uint256 burnFromSingleLP; // divided by
            uint256 weightedProtocolInLP; // := protocol tokens in the LPs by weight (if distribution is equal)
            if (i == pools_.length - 1) { // if last iteration
                weightedProtocolInLP = remainingAmountByWeight; // use the remaining amount
                burnFromSingleLP = remainingAmountToBurn;    // use the remaining amount
            } else {
                // Precision loss here is fine - see above
                // wake-disable-next-line divide-before-multiply
                weightedProtocolInLP = (equalDistribution * pools_[i].weightBps) / Const.BPS_DENOMINATOR;
                // wake-disable-next-line divide-before-multiply
                burnFromSingleLP = (totalBurnFromLPs * actualProtocolInLP[i]) / totalProtocolInLPs;
            }
            remainingAmountByWeight -= weightedProtocolInLP;
            remainingAmountToBurn -= burnFromSingleLP;

            // 3.2) Verify the difference between the actual LP state and state by weight is within the limit
            uint256 nominalDifference;
            if (actualProtocolInLP[i] > weightedProtocolInLP) {
                nominalDifference = actualProtocolInLP[i] - weightedProtocolInLP;
            } else {
                nominalDifference = weightedProtocolInLP - actualProtocolInLP[i];
            }
            uint256 burnRelativeDiff = (nominalDifference * Const.BPS_DENOMINATOR) / weightedProtocolInLP;
            require(burnRelativeDiff < burnDiffLimit_, LiquidityCalculator.LPDifferenceExceeded(burnRelativeDiff, burnDiffLimit_));

            // 3.3) Calculate the parameters for the liquidity decrease
            if (pools_[i].token0IsProtocolToken) {
                params_[i] = poolManager.getLiquidityFromToken0(pools_[i], burnFromSingleLP, false);
            } else {
                params_[i] = poolManager.getLiquidityFromToken1(pools_[i], burnFromSingleLP, false);
            }
            burnedFromLPs_ += burnFromSingleLP;
        }

        return (burnedFromLPs_, params_);
    }

    /// @inheritdoc IDecreaseLiquidityStrategy
    function executeLiquiditiesDecrease(
        CollateralPool[] memory pools_,
        LiquidityCalculator.Params[] memory p_,
        address receiver_
    )
        external
        onlyProxy
    {
        IPositionManager positionManager = IPositionManager(AddressOf.IPositionManager.getDynamic());

        for (uint256 i; i < pools_.length; i++) {

            address collateralToken = _getCollateralToken(pools_[i].poolKey, pools_[i].token0IsProtocolToken);
            uint256 collateralBefore = IERC20(collateralToken).balanceOf(address(this));

            _decreaseLiquidity(positionManager, pools_[i], p_[i]);

            uint256 collateralReceived = IERC20(collateralToken).balanceOf(address(this)) - collateralBefore;

            IERC20(collateralToken).safeTransfer(receiver_, collateralReceived);
        }
    }

    // --------------------------- Private functions --------------------------

    /// @notice Decreases the full range liquidity by removing tokens from the position (defined by the tokenId) on already initialized pool
    /// @dev Pull rewards must be called before decreasing the liquidity, otherwise the rewards will be automatically spent for the decrease
    /// @param pool_  The pool to decrease the liquidity on
    /// @param p_     The parameters for the liquidity decrease
    /// @dev based on the guide:  https://docs.uniswap.org/contracts/v4/guides/position-manager#decreasing-liquidity
    function _decreaseLiquidity(IPositionManager positionManager_, CollateralPool memory pool_, LiquidityCalculator.Params memory p_) private {
        // Specify actions to be executed, prepare params for them
        bytes memory actions = abi.encodePacked(uint8(Actions.DECREASE_LIQUIDITY), uint8(Actions.TAKE_PAIR));
        bytes[] memory params = new bytes[](2);

        // Parameters for DECREASE_LIQUIDITY - tokenId, liquidity, amount0Min, amount1Min, hookData
        params[0] = abi.encode(pool_.tokenId, p_.liquidity, p_.token0Amount, p_.token1Amount, "");

        // Parameters for TAKE_PAIR - currency0, currency1, recipient
        params[1] = abi.encode(pool_.poolKey.currency0, pool_.poolKey.currency1, address(this));

        // @note OK: PositionManager is set by the factory
        // wake-disable-next-line reentrancy
        positionManager_.modifyLiquidities(abi.encode(actions, params), block.timestamp);

        (uint256 tokenAmount, uint256 collateralAmount) = _getTokenAmounts(p_.token0Amount, p_.token1Amount, pool_.token0IsProtocolToken);
        emit LiquidityDecreased(address(this), tokenAmount, _getCollateralToken(pool_.poolKey, pool_.token0IsProtocolToken), collateralAmount);
    }

    // ---------------------------- View functions ----------------------------

    /// @notice Gets amount of the protocol tokens in the position
    /// @param pool_  The pool to get the protocol token amount for
    /// @return       The amount of the protocol token in the position
    function _getPositionProtocolAmount(IPoolManager poolManager_, IPositionManager positionManager_, CollateralPool memory pool_) private view
        returns (uint256)
    {
        // Get prices of the pool and LP bounds
        (uint160 currentPriceQX96, uint160 lowerPriceQX96, uint160 upperPriceQX96) = poolManager_.getPrices(pool_);

        // Get the liquidity of the position and calculate the reserves
        uint128 liquidity = positionManager_.getPositionLiquidity(pool_.tokenId);

        // Get the right token amount from the position's liquidity
        if (pool_.token0IsProtocolToken)
            return LiquidityAmounts.getAmount0ForLiquidity(currentPriceQX96, upperPriceQX96, liquidity);
        else
            return LiquidityAmounts.getAmount1ForLiquidity(lowerPriceQX96, currentPriceQX96, liquidity);
    }
}
