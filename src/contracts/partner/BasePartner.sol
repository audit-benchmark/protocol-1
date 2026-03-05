// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ERC20Pausable} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Pausable.sol";

import {UserEntrypoint} from "./UserEntrypoint.sol";
import {FactoryChild}   from "../common/FactoryChild.sol";
import {IProtocolToken}    from "../../interfaces/protocol/IProtocolToken.sol";
import {IPartner}       from "../../interfaces/partner/IPartner.sol";
import "../../interfaces/common/structs.sol";

/// @notice Implements the core functionality of managing agents and their terms and forwarding the mint/burn calls to protocol token contract
abstract contract BasePartner is IPartner, UserEntrypoint, FactoryChild {

    // -------------------------------- State ---------------------------------

    /// @notice Metadata of the partner
    SubjectMetadataJur public metadata;

    /// @notice Compliance status of the partner
    bool public compliance;

    /// @notice Mapping: agent => agent's conditions
    mapping(address => AgentPact) public agents;

    // ------------------------------ Initializer -----------------------------

    /// @notice Initializes the base partner contract
    /// @param metadata_    The metadata of the partner
    /// @param owner_       The address of the partner operator (owner)
    /// @param compliance_  The compliance status of the partner
    function _initBasePartner(SubjectMetadataJur memory metadata_, address owner_, bool compliance_) internal {
        _initFactoryChild(owner_);
        metadata = metadata_;
        compliance = compliance_;
    }

    // ---------------------- Public & external functions ---------------------

    /// @inheritdoc IPartner
    function proposeAgent(address agent_, SubjectMetadata memory metadata_, Fees memory feeShare_) external
        onlyProxy
        onlyOwner
    {
        require(agents[agent_].terms.lastModified == 0, AgentAlreadyExists());

        AgentPact memory pact_ = AgentPact({
            terms: Terms({
                feeShare: feeShare_,
                accepted: false,
                lastModified: block.timestamp
            }),
            active: false,
            fixedTerms: false,
            metadata: metadata_
        });

        agents[agent_] = pact_;
    }

    /// @inheritdoc IPartner
    function acceptAgent() external {
        AgentPact storage pact = agents[msg.sender];

        require(pact.terms.lastModified > 0, AgentNotProposed());
        require(!pact.terms.accepted, AgentAlreadyExists());

        pact.terms.accepted = true;
        pact.active = true;
    }

    /// @inheritdoc IPartner
    function setAgentTerms(address agent_, Fees memory feeShare_) external
        onlyProxy
        onlyOwner
    {
        AgentPact storage pact = agents[agent_];

        require(pact.terms.lastModified > 0, AgentNotExists());
        require(!pact.fixedTerms, AgentTermsFixed());

        pact.terms.feeShare = feeShare_;
        pact.terms.lastModified = block.timestamp;
    }

    /// @inheritdoc IPartner
    function setAgentActive(address agent_, bool active_) external
        onlyProxy
        onlyOwner
    {
        require(agents[agent_].terms.lastModified > 0, AgentNotExists());

        agents[agent_].active = active_;
    }

    /// @inheritdoc IPartner
    function fixAgentTerms(address agent_) external
        onlyProxy
        onlyOwner
    {
        require(agents[agent_].terms.lastModified > 0, AgentNotExists());

        agents[agent_].fixedTerms = true;
    }

    // ------------------------- View & pure functions ------------------------

    /// @inheritdoc IPartner
    function isAgentActive(address agent_) external view returns (bool) {
        return agents[agent_].active;
    }

    /// @inheritdoc IPartner
    function getMetadata() external view returns (SubjectMetadataJur memory) {
        return metadata;
    }

    /// @inheritdoc IPartner
    function getAgentPact(address agent_) external view returns (AgentPact memory) {
        require(agents[agent_].terms.lastModified > 0, AgentNotExists());
        return agents[agent_];
    }

    /// @inheritdoc IPartner
    function isUserAllowed(address user_) public view virtual returns (bool);

    /// @inheritdoc IPartner
    function isProtocolTokenAllowed(address protocolToken_) public view virtual returns (bool);

    /// @inheritdoc IPartner
    function isIOTokenAllowed(address ioToken_) public view virtual returns (bool);

    // --------------------- Private & internal functions ---------------------

    /// @inheritdoc UserEntrypoint
    function _validate(address user_, address protocolToken_, address agent_, address ioToken_) internal view override returns (Fees memory) {

        AgentPact memory agent = agents[agent_];

        require(isUserAllowed(user_), UserNotApproved());
        require(agent.active, AgentNotActive());
        require(isProtocolTokenAllowed(protocolToken_), TokenNotApproved());
        require(ioToken_ != protocolToken_, CannotUseSelf());

        if (ioToken_ != address(0)) {
            require(isIOTokenAllowed(ioToken_), TokenNotApproved());
        }

        return agent.terms.feeShare;
    }
}
