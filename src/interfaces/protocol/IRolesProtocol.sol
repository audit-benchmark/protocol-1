// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";

/// @notice Defines the available roles for the ProtocolToken
interface IRolesProtocol is IAccessControl {

    // -------------------------------- Errors --------------------------------

    /// @notice If a delegateable role is expected, but not provided
    error NotDelegateable();

    // ---------------------- Public & external functions ---------------------

    /// @notice Delegates a delegateable role to an account
    /// @param role_      The role to delegate
    /// @param account_   The address to receive the role
    /// @return True if the role was granted successfully
    function delegateRole(bytes32 role_, address account_) external returns (bool);

    /// @notice Revokes a delegateable role from an account
    /// @param role_      The role to revoke
    /// @param account_   The address to lose the role
    /// @return True if the role was revoked successfully
    function revokeRoleFor(bytes32 role_, address account_) external returns (bool);

    // ------------------------- View & pure functions ------------------------

    /// @notice Returns the REVOKE_ROLES_ROLE constant
    function REVOKE_ROLES_ROLE() external view returns (bytes32);

    /// @notice Returns the SET_REVENUE_SHARE_ROLE constant
    function SET_REVENUE_SHARE_ROLE() external view returns (bytes32);

    /// @notice Returns the DELEGATE_ROLES_ROLE constant
    function DELEGATE_ROLES_ROLE() external view returns (bytes32);

    /// @notice Returns the SET_FEES_ROLE constant
    function SET_FEES_ROLE() external view returns (bytes32);

    /// @notice Returns the SET_MIN_STAKE_THRESHOLD_ROLE constant
    function SET_MIN_STAKE_THRESHOLD_ROLE() external view returns (bytes32);

    /// @notice Returns the SET_LP_DISBALANCE_LIMIT_ROLE constant
    function SET_LP_DISBALANCE_LIMIT_ROLE() external view returns (bytes32);

    /// @notice Returns the SET_NATIVE_TOKEN_ROLE constant
    function SET_NATIVE_TOKEN_ROLE() external view returns (bytes32);

    /// @notice Returns the SET_MAX_MINT_ROLE constant
    function SET_MAX_MINT_ROLE() external view returns (bytes32);

    /// @notice Returns the SET_MAX_BURN_ROLE constant
    function SET_MAX_BURN_ROLE() external view returns (bytes32);

    /// @notice Returns the SET_PAUSE_ROLE constant
    function SET_PAUSE_ROLE() external view returns (bytes32);

    /// @notice Returns the SET_USER_FEE_PRIVILEGES_ROLE constant
    function SET_USER_FEE_PRIVILEGES_ROLE() external view returns (bytes32);

    /// @notice Returns the SET_USER_FREEZE_ROLE constant
    function SET_USER_FREEZE_ROLE() external view returns (bytes32);

    /// @notice Returns the SET_CONTRACT_LIMIT_ROLE constant
    function SET_CONTRACT_LIMIT_ROLE() external view returns (bytes32);

    /// @notice Returns the SET_CONTRACT_LIMIT_EXCEPTION_ROLE constant
    function SET_CONTRACT_LIMIT_EXCEPTION_ROLE() external view returns (bytes32);
}
