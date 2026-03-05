// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";

import {IRolesFactory} from "../../interfaces/factory/IRolesFactory.sol";
import "../../interfaces/common/structs.sol";

/// @notice Defines the available roles for the Factory
abstract contract RolesFactory is IRolesFactory, AccessControl {

    // -------------------------------- State ---------------------------------

    /// @notice Licensor role for creating issuers
    bytes32 public constant ISSUER_CREATOR_ROLE = keccak256("ISSUER_CREATOR_ROLE");

    /// @notice Licensor role for creating partners
    bytes32 public constant PARTNER_CREATOR_ROLE = keccak256("PARTNER_CREATOR_ROLE");

    /// @notice Protocol issuer role for creating protocol tokens
    bytes32 public constant PROTOCOL_ISSUER_ROLE = keccak256("PROTOCOL_ISSUER_ROLE");

    /// @notice Mapping: licensor => licensor's conditions
    mapping(address => LicensorPact) public licensors;

    /// @notice Mapping: issuer => issuer's conditions
    mapping(address => IssuerPact) public issuers;

    // ------------------------------ Constructor -----------------------------
    // wake-disable unchecked-return-value

    /// @notice Grants all the factory roles to the factory owner
    /// @param factoryOwner_  The address of the factory owner
    constructor(address factoryOwner_) {
        // Grant the OZ default admin role
        _grantRole(DEFAULT_ADMIN_ROLE, factoryOwner_);

        // Grant all roles
        _grantRole(ISSUER_CREATOR_ROLE, factoryOwner_);
        _grantRole(PARTNER_CREATOR_ROLE, factoryOwner_);
        _grantRole(PROTOCOL_ISSUER_ROLE, factoryOwner_);
    }

    // wake-enable
    // ------------------------------- Modifiers ------------------------------

    /// @notice Checks if the sender is the factory owner
    modifier onlyFactoryOwner() {
        require(isFactoryOwner(msg.sender), OnlyFactoryOwner());
        _;
    }

    // ---------------------- Public & external functions ---------------------

    /// @inheritdoc IRolesFactory
    function addLicensor(address account_, SubjectMetadata memory metadata_) external
        onlyFactoryOwner
        returns (bool, bool)
    {
        require(bytes(licensors[account_].metadata.name).length == 0, LicensorAlreadyExists());

        licensors[account_] = LicensorPact({
            metadata: metadata_
        });
        return (_grantRole(ISSUER_CREATOR_ROLE, account_), _grantRole(PARTNER_CREATOR_ROLE, account_));
    }

    /// @inheritdoc IRolesFactory
    function addProtocolIssuer(address account_, SubjectMetadata memory metadata_) external
        onlyRole(ISSUER_CREATOR_ROLE)
        returns (bool)
    {
        if (_grantRole(PROTOCOL_ISSUER_ROLE, account_)) {
            issuers[account_] = IssuerPact({
                metadata: metadata_,
                active: true,
                licensor: msg.sender
            });
            return true;
        }
        return false;
    }

    /// @inheritdoc IRolesFactory
    function removeProtocolIssuer(address account_) external
        onlyRole(ISSUER_CREATOR_ROLE)
        returns (bool)
    {
        if (hasRole(DEFAULT_ADMIN_ROLE, msg.sender) || issuers[account_].licensor == msg.sender) {
            _revokeRole(PROTOCOL_ISSUER_ROLE, account_);
            issuers[account_].active = false;
            return true;
        }
        return false;
    }

    /// @inheritdoc AccessControl
    /// @notice Disable renouncing roles
    /// @dev Override of OpenZeppelin's renounceRole function to prevent renouncing roles
    function renounceRole(bytes32 /*role_*/, address /*account_*/) public pure override(AccessControl, IAccessControl) {
        revert RenounceDisabled();
    }

    // ------------------------- View & pure functions ------------------------

    /// @inheritdoc IRolesFactory
    function isFactoryOwner(address account_) public view returns (bool) {
        return hasRole(DEFAULT_ADMIN_ROLE, account_);
    }

    /// @inheritdoc IRolesFactory
    function licensor(address licensor_) external view returns (LicensorPact memory) {
        return licensors[licensor_];
    }

    /// @inheritdoc IRolesFactory
    function issuer(address issuer_) external view returns (IssuerPact memory) {
        return issuers[issuer_];
    }
}
