// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @notice Immutable state for the factory contract
interface IImmutableState {

    // ------------------------------ Errors ------------------------------

    /// @notice If a zero address is provided where it is not allowed
    error ConstructorZeroAddress();

    // ---------------------- Public & external functions ---------------------

    /// @notice Returns the Uniswap V4 Pool Manager
    function uniswapV4PoolManager() external view returns (address);

    /// @notice Returns the Uniswap V4 Position Manager
    function uniswapV4PositionManager() external view returns (address);

    /// @notice Returns the Uniswap Universal Router
    function uniswapRouter() external view returns (address);

    /// @notice Returns the Uniswap Permit2
    function uniswapPermit2() external view returns (address);
}