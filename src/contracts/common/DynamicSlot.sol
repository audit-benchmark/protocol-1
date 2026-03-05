// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {StorageSlot}    from "@openzeppelin/contracts/utils/StorageSlot.sol";
import {SlotDerivation} from "@openzeppelin/contracts/utils/SlotDerivation.sol";

import "../../interfaces/common/structs.sol";

/// @notice Library for storing values in unstructured storage
/// @dev Good to avoid storage collisions in implementation / proxy contracts
library DynamicSlot {

    using StorageSlot for bytes32;
    using SlotDerivation for bytes32;

    // ------------------------------- Constants ------------------------------

    /// @notice The namespace used to derive the slots
    string internal constant _DYNAMIC_SLOT_SPACE = "Dyn.Slot.Space";

    // --------------------- Private & internal functions ---------------------

    /// @notice Gets the dynamic address for a given key
    /// @param key_  The key to get the dynamic address for
    /// @return      The dynamic address
    function getDynamic(AddressOf key_) internal view returns (address) {
        return SlotDerivation.erc7201Slot(_DYNAMIC_SLOT_SPACE).deriveMapping(uint256(key_)).getAddressSlot().value;
    }

    /// @notice Sets the dynamic address for a given key
    /// @param key_       The key to set the dynamic address for
    /// @param newValue_  The new value to set
    function setDynamic(AddressOf key_, address newValue_) internal {
        SlotDerivation.erc7201Slot(_DYNAMIC_SLOT_SPACE).deriveMapping(uint256(key_)).getAddressSlot().value = newValue_;
    }
}
