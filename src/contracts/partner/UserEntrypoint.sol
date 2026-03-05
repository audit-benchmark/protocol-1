// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IProtocolToken}     from "../../interfaces/protocol/IProtocolToken.sol";
import {IUserEntrypoint} from "../../interfaces/partner/IUserEntrypoint.sol";
import {IProtocolToken} from "../../interfaces/protocol/IProtocolToken.sol";
import {IStaking} from "../../interfaces/protocol/IStaking.sol";
import "../../interfaces/common/structs.sol";

/// @notice Implements the core functionality of forwarding the mint/burn calls to protocol token contract
abstract contract UserEntrypoint is IUserEntrypoint {

    // ---------------------- Public & external functions ---------------------

    /// @inheritdoc IUserEntrypoint
    function mint(address protocol_, address agent_, address receiver_, uint256[] calldata transfers_)
        external returns (uint256 userReceived_, uint256 lpsMinted_, uint256 totalFee_)
    {
        return IProtocolToken(protocol_).mint(receiver_, CallContext({
            user: msg.sender,
            agent: agent_,
            agentShare: _validate(msg.sender, protocol_, agent_, address(0))
        }), transfers_);
    }

    /// @inheritdoc IUserEntrypoint
    function mint(address protocol_, address agent_, address receiver_, UniversalRouterParams[] calldata swaps_, address tokenIn_, uint256 amountIn_)
        external returns (uint256 userReceived_, uint256 lpsMinted_, uint256 totalFee_)
    {
        require(tokenIn_ != address(0), IOTokenIsZeroAddress());
        return IProtocolToken(protocol_).mint(receiver_, CallContext({
            user: msg.sender,
            agent: agent_,
            agentShare: _validate(msg.sender, protocol_, agent_, tokenIn_)
        }), swaps_, tokenIn_, amountIn_);
    }

    /// @inheritdoc IUserEntrypoint
    function burn(address protocol_, address agent_, uint256 amountIn_, address receiver_)
        external returns (uint256 userLost_, uint256 lpsBurned_, uint256 totalFee_)
    {
        return IProtocolToken(protocol_).burn(amountIn_, receiver_, CallContext({
            user: msg.sender,
            agent: agent_,
            agentShare: _validate(msg.sender, protocol_, agent_, address(0))
        }));
    }

    /// @inheritdoc IUserEntrypoint
    function stake(address protocol_, address agent_, uint256 amount_)
        external
    {
        _getStaking(protocol_).stake(amount_, CallContext({
            user: msg.sender,
            agent: agent_,
            agentShare: _validate(msg.sender, protocol_, agent_, address(0))
        }));

    }

    /// @inheritdoc IUserEntrypoint
    function unstake(address protocol_, address agent_, uint256 amount_)
        external
        returns (uint256 amountForUser_)
    {
        amountForUser_ = _getStaking(protocol_).unstake(amount_, CallContext({
            user: msg.sender,
            agent: agent_,
            agentShare: _validate(msg.sender, protocol_, agent_, address(0))
        }));
    }

    /// @inheritdoc IUserEntrypoint
    function unstakeAll(address protocol_, address agent_)
        external
        returns (uint256 amountForUser_)
    {
        amountForUser_ = _getStaking(protocol_).unstakeAll(CallContext({
            user: msg.sender,
            agent: agent_,
            agentShare: _validate(msg.sender, protocol_, agent_, address(0))
        }));
    }

    /// @inheritdoc IUserEntrypoint
    function claimRewards(address protocol_, address agent_)
        external returns (uint256 rewards_)
    {
        rewards_ = _getStaking(protocol_).claimRewards(CallContext({
            user: msg.sender,
            agent: agent_,
            agentShare: _validate(msg.sender, protocol_, agent_, address(0))
        }));
    }

    /// @inheritdoc IUserEntrypoint
    function slashStaker(address protocol_, address user_, address agent_)
        external
    {
        _getStaking(protocol_).slash(user_,CallContext({
            user: msg.sender,
            agent: agent_,
            agentShare: _validate(msg.sender, protocol_, agent_, address(0))
        }));
    }

    /// @inheritdoc IUserEntrypoint
    function moveStake(address protocol_, address agent_, address partnerFrom_, address agentFrom_)
        external
        returns (uint256 amountMoved_)
    {
        amountMoved_ = _getStaking(protocol_).moveStake(partnerFrom_, agentFrom_, CallContext({
            user: msg.sender,
            agent: agent_,
            agentShare: _validate(msg.sender, protocol_, agent_, address(0))
        }));
    }

    // --------------------- Private & internal functions ---------------------

    /// @notice Gets the staking contract for the protocol
    /// @param protocol_    The address of the protocol
    /// @return staking  The staking contract
    function _getStaking(address protocol_) internal view returns (IStaking) {
        return IStaking(IProtocolToken(protocol_).protocolConfig().stakingContract());
    }

    /// @notice Validates the user, agent and IO token and returns the agent fee share if everything is valid
    /// @param user_     The address of the user
    /// @param protocol_ The address of the protocol
    /// @param agent_    The address of the agent
    /// @param ioToken_  The address of the IO token
    /// @return          The agent feeshare
    function _validate(address user_, address protocol_, address agent_, address ioToken_) internal virtual view returns (Fees memory);
}
