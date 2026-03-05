// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {PoolKey}  from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";

/// @notice Library for calculating full range bounds in concentrated liquidity math (Uniswap V3/V4)
library FullRange {

    /// @notice Calculates the minimum and maximum ticks for full range liquidity
    /// @param tickSpacing_  The tick spacing
    /// @return tickLower_   The lower tick
    /// @return tickUpper_   The upper tick
    function getFullRangeTicks(int24 tickSpacing_) internal pure
        returns (int24 tickLower_, int24 tickUpper_)
    {
        tickLower_ = TickMath.minUsableTick(tickSpacing_);
        tickUpper_ = TickMath.maxUsableTick(tickSpacing_);
    }

    /// @notice Calculates the minimum and maximum prices for full range liquidity based on the given ticks
    /// @param tickLower_        The lower tick
    /// @param tickUpper_        The upper tick
    /// @return lowerPriceQX96_  The lower price (in sqrt X96 format)
    /// @return upperPriceQX96_  The upper price (in sqrt X96 format)
    function getFullRangePrices(int24 tickLower_, int24 tickUpper_) internal pure
        returns (uint160 lowerPriceQX96_, uint160 upperPriceQX96_)
    {
        lowerPriceQX96_ = TickMath.getSqrtPriceAtTick(tickLower_);
        upperPriceQX96_ = TickMath.getSqrtPriceAtTick(tickUpper_);
    }
}
