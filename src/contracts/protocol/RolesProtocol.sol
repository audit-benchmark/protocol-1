// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";

import {IRolesProtocol}  from "../../interfaces/protocol/IRolesProtocol.sol";
import {FactoryChild} from "../common/FactoryChild.sol";

/// @dev Contract that extends OpenZeppelin's AccessControl with protocol-specific roles
abstract contract RolesProtocol is IRolesProtocol, AccessControl, FactoryChild {
    // -------------------------------- State --------------------------------

    // This is only for Factory

    /// @dev Allows revoking the roles (the factory holds) from other addresses
    bytes32 public constant REVOKE_ROLES_ROLE = keccak256("REVOKE_ROLES_ROLE");

    /// @dev Allows setting the revenue share for the protocol
    bytes32 public constant SET_REVENUE_SHARE_ROLE = keccak256("SET_REVENUE_SHARE_ROLE");


    // Special roles

    /// @dev Allow delegating the roles for the protocol
    bytes32 public constant DELEGATE_ROLES_ROLE = keccak256("DELEGATE_ROLES_ROLE");


    // These are only for Factory and Issuer (the protocol owner)

    /// @dev Allows setting the fees for the protocol
    bytes32 public constant SET_FEES_ROLE = keccak256("SET_FEES_ROLE");

    /// @dev Allows setting the minimum stake threshold for the protocol
    bytes32 public constant SET_MIN_STAKE_THRESHOLD_ROLE = keccak256("SET_MIN_STAKE_THRESHOLD_ROLE");

    /// @dev Allows setting the LP disbalance limit for the protocol
    bytes32 public constant SET_LP_DISBALANCE_LIMIT_ROLE = keccak256("SET_LP_DISBALANCE_LIMIT_ROLE");

    /// @dev Allows setting the max mint for the protocol
    bytes32 public constant SET_MAX_MINT_ROLE = keccak256("SET_MAX_MINT_ROLE");

    /// @dev Allows setting the max burn for the protocol
    bytes32 public constant SET_MAX_BURN_ROLE = keccak256("SET_MAX_BURN_ROLE");

    /// @dev Allows setting the pause for the protocol
    bytes32 public constant SET_PAUSE_ROLE = keccak256("SET_PAUSE_ROLE");


    // These can be delegated

    /// @dev Allows setting the user fee privileges for the protocol
    bytes32 public constant SET_USER_FEE_PRIVILEGES_ROLE = keccak256("SET_USER_FEE_PRIVILEGES_ROLE");

    /// @dev Allows setting the user freeze for the protocol
    bytes32 public constant SET_USER_FREEZE_ROLE = keccak256("SET_USER_FREEZE_ROLE");

    /// @dev Allows setting the contract limit for the protocol
    bytes32 public constant SET_CONTRACT_LIMIT_ROLE = keccak256("SET_CONTRACT_LIMIT_ROLE");

    /// @dev Allows setting the contract limit exception for the protocol
    bytes32 public constant SET_CONTRACT_LIMIT_EXCEPTION_ROLE = keccak256("SET_CONTRACT_LIMIT_EXCEPTION_ROLE");

    /// @dev Allows setting the native token for the protocol
    bytes32 public constant SET_NATIVE_TOKEN_ROLE = keccak256("SET_NATIVE_TOKEN_ROLE");

    // ------------------------------ Initializer -----------------------------

    // wake-disable unchecked-return-value
    /// @notice Constructor which grants the roles to the factory and issuer
    /// @param issuer_   The address of the protocol owner (issuer)
    function _initRolesProtocol(address issuer_) internal {
        _initFactoryChild(issuer_);
        address factory_ = address(_factoryDuringConstruction());

        _grantRole(REVOKE_ROLES_ROLE, factory_);
        _grantRole(SET_REVENUE_SHARE_ROLE, factory_);

        _grantAllRoles(factory_);
        _grantAllRoles(issuer_);
    }
    // wake-enable

    // -------------------------- Modifiers & Checks --------------------------

    /// @notice Ensures the caller either has the specified role or is factory owner while the factory itself has the role
    /// @param role_ The role to check
    function _onlyWith(bytes32 role_) internal view
        onlyProxy
    {
        require(
            hasRole(role_, msg.sender) ||
            (factory.isFactoryOwner(msg.sender) && hasRole(role_, address(factory))),
            AccessControlUnauthorizedAccount(msg.sender, role_)
        );
    }

    /// @notice Modifier to check if a role is delegateable
    /// @dev Reverts if the role is not delegateable
    /// @param role_  The role to check
    modifier onlyDelegateable(bytes32 role_) {
        require(
            role_ == SET_USER_FEE_PRIVILEGES_ROLE ||
            role_ == SET_USER_FREEZE_ROLE ||
            role_ == SET_CONTRACT_LIMIT_ROLE ||
            role_ == SET_CONTRACT_LIMIT_EXCEPTION_ROLE ||
            role_ == SET_NATIVE_TOKEN_ROLE,
            NotDelegateable()
        );
        _;
    }

    // ---------------------- Public & external functions ---------------------

    /// @inheritdoc IRolesProtocol
    function delegateRole(bytes32 role_, address account_) external
        onlyDelegateable(role_)
        returns (bool)
    {
        _onlyWith(DELEGATE_ROLES_ROLE);
        _onlyWith(role_);
        return _grantRole(role_, account_);
    }

    /// @inheritdoc IRolesProtocol
    function revokeRoleFor(bytes32 role_, address account_) external
        returns (bool)
    {
        _onlyWith(REVOKE_ROLES_ROLE);
        _onlyWith(role_);
        return _revokeRole(role_, account_);
    }

    // --------------------- Private & internal functions ---------------------

    // wake-disable unchecked-return-value
    /// @notice Grant all roles to the given account
    /// @param account_ The address of the account to grant all roles
    function _grantAllRoles(address account_) private {
        // @note DEFAULT_ADMIN_ROLE is not granted to any account
        // ==> Renouncement of non-delegateable roles is permanent

        // Special roles
        _grantRole(DELEGATE_ROLES_ROLE, account_);

        // Protocol configuration roles
        _grantRole(SET_FEES_ROLE, account_);
        _grantRole(SET_MIN_STAKE_THRESHOLD_ROLE, account_);
        _grantRole(SET_LP_DISBALANCE_LIMIT_ROLE, account_);
        _grantRole(SET_MAX_MINT_ROLE, account_);
        _grantRole(SET_MAX_BURN_ROLE, account_);
        _grantRole(SET_PAUSE_ROLE, account_);

        // Delegateable roles
        _grantRole(SET_USER_FEE_PRIVILEGES_ROLE, account_);
        _grantRole(SET_USER_FREEZE_ROLE, account_);
        _grantRole(SET_CONTRACT_LIMIT_ROLE, account_);
        _grantRole(SET_CONTRACT_LIMIT_EXCEPTION_ROLE, account_);
        _grantRole(SET_NATIVE_TOKEN_ROLE, account_);
    }
    // wake-enable
}
