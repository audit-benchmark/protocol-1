// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {DynamicSlot}    from "./DynamicSlot.sol";
import {IInitializable} from "../../interfaces/common/IInitializable.sol";
import "../../interfaces/common/structs.sol";

/// @notice Ancestor for implementation contracts, that need to be initialized and called through delegatecall (proxy)
abstract contract Initializable is IInitializable {

    /// @notice Indicates that the contract is not initialized (default storage value)
    address private constant _NOT_INITIALIZED = address(0);

    /// @notice Indicates that the contract was initialized by the constructor => it is an implementation contract
    address private constant _INITIALIZED_BY_CONSTRUCTOR = address(1);

    /// @notice Indicates that the contract was initialized via the initializer => it is a proxy contract
    address private constant _INITIALIZED_BY_INITIALIZER = address(2);

    using DynamicSlot for AddressOf;

    // ------------------------------ Constructor -----------------------------

    /// @notice Constructor
    constructor() {
        AddressOf.Self.setDynamic(_INITIALIZED_BY_CONSTRUCTOR);
    }

    // ------------------------------- Modifiers ------------------------------

    /// @notice Can only be called if the contract is initialized by proxy
    modifier onlyProxy() {
        address self = AddressOf.Self.getDynamic();
        require(self != _NOT_INITIALIZED, NotInitialized());
        require(self == _INITIALIZED_BY_INITIALIZER, NotProxy());
        _;
    }

    /// @notice Can only be called once and through delegatecall (proxy)
    modifier proxyInitializer() {
        address self = AddressOf.Self.getDynamic();
        require(self != _INITIALIZED_BY_CONSTRUCTOR, NotProxy());
        require(self != _INITIALIZED_BY_INITIALIZER, AlreadyInitialized());
        AddressOf.Self.setDynamic(_INITIALIZED_BY_INITIALIZER);
        _;
    }
}
