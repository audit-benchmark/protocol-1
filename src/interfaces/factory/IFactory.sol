// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IRolesFactory}   from "./IRolesFactory.sol";
import {IImmutableState} from "../common/IImmutableState.sol";
import "../../interfaces/common/structs.sol";

/// @notice Manages the creation of contracts in the protocol
interface IFactory is IRolesFactory, IImmutableState {

    // -------------------------------- Errors --------------------------------

    /// @notice If a partner is not proposed
    error PartnerNotProposed();

    /// @notice If a partner does not exist
    error PartnerDoesNotExist();

    /// @notice If a partner is not accepted
    error PartnerNotAccepted();

    /// @notice If partner data is invalid
    error PartnerInvalidData();

    /// @notice If a partner is inactive
    error PartnerIsInactive();

    /// @notice If terms are fixed
    error PartnerTermsFixed();

    /// @notice If the accepted timestamp does not match the timestamp in the proposal
    error PartnerProposalModified();

    /// @notice If sender is not a protocol token
    error NotProtocolToken();

    /// @notice If sender is not the licensor of the partner
    error OnlyLicensor();

    /// @notice If sender is issuer, but not the issuer of the protocol token specified
    error OnlyOriginalIssuer(address protocolToken_);

    /// @notice If staking contract is already deployed
    error StakingAlreadyDeployed(address protocolToken_);
    /// @notice If a protocol token implementation is not set
    error ImplementationNotValid(AddressOf implementationType_, uint32 version_);

    // ---------------------- Public & external functions ---------------------

    /// @notice Create a new protocol token and its config
    /// @param name_          The name of the token
    /// @param symbol_        The symbol of the token
    /// @param version_       The version of the protocol token implementation
    /// @return protocolToken_   The address of the created protocol token
    /// @return protocolConfig_  The address of the created protocol config
    function createProtocolToken(string memory name_, string memory symbol_, uint32 version_) external returns (address protocolToken_, address protocolConfig_);

    /// @notice Create a new staking contract for a protocol token
    /// @param protocolToken_        The address of the protocol token
    /// @param version_              The version of the staking implementation
    /// @return stakingContract_     The address of the created staking contract
    function createStaking(address protocolToken_, uint32 version_) external returns (address stakingContract_);

    /// @notice Propose a new partner with specified terms. Can be called again to update the terms.
    /// @param partnerOwner_  The address of the partner owner
    /// @param metadata_      The metadata of the partner
    /// @param feeShare_      The fee share of the partner
    function proposePartner(address partnerOwner_, SubjectMetadataJur memory metadata_, Fees memory feeShare_) external;

    /// @notice Allow a proposed partner to accept partnership
    /// @dev Deploys the partner contract on acceptance
    /// @param compliance_         Whether to enable compliance checks
    /// @param acceptedTimestamp_  The timestamp that must match the timestamp in the proposal (to prevent front-running)
    /// @param version_            The version of the partner implementation
    /// @return partnerContract_   The address of the created partner contract if accepted
    function acceptPartnership(bool compliance_, uint256 acceptedTimestamp_, uint32 version_) external returns (address partnerContract_);

    /// @notice Activate or deactivate a partner
    /// @param partnerContract_  The address of the partner contract
    /// @param active_           Whether the partner should be active
    function setPartnerActive(address partnerContract_, bool active_) external;

    /// @notice Set the implementation address for a specific version of an implementation contract
    /// @dev Zero address can be used to invalidate an implementation contract
    /// @dev Only used for new deployments, DOES NOT invalidate previous deployments
    /// @param type_     The type of the implementation contract
    /// @param version_  The version of the implementation contract
    /// @param impl_     The address of the implementation contract
    function setImplementation(AddressOf type_, uint32 version_, address impl_) external;

    /// @notice Update the fee share for a partner
    /// @param partnerContract_  The address of the partner contract
    /// @param feeShare_         New fee share for the partner
    function setPartnerTerms(address partnerContract_, Fees memory feeShare_) external;

    /// @notice Fix the terms for a partner so they cannot be edited anymore
    /// @param partnerContract_  The address of the partner contract
    function fixPartnerTerms(address partnerContract_) external;

    /// @notice Deploy a contract using Create2
    /// @param bytecode_   The bytecode of the contract to deploy
    /// @param args_       The arguments to pass to the constructor
    /// @param salt_       The salt to use for the deployment
    /// @return deployed_  The address of the deployed contract
    function deployWithCreate2(bytes memory bytecode_, bytes memory args_, bytes32 salt_) external returns (address deployed_);

    // ------------------------- View & pure functions ------------------------

    /// @notice Returns the fee router
    function feeRouter() external view returns (address);

    /// @notice Validate a partner. If valid, returns the share of fees they are entitled to.
    /// @param partnerContract_  The address of the partner contract
    /// @return partnerFees_     The share of fees the partner is entitled to
    /// @return partnerOwner_    The address of the partner owner
    function validatePartner(address partnerContract_) external view returns (Fees memory partnerFees_, address partnerOwner_);

    /// @notice Returns true if a token exists
    /// @param token_  The address of the token to check
    function tokens(address token_) external view returns (bool);

    /// @notice Returns true if a staking contract exists
    /// @param staking_  The staking contract address to check
    function stakings(address staking_) external view returns (bool);

    /// @notice Returns the partner proposal for a partner if it exists
    /// @param partnerOwner_  The partner owner address
    function getPartnerProposal(address partnerOwner_) external view returns (PartnerProposal memory);

    /// @notice Returns the partner pact for a partner if it exists
    /// @param partnerContract_  The partner contract address
    function getPartnerPact(address partnerContract_) external view returns (PartnerPact memory);

    /// @notice Gets the implementation contract address for a specific version & type of an implementation
    /// @param type_     The type of the implementation contract
    /// @param version_  The version of the implementation contract
    /// @return impl_    The address of the implementation contract
    function getImplementation(AddressOf type_, uint32 version_) external view returns (address impl_);
}
