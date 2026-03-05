// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IFactoryChild} from "../common/IFactoryChild.sol";
import "../../interfaces/common/structs.sol";

/// @notice Interface for partner contracts that manage agent relationships and permissions
/// @dev Defines the core functionality for partner contracts in the system
interface IPartner is IFactoryChild {

    // -------------------------------- Events --------------------------------

    // placeholder

    // -------------------------------- Errors --------------------------------

    /// @notice If user is not approved
    error UserNotApproved();

    /// @notice If the input / output token is the same as the protocol token
    error CannotUseSelf();

    /// @notice If token is not approved (not whitelisted or blacklisted)
    error TokenNotApproved();

    /// @notice If agent is not proposed (can't be accepted)
    error AgentNotProposed();

    /// @notice If agent terms are fixed
    error AgentTermsFixed();

    /// @notice If agent is not active yet or deactivated
    error AgentNotActive();

    /// @notice If agent already exists
    error AgentAlreadyExists();

    /// @notice If agent does not exist
    error AgentNotExists();

    // ---------------------- Public & external functions ---------------------

    /// @notice Initializes the partner
    /// @param metadata_  The metadata of the partner
    /// @param owner_     The address of the partner operator (owner)
    function initialize(SubjectMetadataJur memory metadata_, address owner_) external;

    /// @notice Proposes a new agent with specified terms
    /// @dev Only callable by owner
    /// @param agent_     The address of the proposed agent
    /// @param metadata_  The metadata of the agent
    /// @param feeShare_  The fee share of the agent
    function proposeAgent(address agent_, SubjectMetadata memory metadata_, Fees memory feeShare_) external;

    /// @notice Allows a pending agent to accept their proposal
    /// @dev Only callable by the pending agent
    function acceptAgent() external;

    /// @notice Updates the fee share for an existing agent
    /// @dev Only callable by owner
    /// @param agent_     The address of the agent
    /// @param feeShare_  The new fee share for the agent
    function setAgentTerms(address agent_, Fees memory feeShare_) external;

    /// @notice Sets the active status of an agent
    /// @dev Only callable by owner
    /// @param agent_   The address of the agent
    /// @param active_  The new active status
    function setAgentActive(address agent_, bool active_) external;

    /// @notice Permanently renounces the ability to modify an agent's terms
    /// @dev Only callable by owner, this action cannot be undone
    /// @param agent_ The address of the agent
    function fixAgentTerms(address agent_) external;

    /// @notice Checks if an agent is currently active
    /// @param agent_  The address of the agent to check
    /// @return True if the agent is active
    function isAgentActive(address agent_) external view returns (bool);

    /// @notice Controls user allowance in the system
    /// @dev Implementation specific to compliant/non-compliant partners
    /// @param user_   The address of the user
    /// @param allow_  Whether to allow or disallow the user
    function allowUser(address user_, bool allow_) external;

    /// @notice Controls protocol token allowance
    /// @dev Implementation specific to compliant/non-compliant partners
    /// @param protocolToken_  The address of the protocol token
    /// @param allow_          Whether to allow or disallow the token
    function allowProtocolToken(address protocolToken_, bool allow_) external;
    /// @notice Controls IO token allowance
    /// @dev Implementation specific to compliant/non-compliant partners
    /// @param ioToken_  The address of the IO token
    /// @param allow_    Whether to allow or disallow the token
    function allowIOToken(address ioToken_, bool allow_) external;

    /// @notice Checks if a user is allowed to interact with the system
    /// @param user_  The address of the user to check
    /// @return True if the user is allowed
    function isUserAllowed(address user_) external view returns (bool);

    /// @notice Checks if a protocol token is allowed
    /// @param protocolToken_  The address of the protocol token to check
    /// @return True if the token is allowed
    function isProtocolTokenAllowed(address protocolToken_) external view returns (bool);

    /// @notice Checks if an IO token is allowed
    /// @param ioToken_  The address of the IO token to check
    /// @return True if the token is allowed
    function isIOTokenAllowed(address ioToken_) external view returns (bool);

    /// @notice Checks if the partner is compliant
    /// @return True if the partner is compliant
    function compliance() external view returns (bool);

    /// @notice Returns the metadata of the partner
    /// @return The metadata of the partner
    function getMetadata() external view returns (SubjectMetadataJur memory);

    /// @notice Get agent pact information
    /// @param agent_ The agent address
    /// @return The agent pact data
    function getAgentPact(address agent_) external view returns (AgentPact memory);
}
