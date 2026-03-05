// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../../interfaces/common/structs.sol";

/// @notice Interface for forwarding functions to right contracts
interface IUserEntrypoint {

    // -------------------------------- Errors --------------------------------

    /// @notice If the input / output token is a zero address
    error IOTokenIsZeroAddress();

    // ---------------------- Public & external functions ---------------------

    /// @notice Verifies the user and agent and forwards the mint call to the protocol token
    /// @dev see {IToken-mint} for more details
    /// --- IN
    /// @param protocolToken_  The address of the protocol token to forward the call to
    /// @param agent_          The address of the agent taking the fee
    /// @param receiver_       The address receiving the minted protocol tokens
    /// @param transfers_      The amounts of collaterals (in the same order as the collateral pools)
    /// --- OUT
    /// @return userReceived_  The amount of protocol tokens received by user (fee already subtracted)
    /// @return lpsMinted_     The total amount of protocol tokens minted into liquidity positions (LPs)
    /// @return totalFee_      The total amount of protocol tokens paid as fees to the protocol
    function mint(
        address protocolToken_,
        address agent_,
        address receiver_,
        uint256[] calldata transfers_
    ) external returns (uint256 userReceived_, uint256 lpsMinted_, uint256 totalFee_);

    /// @notice Verifies the user, agent and input token and forwards the mint call to the protocol token
    /// @dev see {IToken-mint} for more details
    /// --- IN
    /// @param protocolToken_  The address of the protocol token to forward the call to
    /// @param agent_          The address of the agent taking the fee
    /// @param tokenIn_        The address of the input token to swap
    /// @param swaps_          The swaps from the input token to the collaterals passed to uniswap router
    /// @param amountIn_       The amount of the input token to swap
    /// @param receiver_       The address receiving the minted protocol tokens
    /// --- OUT
    /// @return userReceived_  The amount of protocol tokens received by user (fee already subtracted)
    /// @return lpsMinted_     The total amount of protocol tokens minted into liquidity positions (LPs)
    /// @return totalFee_      The total amount of protocol tokens paid as fees to the protocol
    function mint(
        address protocolToken_,
        address agent_,
        address receiver_,
        UniversalRouterParams[] calldata swaps_,
        address tokenIn_,
        uint256 amountIn_
    ) external returns (uint256 userReceived_, uint256 lpsMinted_, uint256 totalFee_);

    /// @notice Verifies the user and agent and forwards the burn call to the protocol token
    /// @dev see {IToken-burn} for more details
    /// --- IN
    /// @param protocolToken_  The address of the protocol token to forward the call to
    /// @param agent_          The address of the agent taking the fee
    /// @param amountIn_       The amount of protocol tokens to burn
    /// @param receiver_       The address receiving the output collaterals
    /// --- OUT
    /// @return userLost_      The amount of protocol tokens taken from user (including fees)
    /// @return lpsBurned_     The amount of protocol tokens burned from liquidity positions (LPs)
    /// @return totalFee_      The total amount of protocol tokens paid as fees to the protocol
    function burn(
        address protocolToken_,
        address agent_,
        uint256 amountIn_,
        address receiver_
    ) external returns (uint256 userLost_, uint256 lpsBurned_, uint256 totalFee_);

    /// @notice Verifies the user and agent and forwards the stake call to the staking contract
    /// @param protocolToken_       The address of the protocol token to get the staking contract from
    /// @param agent_       The address of the agent taking the fee
    /// @param amount_      The amount of tokens to stake
    function stake(
        address protocolToken_,
        address agent_,
        uint256 amount_
    ) external;

    /// @notice Verifies the user and agent and forwards the unstake call to the staking contract
    /// @param protocolToken_       The address of the protocol token to get the staking contract from
    /// @param agent_       The address of the agent taking the fee
    /// @param amount_      The amount of tokens to unstake
    /// @return amountForUser_  The net amount transferred to the user (unstaked amount minus fees)
    function unstake(
        address protocolToken_,
        address agent_,
        uint256 amount_
    ) external returns (uint256 amountForUser_);

    /// @notice Verifies the user and agent and forwards the claimRewards call to the staking contract
    /// @param protocolToken_       The address of the protocol token to get the staking contract from
    /// @param agent_       The address of the agent taking the fee
    /// @return rewards_    The amount of rewards claimed
    function claimRewards(
        address protocolToken_,
        address agent_
    ) external returns (uint256 rewards_);

    /// @notice Verifies the user and agent and forwards the unstakeAll call to the staking contract
    /// @param protocolToken_       The address of the protocol token to get the staking contract from
    /// @param agent_       The address of the agent taking the fee
    /// @return amountForUser_  The net amount transferred to the user (unstaked amount minus fees)
    function unstakeAll(
        address protocolToken_,
        address agent_
    ) external returns (uint256 amountForUser_);

    /// @notice Verifies the user and agent and forwards the slash call to the staking contract
    /// @param protocolToken_       The address of the protocol token to get the staking contract from
    /// @param user_        The address of the user to slash
    /// @param agent_       The address of the agent taking the fee
    function slashStaker(
        address protocolToken_,
        address user_,
        address agent_
    ) external;

    /// @notice Verifies the user and agent and forwards the moveStake call to the staking contract
    /// @param protocolToken_        The address of the protocol token to get the staking contract from
    /// @param agent_        The address of the agent taking the fee
    /// @param partnerFrom_  The address of the partner contract to move stake from
    /// @param agentFrom_    The address of the agent to move stake from
    /// @return amountMoved_  The net amount moved from the old partner to the new partner
    function moveStake(
        address protocolToken_,
        address agent_,
        address partnerFrom_,
        address agentFrom_
    ) external returns (uint256 amountMoved_);
}
