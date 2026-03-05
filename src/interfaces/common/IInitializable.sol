// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @notice Ancestor for contracts that are owned by a single address
interface IInitializable {

    // -------------------------------- Errors --------------------------------

    /// @notice If the contract is not initialized
    error InitializeZeroAddress();

    /// @notice If the contract is already initialized
    error AlreadyInitialized();

    /// @notice If the contract is not initialized
    error NotInitialized();

    /// @notice If the contract is not a proxy (must be called with delegatecall)
    error NotProxy();
}
