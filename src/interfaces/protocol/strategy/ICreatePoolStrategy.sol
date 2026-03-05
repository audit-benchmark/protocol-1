// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../../../interfaces/common/structs.sol";

/// @notice Interface for creating pools and initializing them with liquidity positions
interface ICreatePoolStrategy {

    // -------------------------------- Events --------------------------------

    // placeholder

    // -------------------------------- Errors --------------------------------

    /// @notice If token address is zero
    error TokenZeroAddress();

    /// @notice If fee is too high
    error FeeTooHigh();

    /// @notice If sum of weights is not 100%
    error InvalidWeightSum(uint16 sumRatios);

    /// @notice If pool already exists
    error PoolAlreadyExists();

    // ---------------------- Public & external functions ---------------------

    /// @notice Approves the Uniswap's contracts to take the protocol token and the collateral tokens
    /// @param infos_  The information about the collateral pools
    function approveUniswapIntegration(CollateralInfo[] calldata infos_) external;

    /// @notice Provides initial liquidity to the protocol token with same strategy options as function _increaseLiquidity.
    /// @param amountMint_  The amount to be minted to the owner
    /// @param infos_       The collateral information array
    /// @param transfers_   The amounts of the collateral tokens (for transferring)
    /// @param swaps_       The swap executions passed to uniswap router (for swapping)
    /// @param tokenIn_     The input token (for swapping)
    /// @param amountIn_    The amount of the input token to be swapped into the collaterals (for swapping)
    /// @return pools       The collateral pools
    function initPoolsAndLiquidities(
        uint256 amountMint_,
        CollateralInfo[] calldata infos_,
        uint256[] memory transfers_,
        UniversalRouterParams[] memory swaps_,
        address tokenIn_,
        uint256 amountIn_
    ) external returns (CollateralPool[] memory pools);
}
