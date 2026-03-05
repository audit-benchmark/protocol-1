// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @notice Simple interface for contracts that are owned by a single address
interface IOwnable {

    // -------------------------------- Errors --------------------------------

    /// @notice If the sender is not the owner
    error SenderNotOwner(address sender, address owner);

    // ------------------------- View & pure functions ------------------------

    /// @notice Returns the address of the owner (issuer / operator) of the created contract
    /// @return The address of the owner
    function owner() external view returns (address);
}
