// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IOwnable} from "../common/IOwnable.sol";
import "../../interfaces/common/structs.sol";

/// @notice Distributes fees and manages claims by partners and agents
/// @notice Centralized component for fee accounting, which meditates the fee distribution
interface IFeeRouter is IOwnable {

    // -------------------------------- Events --------------------------------

    /// @notice Emitted when fees are distributed
    /// @param recipient   Address of the recipient
    /// @param protocolToken  Address of the protocol token distributed
    /// @param amount      Amount distributed
    event FeesDistributed(address indexed recipient, address indexed protocolToken, uint256 amount);

    /// @notice Emitted when fees are moved from non-claimable address (Factory, ownerFeeTreasury) to claimable address
    /// @param from        Address of the non-claimable address
    /// @param to          Address of the claimable address
    /// @param protocolToken  Address of the protocol token moved
    /// @param amount      Amount moved
    event FeesMoved(address indexed from, address indexed to, address indexed protocolToken, uint256 amount);

    /// @notice Emitted when a claimant claims their fees
    /// @param claimant      Address of the claimant
    /// @param protocolToken    Address of the protocol token from which fees are claimed
    /// @param protocolAmount   Amount that can be claimed by claimant
    /// @param nativeToken   Address of the native token in which the fees are claimed
    /// @param nativeAmount  Amount that can be claimed by claimant
    event FeesClaimed(address indexed claimant, address indexed protocolToken, uint256 protocolAmount, address indexed nativeToken, uint256 nativeAmount);

    // -------------------------------- Errors --------------------------------

    /// @notice If array lengths don't match or are invalid
    error InvalidArrayLength();

    /// @notice If there's insufficient balance for the operation
    error InsufficientBalance();

    /// @notice If the caller is not a factory child
    error NotFactoryChild();

    /// @notice If the token is not a valid protocol token
    error NotProtocolToken(address token_);

    /// @notice If the claimant is the factory itself - fees must be distributed from the factory to the factory owner or shareholders
    error CannotClaimForFactory();

    /// @notice If the factory is already set
    error AlreadySet();

    /// @notice If the factory is the zero address
    error FactoryZeroAddress();

    /// @notice If the fee router saved in the factory and the one setting are not matching
    error FeeRouterMismatch(address factory_, address feeRouter_);

    // ---------------------- Public & external functions ---------------------

    /// @notice Sets the factory address
    /// @param factory_  The address of the factory
    function setFactory(address factory_) external;

    /// @notice Calculates and saves the accounting of fees between factory, partner and agent
    /// @param token_         Address of the token to distribute
    /// @param amount_        The base amount from which the fees are calculated
    /// @param discount_      The discount for the user (in basis points)
    /// @param factoryFee_    The factory share of the amount (base fee, in basis points)
    /// @param partnerShare_  The partner's share of the factory share (partner fee, in basis points)
    /// @param agentShare_    The agent's share of the partner's share (agent fee, in basis points)
    /// @param partner_       The partner address
    /// @param agent_         The agent address
    /// @return The total amount of fees distributed
    function distributeFees(
        address token_,
        uint256 amount_,
        uint16 discount_,
        uint16 factoryFee_,
        uint16 partnerShare_,
        uint16 agentShare_,
        address partner_,
        address agent_
    ) external returns (uint256);

    /// @notice Distributes fees to the factory (in case staking contract is not used)
    /// @param amount_  The amount of fees to distribute
    function distributeFeesToFactory(uint256 amount_) external;

    /// @notice Splits the revenue between the current shareholders
    /// @param token_  Address of the token to split the revenue from
    function splitRevenue(address token_) external;

    /// @notice Claim fees on behalf of a claimant (to his address) for a specific token
    /// @dev To get some fees, must be called by Agent, Partner owner, Factory owner or Factory Shareholders
    /// @param claimant_  Address of the claimant
    /// @param token_     Address of the token to claim
    /// @param amount_    Amount to claim (use `type(uint256).max` for all available)
    /// @param swap_      The swap execution passed to uniswap router - swap from the protocol token to the native token
    /// @return The amount in the native token claimed
    function claim(address claimant_, address token_, uint256 amount_, UniversalRouterParams memory swap_) external returns (uint256);

    /// @notice Claim fees on behalf of multiple claimants (to their addresses) for multiple tokens at once
    /// @dev All arrays must be of the same length - calls `claim(claimant[i], token[i], amount[i], swaps[i])` for each i
    /// @param claimants_  Array of claimant addresses
    /// @param tokens_     Array of token addresses to claim
    /// @param amounts_    Array of amounts to claim (0 for all available)
    /// @param swaps_      Array of swap executions passed to uniswap router - swaps from the protocol tokens to their native tokens
    /// @return The amounts claimed in the native tokens
    function multiClaim(address[] calldata claimants_, address[] calldata tokens_, uint256[] calldata amounts_, UniversalRouterParams[] calldata swaps_) external returns (uint256[] memory);

    // ------------------------- View & pure functions ------------------------

    /// @notice Address for holding the generated fees for the factory owner
    function ownerFeeTreasury() external view returns (address);

    /// @notice Returns the claimable amount in protocol tokens for a given token_ and claimant_
    /// @param token_     Address of the token
    /// @param claimant_  Address of the claimant
    /// @return The claimable amount of token_ for claimant_
    function claimable(address token_, address claimant_) external view returns (uint256);
}
