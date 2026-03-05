// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20}          from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20}       from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {EnumerableSet}   from "@openzeppelin/contracts/utils/structs/EnumerableSet.sol";
import {Pausable}        from "@openzeppelin/contracts/utils/Pausable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

import {FactoryChild} from "../common/FactoryChild.sol";
import {IPausable}    from "../../interfaces/common/IPausable.sol";
import {IStaking}     from "../../interfaces/protocol/IStaking.sol";
import {IProtocolToken}  from "../../interfaces/protocol/IProtocolToken.sol";
import {IProtocolConfig} from "../../interfaces/protocol/IProtocolConfig.sol";
import {IPartner}     from "../../interfaces/partner/IPartner.sol";
import "../../interfaces/common/structs.sol";

/// @notice Contract for staking tokens and receiving rewards
contract Staking is IStaking, Pausable, FactoryChild, ReentrancyGuard {

    using SafeERC20 for IProtocolToken;
    using EnumerableSet for EnumerableSet.AddressSet;

    // --------------------------------- State --------------------------------

    /// @notice The token that can be staked in this contract
    IProtocolToken public stkToken;

    /// @notice The protocol config of which this staking contract is for
    IProtocolConfig public protocolConfig;
    /// @notice Total amount of tokens staked in the contract
    uint256 public totalStakes;

    /// @notice Total number of shares issued to stakeholders
    uint256 public totalShares;

    /// @notice Set of all addresses that have active stakes
    EnumerableSet.AddressSet private stakeholders;

    /// @notice Mapping of stakeholder addresses to their stake information
    mapping(address => Stake) private stakeholderToStake;

    // ------------------------------ Initializer -----------------------------

    /// @inheritdoc IStaking
    function initialize(address owner_, IProtocolToken stkToken_, IProtocolConfig protocolConfig_) external
        proxyInitializer
    {
        _initFactoryChild(owner_);
        stkToken = stkToken_;
        protocolConfig = protocolConfig_;
    }

    // ---------------------- Public & external functions ---------------------

    /// @inheritdoc IStaking
    function initialStake(uint256 initialStake_) external
        onlyOwner
        nonReentrant
    {
        require(totalStakes == 0, StakingAlreadyInitialized());
        require(stakeholders.add(owner), StakeholderSetFailure());
        require(initialStake_ >= Const.PRECISION, ParamToOutOfBounds());

        stakeholderToStake[owner] = Stake({
            staked: initialStake_,
            shares: initialStake_,
            partner: address(0),
            agent: address(0),
            lastAction: block.timestamp,
            mngmFeeBase: 0
        });

        totalStakes = initialStake_;
        totalShares = initialStake_;

        stkToken.safeTransferFrom(owner, address(this), initialStake_);

        emit StakeAdded(owner, initialStake_, initialStake_);
    }

    /// @inheritdoc IStaking
    function stake(uint256 stakeAmount_, CallContext memory context_) external
        whenNotPaused
        nonReentrant
    {
        _stake(stakeAmount_, context_, msg.sender);
        stkToken.safeTransferFrom(context_.user, address(this), stakeAmount_);
    }

    /// @inheritdoc IStaking
    function unstake(uint256 stakeAmount_, CallContext memory context_) external
        whenNotPaused
        nonReentrant
        returns (uint256 amountForUser_)
    {
        amountForUser_ = _unstake(stakeAmount_, context_, msg.sender);
        stkToken.safeTransfer(context_.user, amountForUser_);
    }

    /// @inheritdoc IStaking
    function unstakeAll(CallContext memory context_) external
        whenNotPaused
        nonReentrant
        returns (uint256 amountForUser_)
    {
        amountForUser_ = _unstake(stakeholderToStake[context_.user].staked, context_, msg.sender);
        stkToken.safeTransfer(context_.user, amountForUser_);
    }

    /// @inheritdoc IStaking
    function claimRewards(CallContext memory context_) external
        whenNotPaused
        nonReentrant
        returns (uint256 rewards_)
    {
        (Fees memory partnerShare, address partnerOwner) = factory.validatePartner(msg.sender);
        Stake memory userStake = _validateStake(context_.user, msg.sender, context_.agent);

        _applyManagementFee(context_.user);

        rewards_ = _calculateRewards(userStake.staked, userStake.shares, userStake.staked);

        if (rewards_ > 0) {
            uint256 stkTokenBalance = stkToken.balanceOf(address(this));
            uint256 totalShares_ = totalShares;

            totalShares_ -= userStake.shares;
            stkTokenBalance -= userStake.staked + rewards_;

            uint256 newShares_ = (userStake.staked * totalShares_) / stkTokenBalance;

            stakeholderToStake[context_.user].shares = newShares_;
            totalShares_ += newShares_;
            totalShares = totalShares_;

            uint256 profitFee = _distributeProfitFees(context_, rewards_, partnerShare, partnerOwner);

            // @note OK: return value is not needed for following calculations
            // wake-disable-next-line unchecked-return-value
            _checkFeesCanBeCovered(context_.user, userStake.staked, rewards_, profitFee, type(uint256).max, userStake.mngmFeeBase);

            rewards_ -= profitFee;

            stkToken.safeTransfer(context_.user, rewards_);
            emit RewardsClaimed(context_.user, rewards_);
        }
    }

    /// @inheritdoc IStaking
    function moveStake(address partnerFrom_, address agentFrom_, CallContext memory context_) external
        whenNotPaused
        nonReentrant
        returns (uint256 amountMoved_)
    {
        // Create a temporary context with the original agent for unstaking
        CallContext memory contextFrom = CallContext({
            user: context_.user,
            agent: agentFrom_,
            agentShare: IPartner(partnerFrom_).getAgentPact(agentFrom_).terms.feeShare
        });

        amountMoved_ = _unstake(stakeholderToStake[context_.user].staked, contextFrom, partnerFrom_);
        _stake(amountMoved_, context_, msg.sender);
        // no token transfer here - we are using the unstaked value for the new stake
    }

    /// @inheritdoc IStaking
    function slash(address user_, CallContext memory context_) external
        whenNotPaused
        nonReentrant
    {
        _applyManagementFee(user_);
        Stake memory userStake = _validateStake(user_, msg.sender, context_.agent);
        require(userStake.staked > 0, StakeNotFound());

        uint256 rewards = _calculateRewards(userStake.staked, userStake.shares, userStake.staked);

        (uint256 profitFee, uint256 managementFee) = _checkFeesCanBeCovered(user_, userStake.staked, rewards, type(uint256).max, type(uint256).max, userStake.mngmFeeBase);

        uint256 totalUserFunds = userStake.staked + rewards - managementFee - profitFee;
        uint256 stakeThreshold = userStake.staked * protocolConfig.minStakeThreshold() / Const.BPS_DENOMINATOR;
        require(totalUserFunds < stakeThreshold, StakeThresholdNotReached());

        context_.user = user_;
        uint256 amountForUser = _unstake(userStake.staked, context_, msg.sender);
        stkToken.safeTransfer(context_.user, amountForUser);
    }

    /// @inheritdoc IStaking
    function refundLockedSTK(uint256 from_, uint256 to_) external
        onlyOwner
        nonReentrant
    {
        require(to_ <= stakeholders.length(), ParamToOutOfBounds());
        uint256 s;

        for (s = from_; s < to_; s += 1) {
            address holder = stakeholders.at(s);
            uint256 stakedSTK = stakeholderToStake[holder].staked;

            totalStakes -= stakedSTK;
            stakeholderToStake[holder].staked = 0;

            stkToken.safeTransfer(holder, stakedSTK);
        }
    }

    /// @inheritdoc IStaking
    function removeLockedRewards() external
        onlyOwner
        nonReentrant
        returns (uint256)
    {
        require(totalStakes == 0, StakeholdersStillHaveStakes());

        uint256 balance = stkToken.balanceOf(address(this));
        stkToken.safeTransfer(msg.sender, balance);

        return balance;
    }

    /// @notice Pauses the staking contract in case of emergency
    function pause() external
        onlyOwner
    {
        _pause();
    }

    /// @notice Unpauses the staking contract
    function unpause() external
        onlyOwner
    {
        _unpause();
    }

    // ------------------------- View & pure functions ------------------------

    /// @notice Returns true if the staking contract is paused, false otherwise
    /// @return True if paused, false otherwise
    function paused() public view override(IPausable, Pausable)
        returns (bool)
    {
        return super.paused();
    }

    /// @inheritdoc IStaking
    function getStkPerShare() external view
        returns (uint256)
    {
        return (stkToken.balanceOf(address(this)) * Const.PRECISION) / totalShares;
    }

    /// @inheritdoc IStaking
    function stakeOf(address stakeholder_) external view
        returns (Stake memory)
    {
        return stakeholderToStake[stakeholder_];
    }

    /// @inheritdoc IStaking
    function stakeAndSharesOf(address stakeholder_) public view
        returns (uint256 staked, uint256 shares)
    {
        staked = stakeholderToStake[stakeholder_].staked;
        shares = stakeholderToStake[stakeholder_].shares;
    }

    /// @inheritdoc IStaking
    function currentRewards() external view
        returns (uint256)
    {
        return stkToken.balanceOf(address(this)) - totalStakes;
    }

    /// @inheritdoc IStaking
    function stakeholdersCount() external view
        returns (uint256)
    {
        return stakeholders.length();
    }

    /// @inheritdoc IStaking
    function rewardOf(address stakeholder_) external view
        returns (uint256)
    {
        (uint256 holderStake, uint256 holderShares) = stakeAndSharesOf(stakeholder_);
        return _calculateRewards(holderStake, holderShares, holderStake);
    }

    /// @inheritdoc IStaking
    function rewardForSTK(address stakeholder_, uint256 stkAmount_) external view
        returns (uint256)
    {
        (uint256 holderStake, uint256 holderShares) = stakeAndSharesOf(stakeholder_);
        return _calculateRewards(holderStake, holderShares, stkAmount_);
    }

    // --------------------- Private & internal functions ---------------------

    /// @notice Internal function to stake tokens with the specified amount
    /// @param stakeAmount_ Amount of tokens to stake
    /// @param context_     The data about the call context passed from partner contract
    /// @param partner_     Address of the partner contract calling this function
    function _stake(uint256 stakeAmount_, CallContext memory context_, address partner_) private {
        // @note OK: We don't need the return value, because we are not charging any fees on stake creation
        // wake-disable-next-line unchecked-return-value
        factory.validatePartner(partner_);

        require(totalStakes > 0, StakingNotInitialized());
        require(stakeholders.add(context_.user), StakeholderSetFailure());

        _applyManagementFee(context_.user);

        uint256 stkTokenBalance = stkToken.balanceOf(address(this));
        uint256 shares_ = (stakeAmount_ * totalShares) / stkTokenBalance;

        stakeholderToStake[context_.user].staked += stakeAmount_;
        stakeholderToStake[context_.user].shares += shares_;
        stakeholderToStake[context_.user].partner = partner_;
        stakeholderToStake[context_.user].agent = context_.agent;

        totalStakes += stakeAmount_;
        totalShares += shares_;

        emit StakeAdded(context_.user, stakeAmount_, shares_);
    }

    /// @notice Internal function to remove a stake with the specified amount
    /// @param unstakeAmount_   Amount of tokens to unstake
    /// @param context_         The data about the call context passed from partner contract
    /// @param partner_         Address of the partner contract calling this function
    /// @return amountForUser_  The net amount transferred to the user (unstaked amount minus fees)
    function _unstake(uint256 unstakeAmount_, CallContext memory context_, address partner_) private
        returns (uint256 amountForUser_)
    {
        (Fees memory partnerShare, address partnerOwner) = factory.validatePartner(partner_);
        Stake memory userStake = _validateStake(context_.user, partner_, context_.agent);

        require(userStake.staked > 0, StakeNotFound());
        require(userStake.staked >= unstakeAmount_, NotEnoughStaked());
        _applyManagementFee(context_.user);

        uint256 profitFee = 0;
        uint256 rewards = _calculateRewards(userStake.staked, userStake.shares, unstakeAmount_);

        if (rewards > 0) {
            profitFee = _distributeProfitFees(context_, rewards, partnerShare, partnerOwner);
        }

        uint256 managementFee = _distributeManagementFee(context_, unstakeAmount_, userStake.staked, partnerShare, partnerOwner);

        // @note OK: return value is not needed for following calculations
        // wake-disable-next-line unchecked-return-value
        _checkFeesCanBeCovered(context_.user, unstakeAmount_, rewards, profitFee, managementFee, 0);

        uint256 sharesToWithdraw = (unstakeAmount_ * userStake.shares) / userStake.staked;

        stakeholderToStake[context_.user].shares -= sharesToWithdraw;
        stakeholderToStake[context_.user].staked -= unstakeAmount_;
        totalStakes -= unstakeAmount_;
        totalShares -= sharesToWithdraw;

        amountForUser_ = unstakeAmount_ + rewards - managementFee - profitFee;

        if (stakeholderToStake[context_.user].staked == 0) {
            require(stakeholders.remove(context_.user), StakeholderSetFailure());
        }

        emit StakeRemoved(context_.user, unstakeAmount_, amountForUser_, sharesToWithdraw, rewards);
    }

    /// @notice Applies the management fee to the stakeholder
    /// @param user_  Address of the stakeholder
    function _applyManagementFee(address user_) private
    {
        Stake memory userStake = stakeholderToStake[user_];

        if (userStake.lastAction != 0) {
            uint256 timeSinceLastAction = block.timestamp - userStake.lastAction;

            if (timeSinceLastAction > 0) {
                userStake.mngmFeeBase += (userStake.staked * timeSinceLastAction) / 365 days;
            }
        }
        userStake.lastAction = block.timestamp;
        stakeholderToStake[user_] = userStake;
    }

    /// @notice Distributes the management fees to the partner and agent
    /// @param context_       The data about the call context passed from partner contract
    /// @param amount_        The amount of tokens to distribute
    /// @param holderStake_   The stake of the holder
    /// @param partnerShare_  The partner share of the fees
    /// @param partnerOwner_  The address of the partner owner
    /// @return distributed_  The amount of fees distributed
    function _distributeManagementFee(CallContext memory context_, uint256 amount_, uint256 holderStake_, Fees memory partnerShare_, address partnerOwner_) private
        returns (uint256 distributed_)
    {
        uint256 mngmFeeBase = stakeholderToStake[context_.user].mngmFeeBase;

        distributed_ = 0; // default return value if the mngmFeeBase is 0

        if (mngmFeeBase > 0) {
            // calculate proportional base (for fee calculation) using the amount of tokens being distributed
            uint256 baseForFees = (mngmFeeBase * amount_) / holderStake_;

            // we are subtracting fees from base
            stakeholderToStake[context_.user].mngmFeeBase -= baseForFees;

            // @note OK: fee router is deployed and approved by the factory
            // wake-disable-next-line reentrancy
            distributed_ = feeRouter.distributeFees(
                address(stkToken),
                baseForFees,
                protocolConfig.getDiscount(context_.user).mngm,
                protocolConfig.getFees().mngm,
                partnerShare_.mngm,
                context_.agentShare.mngm,
                partnerOwner_,
                context_.agent
            );

            stkToken.safeTransfer(Const.FEE_TREASURY, distributed_);
        }
    }

    /// @notice Distributes the profit fees to the partner and agent
    /// @param context_       The data about the call context passed from partner contract
    /// @param rewards_       The amount of rewards to distribute
    /// @param partnerShare_  The partner share of the fees
    /// @param partnerOwner_  The address of the partner owner
    /// @return distributed_  The amount of fees distributed
    function _distributeProfitFees(CallContext memory context_, uint256 rewards_, Fees memory partnerShare_, address partnerOwner_) private
        returns (uint256 distributed_)
    {
        // @note OK: fee router is deployed and approved by the factory
        // wake-disable-next-line reentrancy
        distributed_ = feeRouter.distributeFees(
            address(stkToken),
            rewards_,
            protocolConfig.getDiscount(context_.user).prof,
            protocolConfig.getFees().prof,
            partnerShare_.prof,
            context_.agentShare.prof,
            partnerOwner_,
            context_.agent
        );
        stkToken.safeTransfer(Const.FEE_TREASURY, distributed_);
    }

    // ------------------------- View & pure functions ------------------------

    /// @notice Validates the stake of a user
    /// @param user_     Address of the user
    /// @param partner_  Address of the partner
    /// @param agent_    Address of the agent
    /// @return stake_   The stake of the user
    function _validateStake(address user_, address partner_, address agent_) private view
        returns (Stake memory stake_)
    {
        stake_ = stakeholderToStake[user_];
        require(stake_.partner == partner_, PartnerMismatch());
        require(stake_.agent == agent_, AgentMismatch());
    }

    /// @notice Calculates rewards for a given stake amount
    /// @param holderStake_   The total stake of the holder
    /// @param holderShares_  The total shares of the holder
    /// @param stkAmount_     The amount of stake to calculate rewards for
    /// @return rewards_      The calculated rewards
    function _calculateRewards(uint256 holderStake_, uint256 holderShares_, uint256 stkAmount_) private view
        returns (uint256 rewards_)
    {
        require(holderStake_ >= stkAmount_, NotEnoughStaked());

        uint256 stkTokenBalance = stkToken.balanceOf(address(this));

        uint256 stakedRatio = (holderStake_ * Const.PRECISION) / holderShares_;
        uint256 currentRatio = (stkTokenBalance * Const.PRECISION) / totalShares;

        if (currentRatio <= stakedRatio) {
            return 0;
        }

        uint256 sharesToWithdraw = (stkAmount_ * holderShares_) / holderStake_;

        rewards_ = (sharesToWithdraw * (currentRatio - stakedRatio)) / Const.PRECISION;
    }

    /// @notice Calculates the fee for a given amount, discount and fee rate
    /// @param amount_    The amount of tokens to calculate the fee for
    /// @param discount_  The discount to apply to the fee
    /// @param fee_       The fee to apply to the amount
    /// @return fee_      The calculated fee
    function _calculateFee(uint256 amount_, uint256 discount_, uint256 fee_) private pure
        returns (uint256)
    {
        if (amount_ == 0) return 0;
        return amount_ * (Const.BPS_DENOMINATOR - discount_) * fee_ / (uint256(Const.BPS_DENOMINATOR) ** 2);
    }

    /// @notice Checks if the given user can cover the fees, reverts if not.
    /// @dev If the managementFee_ or profitFee_ is uint256.max, it will be calculated.
    /// @param user_            The address of the user
    /// @param stakedAmount_    The amount of tokens being staked (or unstaked)
    /// @param rewards_         The amount of rewards to distribute
    /// @param managementFee_   The amount of management fees to be distributed
    /// @param profitFee_       The amount of profit fees to be distributed
    /// @param mngmFeeBase_     The base of the management fee
    /// @return profitFee_      The amount of profit fees to be distributed
    /// @return managementFee_  The amount of management fees to be distributed
    function _checkFeesCanBeCovered(address user_, uint256 stakedAmount_, uint256 rewards_, uint256 profitFee_, uint256 managementFee_, uint256 mngmFeeBase_) private view
        returns (uint256, uint256)
    {
        bool calculateMngmFee = type(uint256).max == managementFee_;
        bool calculateProfFee = type(uint256).max == profitFee_;

        if (calculateMngmFee || calculateProfFee) {
            Fees memory discount = protocolConfig.getDiscount(user_);
            Fees memory fees = protocolConfig.getFees();

            if (calculateMngmFee) {
                managementFee_ = _calculateFee(mngmFeeBase_, discount.mngm, fees.mngm);
            }
            if (calculateProfFee) {
                profitFee_ = _calculateFee(rewards_, discount.prof, fees.prof);
            }
        }

        require(stakedAmount_ + rewards_ >= managementFee_ + profitFee_, CannotCoverFees());

        return (profitFee_, managementFee_);
    }
}
