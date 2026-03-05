// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @dev Library for safe delegatecall operations with proper error handling
library SafeDelegatecall {

    // -------------------------------- Errors --------------------------------

    /// @notice If the delegatecall fails, but no return data is provided
    error DelegatecallUnknownError();

    // -------------------------- Internal functions --------------------------

    /// @notice Delegates a call to a target contract and reverts if it fails
    /// @param target_  The address of the target contract
    /// @param data_    The data to be passed to the target contract
    /// @return result  The result data returned by the target contract
    function safeDelegatecall(address target_, bytes memory data_) internal
        returns (bytes memory result)
    {
        bool success;
        // @audit The target contract must be trusted, otherwise delegatecall is unsafe
        (success, result) = target_.delegatecall(data_);
        if (!success) {
            // Bubble up the revert reason from the delegatecall
            if (result.length > 0) {
                // The result bytes contain the revert reason
                // Memory layout: [length (32 bytes)][actual revert data]
                // We need to forward the actual revert data without the length prefix
                assembly {
                    // Load the length of revert data
                    let dataSize := mload(result)
                    // Revert with the actual error data (skip the 32-byte length prefix)
                    // Using let to avoid direct arithmetic in revert opcode
                    let dataPtr := add(result, 0x20)
                    revert(dataPtr, dataSize)
                }
            } else {
                revert DelegatecallUnknownError(); // if no data are provided, we revert with a generic error
            }
        }
        return result;
    }

    /// @notice Delegates a call to a target contract and reverts if it fails
    /// @param target_  The address of the target contract
    /// @param data_    The data to be passed to the target contract
    /// @dev Usefull for calling functions that don't return anything (or to ignore the return value)
    function safeDelegatecallEmpty(address target_, bytes memory data_) internal {
        // wake-disable-next-line unchecked-return-value
        safeDelegatecall(target_, data_);
    }
}
