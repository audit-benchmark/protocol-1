// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";

import "../../interfaces/common/structs.sol";

/// @notice Defines the available roles for the Factory
interface IRolesFactory is IAccessControl {

    // -------------------------------- Errors --------------------------------

    /// @notice If the renounce role is called (not allowed)
    error RenounceDisabled();

    /// @notice If the caller is not the factory owner
    error OnlyFactoryOwner();

    /// @notice If the licensor already exists
    error LicensorAlreadyExists();

    // ---------------------- Public & external functions ---------------------

    /// @notice Check if the sender is the factory owner
    /// @param account_  The address to check
    /// @return True if the sender is the factory owner, false otherwise
    function isFactoryOwner(address account_) external view returns (bool);

    /// @notice Adds a new licensor - has both issuer and partner creator roles
    /// @param account_   The address of the new licensor
    /// @return success1  Whether the issuer creator role was granted
    /// @return success2  Whether the partner creator role was granted
    function addLicensor(address account_, SubjectMetadata memory metadata_) external returns (bool, bool);

    /// @notice Adds a new protocol issuer
    /// @param issuer_   The address of the new protocol issuer
    /// @param metadata_ The metadata of the new protocol issuer
    /// @return success  Whether the role was granted
    function addProtocolIssuer(address issuer_, SubjectMetadata memory metadata_) external returns (bool);
    /// @notice Removes a protocol issuer
    /// @param issuer_   The address of the protocol issuer to remove
    /// @return success  Whether the role was revoked
    function removeProtocolIssuer(address issuer_) external returns (bool);

    // ------------------------- View & pure functions ------------------------

    /// @notice Returns the ISSUER_CREATOR_ROLE constant
    function ISSUER_CREATOR_ROLE() external view returns (bytes32);

    /// @notice Returns the PARTNER_CREATOR_ROLE constant
    function PARTNER_CREATOR_ROLE() external view returns (bytes32);

    /// @notice Returns the PROTOCOL_ISSUER_ROLE constant
    function PROTOCOL_ISSUER_ROLE() external view returns (bytes32);

    /// @notice Returns the licensor pact for a given licensor
    /// @param licensor_  The address of the licensor
    /// @return licensorPact_  The licensor pact for the given licensor
    function licensor(address licensor_) external view returns (LicensorPact memory);

    /// @notice Returns the issuer pact for a given issuer
    /// @param issuer_  The address of the issuer
    /// @return issuerPact_  The issuer pact for the given issuer
    function issuer(address issuer_) external view returns (IssuerPact memory);
}
