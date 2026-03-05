// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IOwnable} from "../../interfaces/common/IOwnable.sol";

/// @notice Ancestor for contracts that are owned by a single address
abstract contract Ownable is IOwnable {

    // -------------------------------- State --------------------------------

    /// @inheritdoc IOwnable
    address public override owner;

    // ------------------------------ Initializer -----------------------------

    /// @notice Initializes the Ownable contract
    /// @param owner_  Address of the owner (issuer / operator) of the created contract
    function _initOwnable(address owner_) internal {
        owner = owner_;
    }

    // ------------------------------- Modifiers ------------------------------

    /// @notice Restrict function access only to the owner
    modifier onlyOwner() {
        require(msg.sender == owner, SenderNotOwner(msg.sender, owner));
        _;
    }
}
