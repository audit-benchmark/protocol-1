// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../../../interfaces/common/structs.sol";

/// @notice Interface for utility functions - swapping fees into native tokens during fee claiming, managing pool integrations and getting pool state
interface IUtilityStrategy {

    // -------------------------------- Events --------------------------------

    // placeholder

    // -------------------------------- Errors --------------------------------

    // placeholder

    // ---------------------- Public & external functions ---------------------

    /// @notice Refreshes the max approvals for the Uniswap's contracts to take the protocol token and the collateral tokens
    /// @param pools_  The pools to refresh the approvals for
    function refreshUniswapApprovals(CollateralPool[] calldata pools_) external;

    /// @notice Swaps an already transferred amount of protocol tokens into the native tokens
    /// @param nativeToken_          The address of the native token
    /// @param tokenInAmount_        The amount of the protocol tokens to be swapped
    /// @param tokenInBalanceAfter_  The expected amount of the protocol tokens after the swap
    /// @param swap_                 The swap execution passed to uniswap router
    /// @return outputAmount         The amount of the native token received from the swap
    function swapIntoNativeToken(
        address nativeToken_,
        uint256 tokenInAmount_,
        uint256 tokenInBalanceAfter_,
        UniversalRouterParams memory swap_
    ) external returns (uint256 outputAmount);

    /// @notice Gets the state of the pool and the position
    /// @param pool_  The pool to get the state for
    /// @return s_    The state of the pool and the position
    function getPoolState(CollateralPool memory pool_) external view returns (PoolState memory s_);
}
