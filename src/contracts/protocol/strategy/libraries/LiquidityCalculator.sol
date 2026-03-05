// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {PoolKey}          from "@uniswap/v4-core/src/types/PoolKey.sol";
import {IPoolManager}     from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {StateLibrary}     from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {LiquidityAmounts} from "@uniswap/v3-periphery/contracts/libraries/LiquidityAmounts.sol";

import {FullRange} from "./FullRange.sol";
import "../../../../interfaces/common/structs.sol";

/// @notice Library for calculating token amounts and liquidities in concentrated liquidity math (Uniswap V3/V4)
/// @dev Utilizes the full range bounds from the FullRange library
library LiquidityCalculator {

    using StateLibrary for IPoolManager;

    // ------------------------------- Constants ------------------------------

    /// @dev Liquidity fix value for liquidity, so no reverts are thrown in liquidity calculations
    uint128 private constant _LIQUIDITY_VALUE_FIX = 1;

    /// @dev Liquidity fix value for token amounts, so no reverts are thrown in liquidity calculations
    /// @dev Liquidity is 128 bits => there is 64 bits precision for each token amount
    uint256 private constant _TOKEN_BOUND_FIX = 64; // allows for tiny error in token amounts

    // -------------------------------- Errors --------------------------------

    /// @notice If price is out of range
    error PriceOutOfRange(uint160 currentPriceQX96, uint160 lowerPriceQX96, uint160 upperPriceQX96);

    /// @notice If LP state is too different from the state by weight (in basis points)
    error LPDifferenceExceeded(uint256 actualDiffBps, uint256 limitDiffBps);

    // -------------------------------- Structs -------------------------------

    /// @notice Internal parameters for modifying liquidity
    struct Params {
        uint128 liquidity;
        uint256 token0Amount;
        uint256 token1Amount;
    }

    // ------------------------ Internal view functions -----------------------

    /// @notice Calculates the maximum liquidity, that can be modified with the given amount of the token0
    /// @param poolManager_   The pool manager to get the prices from
    /// @param pool_          The pool to calculate the liquidity for
    /// @param token0Amount_  The amount of the token0
    /// @param increase_      True if the liquidity is being increased, false if it is being decreased
    /// @return p_            The calculated parameters for the liquidity change
    function getLiquidityFromToken0(IPoolManager poolManager_, CollateralPool memory pool_, uint256 token0Amount_, bool increase_) internal view
        returns (LiquidityCalculator.Params memory p_)
    {
        // Get prices of the pool and LP bounds
        (uint160 currentPriceQX96, uint160 lowerPriceQX96, uint160 upperPriceQX96) = getPrices(poolManager_, pool_);

        p_.token0Amount = token0Amount_;
        p_.liquidity = LiquidityAmounts.getLiquidityForAmount0(currentPriceQX96, upperPriceQX96, p_.token0Amount);
        p_.token1Amount = LiquidityAmounts.getAmount1ForLiquidity(lowerPriceQX96, currentPriceQX96, p_.liquidity);

        return _fixLiquidityParams(p_, increase_);
    }

    /// @notice Calculates the maximum liquidity, that can be modified with the given amount of the token1
    /// @param poolManager_   The pool manager to get the prices from
    /// @param pool_          The pool to calculate the liquidity for
    /// @param token1Amount_  The amount of the token1
    /// @param increase_      True if the liquidity is being increased, false if it is being decreased
    /// @return p_            The calculated parameters for the liquidity change
    function getLiquidityFromToken1(IPoolManager poolManager_, CollateralPool memory pool_, uint256 token1Amount_, bool increase_) internal view
        returns (LiquidityCalculator.Params memory p_)
    {
        // Get prices of the pool and LP bounds
        (uint160 currentPriceQX96, uint160 lowerPriceQX96, uint160 upperPriceQX96) = getPrices(poolManager_, pool_);

        p_.token1Amount = token1Amount_;
        p_.liquidity = LiquidityAmounts.getLiquidityForAmount1(lowerPriceQX96, currentPriceQX96, p_.token1Amount);
        p_.token0Amount = LiquidityAmounts.getAmount0ForLiquidity(currentPriceQX96, upperPriceQX96, p_.liquidity);

        return _fixLiquidityParams(p_, increase_);
    }

    /// @notice Gets the current price of a pool and prices at the lower and upper bounds (in sqrt X96 format)
    /// @param poolManager_        The pool manager to get the prices from
    /// @param pool_               The pool to get the prices from
    /// @return currentPriceQX96_  The current price of the pool (in sqrt X96 format)
    /// @return lowerPriceQX96_    The price at the lower bound of the minted LP (in sqrt X96 format)
    /// @return upperPriceQX96_    The price at the upper bound of the minted LP (in sqrt X96 format)
    function getPrices(IPoolManager poolManager_, CollateralPool memory pool_) internal view
        returns (uint160 currentPriceQX96_, uint160 lowerPriceQX96_, uint160 upperPriceQX96_)
    {
        (currentPriceQX96_, , , ) = poolManager_.getSlot0(pool_.poolKey.toId());
        (int24 tickLower, int24 tickUpper) = FullRange.getFullRangeTicks(pool_.poolKey.tickSpacing);
        (lowerPriceQX96_, upperPriceQX96_) = FullRange.getFullRangePrices(tickLower, tickUpper);

        // For the full range, the following should be an invariant
        // However, low liquidity could be problematic - that is why we rather check and revert if it does not hold
        require(lowerPriceQX96_ < currentPriceQX96_, PriceOutOfRange(currentPriceQX96_, lowerPriceQX96_, upperPriceQX96_));
        require(currentPriceQX96_ < upperPriceQX96_, PriceOutOfRange(currentPriceQX96_, lowerPriceQX96_, upperPriceQX96_));
    }

    // ------------------------ Private pure functions ------------------------

    /// @notice Fixes the liquidity parameters for the liquidity change
    /// @param p_         The parameters for the liquidity change
    /// @param increase_  True if the liquidity is being increased, false if it is being decreased
    /// @return p_        The fixed parameters for the liquidity change
    function _fixLiquidityParams(LiquidityCalculator.Params memory p_, bool increase_) private pure
        returns (LiquidityCalculator.Params memory)
    {
        // liquidity is the main value, based on which Uniswap calculates real token0/1 amounts
        // the token0/1 amounts we are providing are just min/max bounds
        if (increase_) {
            // for increase => we make liquidity a bit SMALLER and amounts a bit BIGGER (they are MAX values)
            p_.liquidity -= uint128(_LIQUIDITY_VALUE_FIX);
            p_.token0Amount += (p_.token0Amount >> _TOKEN_BOUND_FIX);
            p_.token1Amount += (p_.token1Amount >> _TOKEN_BOUND_FIX);
        } else {
            // for decrease => we make liquidity a bit BIGGER and amounts a bit SMALLER (they are MIN values)
            p_.liquidity += uint128(_LIQUIDITY_VALUE_FIX);
            p_.token0Amount -= (p_.token0Amount >> _TOKEN_BOUND_FIX);
            p_.token1Amount -= (p_.token1Amount >> _TOKEN_BOUND_FIX);
        }

        return p_;
    }
}
