// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IPausable} from "../common/IPausable.sol";
import {IProtocolConfig} from "./IProtocolConfig.sol";
import {IProtocolToken} from "./IProtocolToken.sol";
import "../../interfaces/common/structs.sol";

/// @notice Interface for the Staking contract
interface IStaking is IPausable {

    // -------------------------------- Events --------------------------------

    /// @notice Emitted when a stakeholder adds a stake
    /// @param stakeholder The address of the stakeholder
    /// @param amount The amount of tokens staked
    /// @param shares The number of shares received
    event StakeAdded   (address indexed stakeholder, uint256 amount, uint256 shares);

    /// @notice Emitted when a stakeholder removes a stake
    /// @param stakeholder The address of the stakeholder
    /// @param amount The amount of tokens removed
    /// @param amountForUser The amount of tokens transferred to the user
    /// @param shares The number of shares removed
    /// @param reward The amount of reward received
    event StakeRemoved (address indexed stakeholder, uint256 amount, uint256 amountForUser, uint256 shares, uint256 reward);

    /// @notice Emitted when a stakeholder claims rewards
    /// @param stakeholder The address of the stakeholder
    /// @param amount The amount of rewards claimed
    event RewardsClaimed(address indexed stakeholder, uint256 amount);

    // -------------------------------- Errors --------------------------------

    /// @notice If the staking contract is not initialized
    error StakingNotInitialized();

    /// @notice If the staking contract is already initialized
    error StakingAlreadyInitialized();

    /// @notice If a parameter is out of bounds
    error ParamToOutOfBounds();

    /// @notice If stakeholders still have stakes
    error StakeholdersStillHaveStakes();

    /// @notice If the stakeholder does not have enough staked
    error NotEnoughStaked();

    /// @notice If the stakeholder set fails
    error StakeholderSetFailure();

    /// @notice If the stakeholder is not found
    error StakeNotFound();

    /// @notice If the partner mismatch
    error PartnerMismatch();

    /// @notice If the agent mismatch
    error AgentMismatch();

    /// @notice If the user cannot cover the fees
    error CannotCoverFees();

    /// @notice If the stake threshold is not reached
    error StakeThresholdNotReached();

    // ---------------------- Public & external functions ---------------------

    /// @notice Initializes the Staking contract
    /// @param owner_        Address of the contract owner
    /// @param stkToken_     Address of the token being staked
    /// @param protocolConfig_  Address of the protocol config
    function initialize(address owner_, IProtocolToken stkToken_, IProtocolConfig protocolConfig_) external;

    /// @notice Sets the initial ratio of staked tokens to shares
    /// @param initialStake_  Initial amount staked by the owner
    function initialStake(uint256 initialStake_) external;

    /// @notice Creates a stake with the specified amount
    /// @param stakeAmount_  Amount of tokens to stake
    /// @param context_      The data about the call context passed from partner contract
    function stake(uint256 stakeAmount_, CallContext memory context_) external;

    /// @notice Removes a stake with the specified amount
    /// @param stakeAmount_  Amount of tokens to unstake
    /// @param context_      The data about the call context passed from partner contract
    /// @return amountForUser_  The net amount transferred to the user (unstaked amount minus fees)
    function unstake(uint256 stakeAmount_, CallContext memory context_) external returns (uint256 amountForUser_);

    /// @notice Claims rewards without unstaking the principal
    /// @param context_  The data about the call context passed from partner contract
    /// @return rewards_ The amount of rewards claimed
    function claimRewards(CallContext memory context_) external returns (uint256 rewards_);

    /// @notice Removes all staked tokens for a user
    /// @param context_  The data about the call context passed from partner contract
    /// @return amountForUser_  The net amount transferred to the user (unstaked amount minus fees)
    function unstakeAll(CallContext memory context_) external returns (uint256 amountForUser_);

    /// @notice Moves a stake from one partner to another
    /// @param partnerFrom_  Address of the partner contract to move stake from
    /// @param agentFrom_    Address of the agent to move stake from
    /// @param context_      The data about the call context passed from partner contract
    /// @return amountMoved_  The net amount moved from the old partner to the new partner
    function moveStake(address partnerFrom_, address agentFrom_, CallContext memory context_) external returns (uint256 amountMoved_);

    /// @notice Slashes a user's stake if they have unpaid fees or stake below minimum threshold
    /// @param user_     Address of the user to slash
    /// @param context_  The data about the call context passed from partner contract
    function slash(address user_, CallContext memory context_) external;

    /// @notice Refunds staked tokens for a range of stakeholders
    /// @param from_ Starting protocol of stakeholders to refund
    /// @param to_   Ending protocol of stakeholders to refund (exclusive)
    function refundLockedSTK(uint256 from_, uint256 to_) external;

    /// @notice Removes locked rewards when there are no remaining stakes
    /// @return Amount of rewards removed
    function removeLockedRewards() external returns (uint256);

    // ------------------------- View & pure functions ------------------------

    /// @notice Gets the amount of staked tokens per share
    /// @return The amount of STK tokens per share
    function getStkPerShare() external view returns (uint256);

    /// @notice Gets the stake information of a stakeholder
    /// @param stakeholder_  Address of the stakeholder
    /// @return The stake information
    function stakeOf(address stakeholder_) external view returns (Stake memory);

    /// @notice Gets the stake and shares information of a stakeholder
    /// @param stakeholder_  Address of the stakeholder
    /// @return staked  The amount of tokens staked
    /// @return shares  The number of shares owned
    function stakeAndSharesOf(address stakeholder_) external view returns (uint256 staked, uint256 shares);

    /// @notice Gets the current rewards available in the contract
    /// @return The total amount of rewards available
    function currentRewards() external view returns (uint256);

    /// @notice Gets the total number of stakeholders
    /// @return The count of stakeholders
    function stakeholdersCount() external view returns (uint256);

    /// @notice Gets the reward amount for a stakeholder
    /// @param stakeholder_  Address of the stakeholder
    /// @return The amount of rewards available to the stakeholder
    function rewardOf(address stakeholder_) external view returns (uint256);

    /// @notice Gets the reward amount for a specific STK amount
    /// @param stakeholder_  Address of the stakeholder
    /// @param stkAmount_    Amount of STK tokens to calculate rewards for
    /// @return The amount of rewards for the specified STK amount
    function rewardForSTK(address stakeholder_, uint256 stkAmount_) external view returns (uint256);

    /// @notice Returns the total amount of tokens staked
    /// @return The total amount of tokens staked in the contract
    function totalStakes() external view returns (uint256);

    /// @notice Returns the total number of shares issued to stakeholders
    /// @return The total number of shares issued to stakeholders
    function totalShares() external view returns (uint256);
}
