// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Ownable}       from "../common/Ownable.sol";
import {Initializable} from "../common/Initializable.sol";
import {IFactory}      from "../../interfaces/factory/IFactory.sol";
import {IFactoryChild} from "../../interfaces/common/IFactoryChild.sol";
import {IFeeRouter}    from "../../interfaces/feerouter/IFeeRouter.sol";

/// @notice Ancestor for contracts created by the Factory
abstract contract FactoryChild is IFactoryChild, Ownable, Initializable {

    // -------------------------------- State --------------------------------

    /// @inheritdoc IFactoryChild
    IFactory public override factory;

    /// @inheritdoc IFactoryChild
    IFeeRouter public override feeRouter;

    // ------------------------------ Initializer -----------------------------

    /// @notice Initializes the FactoryChild contract
    /// @param owner_  Address of the owner (issuer / operator) of the created contract
    function _initFactoryChild(address owner_) internal {
        /// @dev Factory requires each contract to be owned by someone
        require(owner_ != address(0), OwnerCantBeZero());
        _initOwnable(owner_);

        IFactory factory_ = _factoryDuringConstruction();
        factory = factory_;
        feeRouter = IFeeRouter(factory_.feeRouter());
    }

    // ------------------------------- Modifiers ------------------------------

    /// @notice Restrict function access only to the factory
    modifier onlyFactory() {
        require(msg.sender == address(factory), SenderNotFactory(msg.sender, address(factory)));
        _;
    }

    /// @notice Restrict function access only to the factory owner
    modifier onlyFactoryOwner() {
        require(factory.isFactoryOwner(msg.sender), SenderNotFactoryOwner(msg.sender));
        _;
    }

    /// @notice Restrict function access only to the fee router
    modifier onlyFeeRouter() {
        require(msg.sender == address(feeRouter), SenderNotFeeRouter(msg.sender, address(feeRouter)));
        _;
    }

    // --------------------- Private & internal functions ---------------------

    /// @notice Returns the factory (msg.sender) during construction
    /// @dev ONLY VALID DURING CONSTRUCTION (if the factory is deploying the contract or calling its initializer)
    /// @return factory_ The factory
    function _factoryDuringConstruction() internal view returns (IFactory) {
        // wake-disable-next-line msg-sender-view-function
        return IFactory(msg.sender);
    }
}
