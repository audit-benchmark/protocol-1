// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Clones}  from "@openzeppelin/contracts/proxy/Clones.sol";
import {Create2} from "@openzeppelin/contracts/utils/Create2.sol";

import {RolesFactory}   from "./RolesFactory.sol";
import {ImmutableState} from "../common/ImmutableState.sol";
import {IFactory}       from "../../interfaces/factory/IFactory.sol";
import {IProtocolToken}    from "../../interfaces/protocol/IProtocolToken.sol";
import {IProtocolConfig}   from "../../interfaces/protocol/IProtocolConfig.sol";
import {IProtocolHook}     from "../../interfaces/protocol/IProtocolHook.sol";
import {IStaking}       from "../../interfaces/protocol/IStaking.sol";
import {IPartner}       from "../../interfaces/partner/IPartner.sol";
import "../../interfaces/common/structs.sol";

/// @notice Manages the creation of:
/// @notice  - protocol tokens (including their config)
/// @notice  - their staking contracts
/// @notice  - partners contracts (on acceptance of a proposed partner pact)
/// @notice  - approving of implementation contracts (for protocol tokens, staking contracts, partners contracts)
contract Factory is IFactory, RolesFactory, ImmutableState {

    // --------------------------------- State ---------------------------------

    /// @inheritdoc IFactory
    address public immutable override feeRouter;

    /// @inheritdoc IFactory
    /// @dev Mapping: token => is deployed by the factory
    mapping(address => bool) public override tokens;

    /// @inheritdoc IFactory
    /// @dev Mapping: staking => is deployed by the factory
    mapping(address => bool) public stakings;

    /// @notice Mapping: partner OWNER (operator) address => partner proposal
    mapping(address => PartnerProposal) private partnerProposals;

    /// @notice Mapping: partner CONTRACT address => partner pact
    mapping(address => PartnerPact) private partners;

    /// @notice Mapping: implementation ID => implementation address
    mapping(uint32 => address) private implementations;

    // ------------------------------ Constructor -----------------------------

    /// @notice Deploys the factory contract and grants all roles to the owner
    /// @param owner_      The address of the factory operator
    /// @param feeRouter_  The address of the fee router
    /// @param addresses_  The addresses of the integration contracts
    constructor(address owner_, address feeRouter_, IntegrationAddresses memory addresses_)
        ImmutableState(addresses_)
        RolesFactory(owner_)
    {
        require(address(0) != feeRouter_, ConstructorZeroAddress());
        feeRouter = feeRouter_;
    }

    // ------------------------------- Modifiers ------------------------------

    /// @notice Modifier to ensure the caller is a protocol token created by the factory
    modifier onlyValidProtocolToken(address token_) {
        require(tokens[token_], NotProtocolToken());
        _;
    }

    // ---------------------- Public & external functions ---------------------

    /// @inheritdoc IFactory
    function createProtocolToken(string memory name_, string memory symbol_, uint32 version_) external
        onlyRole(PROTOCOL_ISSUER_ROLE)
        returns (address protocolToken_, address protocolConfig_)
    {   
        // Clone the implementation & register the protocol token
        protocolToken_ = _cloneImplementation(AddressOf.ProtocolToken, version_);
        tokens[protocolToken_] = true;

        protocolConfig_ = _cloneImplementation(AddressOf.ProtocolTokenConfig, version_);

        address protocolHook_ = getImplementation(AddressOf.IProtocolHook, version_);

        // @note OK: Reentrancy is not possible - the protocol token implementation is verified and was just deployed
        // wake-disable-next-line reentrancy
        IProtocolConfig(protocolConfig_).initialize(msg.sender, protocolToken_, protocolHook_);

        // @note OK: Reentrancy is not possible - the protocol hook implementation is deployed and approved by the owner
        // wake-disable-next-line reentrancy
        IProtocolHook(protocolHook_).registerProtocolToken(protocolToken_, protocolConfig_);

        // Initialize the protocol token via the default initializer
        IProtocolToken(protocolToken_).initialize(
            ProtocolInitParams({
                name: name_,
                symbol: symbol_,
                issuer: msg.sender,
                integrationAddresses: IntegrationAddresses({
                    poolMan: uniswapV4PoolManager,
                    posMan:  uniswapV4PositionManager,
                    router:  uniswapRouter,
                    permit2: uniswapPermit2
                }),
                protocolTokenConfig: protocolConfig_,
                createPoolStrategy:        getImplementation(AddressOf.ICreatePoolStrategy, version_),
                decreaseLiquidityStrategy: getImplementation(AddressOf.IDecreaseLiquidityStrategy, version_),
                increaseLiquidityStrategy: getImplementation(AddressOf.IIncreaseLiquidityStrategy, version_),
                utilityStrategy:           getImplementation(AddressOf.IUtilityStrategy, version_),
                protocolHook:                 protocolHook_
            })
        );
    }

    /// @inheritdoc IFactory
    function createStaking(address protocolToken_, uint32 version_) external
        onlyValidProtocolToken(protocolToken_)
        onlyRole(PROTOCOL_ISSUER_ROLE)
        returns (address stakingContract_)
    {
        // Cache variables
        IProtocolToken protocolToken = IProtocolToken(protocolToken_);
        IProtocolConfig protocolConfig = protocolToken.protocolConfig();
        address protocolIssuer = protocolToken.owner();

        // Only the issuer who deployed the protocol token (or the factory owner) can deploy the staking contract
        require(protocolIssuer == msg.sender || isFactoryOwner(msg.sender), OnlyOriginalIssuer(protocolToken_));
        // Staking contract can be deployed only once per protocol token
        require(protocolConfig.stakingContract() == address(0), StakingAlreadyDeployed(protocolToken_));

        // Clone the implementation & register the staking contract
        stakingContract_ = _cloneImplementation(AddressOf.Staking, version_);
        stakings[stakingContract_] = true;

        // Reentrancies are not possible - both the token and the staking contract are verified to be created by the factory
        // wake-disable-next-line reentrancy
        IStaking(stakingContract_).initialize(protocolIssuer, IProtocolToken(protocolToken_), protocolConfig);
        // wake-disable-next-line reentrancy
        protocolConfig.setStakingContract(stakingContract_);
    }

    /// @inheritdoc IFactory
    function proposePartner(address partnerOwner_, SubjectMetadataJur memory metadata_, Fees memory feeShare_) external
        onlyRole(PARTNER_CREATOR_ROLE)
    {
        require(bytes(metadata_.name).length > 0, PartnerInvalidData());
        require(bytes(metadata_.jurisdiction).length == 2, PartnerInvalidData());

        PartnerProposal memory proposal = PartnerProposal({
            fees: feeShare_,
            lastModified: block.timestamp,
            owner: partnerOwner_,
            licensor: msg.sender,
            metadata: metadata_
        });

        partnerProposals[partnerOwner_] = proposal;
    }

    /// @inheritdoc IFactory
    function acceptPartnership(bool compliance_, uint256 acceptedTimestamp_, uint32 version_) external
        returns (address partnerContract_)
    {
        PartnerProposal memory proposal = partnerProposals[msg.sender];

        require(proposal.lastModified > 0, PartnerNotProposed());
        require(proposal.lastModified == acceptedTimestamp_, PartnerProposalModified());

        if (compliance_) {
            partnerContract_ = _cloneImplementation(AddressOf.PartnerCompliant, version_);
        } else {
            partnerContract_ = _cloneImplementation(AddressOf.PartnerNonCompliant, version_);
        }

        PartnerPact memory pact = PartnerPact({
            terms: Terms({
                feeShare: proposal.fees,
                accepted: true,
                lastModified: proposal.lastModified
            }),
            licensor: proposal.licensor,
            active: true,
            fixedTerms: false,
            owner: proposal.owner,
            metadata: proposal.metadata
        });

        partners[partnerContract_] = pact;
        delete partnerProposals[msg.sender];

        IPartner(partnerContract_).initialize(proposal.metadata, msg.sender);
    }

    /// @inheritdoc IFactory
    function setPartnerActive(address partnerContract_, bool active_) external
        onlyRole(PARTNER_CREATOR_ROLE)
    {
        require(partners[partnerContract_].licensor == msg.sender, OnlyLicensor());
        require(partners[partnerContract_].terms.lastModified > 0, PartnerDoesNotExist());

        partners[partnerContract_].active = active_;
    }

    /// @inheritdoc IFactory
    function setImplementation(AddressOf type_, uint32 version_, address impl_) external
        onlyFactoryOwner
    {
        implementations[_getImplementationId(type_, version_)] = impl_;
    }

    /// @inheritdoc IFactory
    function setPartnerTerms(address partnerContract_, Fees memory feeShare_) external
        onlyFactoryOwner
    {
        require(partners[partnerContract_].terms.lastModified > 0, PartnerDoesNotExist());
        require(!partners[partnerContract_].fixedTerms, PartnerTermsFixed());

        partners[partnerContract_].terms.feeShare = feeShare_;
        partners[partnerContract_].terms.lastModified = block.timestamp;
    }

    /// @inheritdoc IFactory
    function fixPartnerTerms(address partnerContract_) external
        onlyFactoryOwner
    {
        require(partners[partnerContract_].terms.lastModified > 0, PartnerDoesNotExist());
        require(partners[partnerContract_].terms.accepted, PartnerNotAccepted());
        require(!partners[partnerContract_].fixedTerms, PartnerTermsFixed());

        partners[partnerContract_].fixedTerms = true;
    }

    /// @inheritdoc IFactory
    function deployWithCreate2(bytes memory bytecode_, bytes memory args_, bytes32 salt_) external
        onlyFactoryOwner
        returns (address deployed_)
    {
        deployed_ = Create2.deploy(0, salt_, bytes.concat(bytecode_, args_));
    }

    // ------------------------- View & pure functions ------------------------

    function getPartnerProposal(address partnerOwner_) external view override
        returns (PartnerProposal memory)
    {
        require(partnerProposals[partnerOwner_].lastModified > 0, PartnerDoesNotExist());

        return partnerProposals[partnerOwner_];
    }

    /// @inheritdoc IFactory
    function getPartnerPact(address partnerContract_) external view override
        returns (PartnerPact memory)
    {
        require(partners[partnerContract_].terms.lastModified > 0, PartnerDoesNotExist());

        return partners[partnerContract_];
    }

    /// @inheritdoc IFactory
    function validatePartner(address partnerContract_) external view override
        returns (Fees memory partnerFees_, address partnerOwner_)
    {
        PartnerPact memory pact = partners[partnerContract_];

        require(pact.terms.accepted, PartnerNotAccepted());
        require(pact.active, PartnerIsInactive());

        partnerFees_ = pact.terms.feeShare;
        partnerOwner_ = pact.owner;
    }

    /// @inheritdoc IFactory
    function getImplementation(AddressOf type_, uint32 version_) public view override
        returns (address)
    {
        return implementations[_getImplementationId(type_, version_)];
    }

    // -------------------------- Internal functions --------------------------

    /// @notice Clones an implementation contract of a specific version & type
    /// @dev Reverts if the implementation contract is not valid (i.e. equals to address(0))
    /// @param type_     The type of the implementation contract
    /// @param version_  The version of the implementation contract
    /// @return impl_    The address of the implementation contract
    function _cloneImplementation(AddressOf type_, uint32 version_) internal
        returns (address impl_)
    {
        impl_ = implementations[_getImplementationId(type_, version_)];
        require(impl_ != address(0), ImplementationNotValid(type_, version_));

        return Clones.clone(impl_);
    }

    // ---------------------------- Pure functions ----------------------------

    /// @notice Gets the implementation contract ID for a specific version & type of an implementation
    /// @param type_     The type of the implementation contract
    /// @param version_  The version of the implementation contract
    /// @return id_      The ID of the implementation contract
    function _getImplementationId(AddressOf type_, uint32 version_) internal pure
        returns (uint32)
    {
        return uint32(type_) * Const.IMPLEMENTATION_TYPE_OFFSET + version_;
    }
}
