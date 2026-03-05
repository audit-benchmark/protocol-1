// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {PoolKey}  from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {IHooks}   from "@uniswap/v4-core/src/interfaces/IHooks.sol";

/// @notice Library for creating pool keys for Uniswap V4
library PoolKeyHelper {

    // ------------------------------- Constants ------------------------------

    /// @dev The denominator for the custom fee to ticks conversion
    /// @dev Based on V3 fixed values of fees & tick-spacing
    /// @dev https://support.uniswap.org/hc/en-us/articles/21069524840589-What-is-a-tick-when-providing-liquidity
    uint24 public constant FEE_TO_TICKS_DENOMINATOR = 50;

    /// @dev The smallest tick spacing (1) is used until the fee is <= 0.01% (100 pips)
    uint24 public constant SMALLEST_TICK_SPACING_UNTIL = 100;

    // -------------------------------- Errors --------------------------------

    /// @notice If the protocol token is the same as the collateral token
    error SameTokenTwice(address token_);

    // ------------------------ Internal pure functions -----------------------

    /// @notice Constructs a Uniswap V4 pool key for a given token pair
    /// @param protocolToken_       The protocol token address
    /// @param collateralToken_  The collateral token address
    /// @param fee_              The Uniswap LP fee (in pips, 1000 pips = 0.1%)
    /// @param hook_             The address of hook contract
    /// @return poolKey_         The constructed pool key
    /// @return token0IsProtocolToken_   Whether currency0 is the protocol token
    function createPoolKey(address protocolToken_, address collateralToken_, uint24 fee_, address hook_) internal pure
        returns (PoolKey memory poolKey_, bool token0IsProtocolToken_)
    {
        (Currency currency0, Currency currency1, bool token0IsProtocolToken) = sortTokens(protocolToken_, collateralToken_);

        poolKey_ = PoolKey({
            currency0: currency0,
            currency1: currency1,
            fee: fee_,
            tickSpacing: feeToTickSpacing(fee_),
            hooks: IHooks(hook_)
        });
        token0IsProtocolToken_ = token0IsProtocolToken;
    }

    /// @notice Sorts tokens in ascending order, returns them wrapped in Currency structs
    /// @param protocolToken_       The protocol token
    /// @param collateralToken_  The collateral token
    /// @return currency0_       The token with the lower address value
    /// @return currency1_       The token with the higher address value
    /// @return token0IsProtocolToken_   Whether the token0 is the protocol token
    function sortTokens(address protocolToken_, address collateralToken_) internal pure
        returns (Currency currency0_, Currency currency1_, bool token0IsProtocolToken_)
    {
        if (protocolToken_ < collateralToken_)
            return (Currency.wrap(protocolToken_), Currency.wrap(collateralToken_), true);
        else if (protocolToken_ > collateralToken_)
            return (Currency.wrap(collateralToken_), Currency.wrap(protocolToken_), false);
        else
            revert SameTokenTwice(protocolToken_);
    }

    /// @notice Converts a Uniswap LP fee to a tick spacing
    /// @param fee_           The Uniswap LP fee (in pips, 1000 pips = 0.1%)
    /// @return tickSpacing_  The tick spacing
    function feeToTickSpacing(uint24 fee_) internal pure
        returns (int24 tickSpacing_)
    {
        if (fee_ <= SMALLEST_TICK_SPACING_UNTIL)
            return 1;

        // Precision loss is handled below
        // wake-disable-next-line divide-before-multiply
        tickSpacing_ = int24(fee_ / FEE_TO_TICKS_DENOMINATOR);

        // if the fee is not an exact multiple of the tick spacing, add 1 tick
        if (fee_ % FEE_TO_TICKS_DENOMINATOR != 0)
            tickSpacing_ += 1;
    }
}