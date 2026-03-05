// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @notice Interface for contracts that can be paused
interface IPausable {

    // ---------------------- Public & external functions ---------------------

    /// @notice Pauses the protocol token in case of emergency
    function pause() external;

    /// @notice Unpauses the protocol token in case of emergency
    function unpause() external;

    // ------------------------- View & pure functions ------------------------

    /// @notice Returns true if the protocol token is paused, false otherwise
    function paused() external view returns (bool);
}
