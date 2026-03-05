// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @notice Interface for contracts that provide their sender via function `msgSender`
interface IMsgSender {

    /// @notice Returns the address of the sender of the current call
    function msgSender() external view returns (address);
}
