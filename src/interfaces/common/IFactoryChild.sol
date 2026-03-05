// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IFactory}       from "../factory/IFactory.sol";
import {IOwnable}       from "../../interfaces/common/IOwnable.sol";
import {IInitializable} from "../../interfaces/common/IInitializable.sol";
import {IFeeRouter}     from "../../interfaces/feerouter/IFeeRouter.sol";

/// @notice Interface for contracts created by the Factory
interface IFactoryChild is IOwnable, IInitializable {

    // -------------------------------- Errors --------------------------------

    /// @notice If the owner is zero address
    error OwnerCantBeZero();

    /// @notice If the sender is not the factory
    error SenderNotFactory(address sender, address factory);

    /// @notice If the sender is not the factory owner
    error SenderNotFactoryOwner(address sender);

    /// @notice If the sender is not the fee router
    error SenderNotFeeRouter(address sender, address feeRouter);

    // ------------------------- View & pure functions ------------------------

    /// @notice Returns the address of the factory that created the contract
    /// @return The address of the factory
    function factory() external view returns (IFactory);

    /// @notice Returns the fee router
    /// @return The address of the fee router
    function feeRouter() external view returns (IFeeRouter);
}
