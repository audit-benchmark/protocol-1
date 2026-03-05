// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Ownable}      from "../common/Ownable.sol";
import {IFactory}     from "../../interfaces/factory/IFactory.sol";
import {IFeeRouter}   from "../../interfaces/feerouter/IFeeRouter.sol";
import {IProtocolToken}  from "../../interfaces/protocol/IProtocolToken.sol";
import {IProtocolConfig} from "../../interfaces/protocol/IProtocolConfig.sol";
import "../../interfaces/common/structs.sol";

/// @notice Extension of the Factory contract that handles fee distribution and claims
contract FeeRouter is IFeeRouter, Ownable {

    // -------------------------------- State --------------------------------

    /// @inheritdoc IFeeRouter
    /// @dev Address used when distributting fees to factory owner, who is defined by role (we don't know his address)
    address public constant ownerFeeTreasury = address(0xCafe);

    /// @notice Address of the factory
    IFactory internal factory;

    /// @notice Mapping: token => claimant => claimable amount
    mapping(address => mapping(address => uint256)) public claimable;

    // ------------------------------ Constructor -----------------------------

    /// @notice Constructor
    /// @param owner_  The address of the owner operator of the created contract
    constructor(address owner_) {
        _initOwnable(owner_);
    }

    // ------------------------------- Modifiers ------------------------------

    /// @notice Ensures the caller is a token or staking contract created by the factory
    modifier onlyFactoryChild() {
        require(factory.tokens(msg.sender) || factory.stakings(msg.sender), NotFactoryChild());
        _;
    }

    /// @notice Ensures the caller is a valid protocol token
    modifier onlyValidProtocolToken(address token_) {
        require(factory.tokens(token_), NotProtocolToken(token_));
        _;
    }

    // ---------------------- Public & external functions ---------------------

    /// @inheritdoc IFeeRouter
    function setFactory(address factory_) external onlyOwner {
        require(address(factory) == address(0), AlreadySet());
        require(factory_ != address(0), FactoryZeroAddress());
        require(IFactory(factory_).feeRouter() == address(this), FeeRouterMismatch(factory_, address(this)));

        factory = IFactory(factory_);
    }

    /// @inheritdoc IFeeRouter
    function distributeFees(
        address token_,
        uint256 amount_,
        uint16 discount_,
        uint16 factoryFee_,
        uint16 partnerShare_,
        uint16 agentShare_,
        address partnerOwner_,
        address agent_
    )
        external
        onlyFactoryChild
        returns (uint256 distributed)
    {
        // No fee to distribute
        if (factoryFee_ == 0 || amount_ == 0) return 0;

        // Intermediate results to save gas
        uint256 amountXfee = amount_ * (Const.BPS_DENOMINATOR - discount_) * factoryFee_;
        uint256 amountXfeeXpartner = amountXfee * partnerShare_;

        // Calculate the fees - The precision loss should be only in wei (acceptable here)
        // wake-disable divide-before-multiply
        uint256 factoryFee = amountXfee / (uint256(Const.BPS_DENOMINATOR) ** 2);
        uint256 partnerFee = amountXfeeXpartner / (uint256(Const.BPS_DENOMINATOR) ** 3);
        uint256 agentFee = (amountXfeeXpartner * agentShare_) / (uint256(Const.BPS_DENOMINATOR) ** 4);
        // wake-enable

        // Charge minimum fees
        if (factoryFee == 0) { // if factory is 0, agent and partner must be 0 too
            if (amount_ == 1) {
                factoryFee = 1;
            } else if (amount_ == 2) {
                factoryFee = 2; // 1 (after sharing with partner)
                partnerFee = 1;
            }
            else {
                factoryFee = 3; // 1 (after sharing with partner)
                partnerFee = 2; // 1 (after sharing with agent)
                agentFee = 1;
            }
        }

        distributed = factoryFee; // save the total amount of fees distributed before subtracting shares

        factoryFee -= partnerFee; // factory shares fee with partner
        partnerFee -= agentFee;   // partner shares fee with agent

        address factoryAddress = address(factory); // cache

        // update the claimable amounts
        claimable[token_][factoryAddress]  += factoryFee;
        claimable[token_][partnerOwner_] += partnerFee;
        claimable[token_][agent_]        += agentFee;

        emit FeesDistributed(factoryAddress, token_, factoryFee);
        emit FeesDistributed(partnerOwner_, token_, partnerFee);
        emit FeesDistributed(agent_, token_, agentFee);

        return distributed;
    }

    /// @inheritdoc IFeeRouter
    function distributeFeesToFactory(uint256 amount_)
        external
        onlyValidProtocolToken(msg.sender)
    {
        address factoryAddress = address(factory); // cache

        // add the fees to the factory's claimable amount
        claimable[msg.sender][factoryAddress] += amount_;

        emit FeesDistributed(factoryAddress, msg.sender, amount_);
    }

    /// @inheritdoc IFeeRouter
    function splitRevenue(address token_) external
    {
        address factoryAddress = address(factory); // cache

        // return if there's no fee to distribute
        uint256 feeToSplit = claimable[token_][factoryAddress];
        if (feeToSplit == 0) {
            return;
        }

        // the caller must be a valid protocol token
        require(factory.tokens(token_), NotProtocolToken(token_));

        // clear the factory's claimable amount
        claimable[token_][factoryAddress] = 0;

        // get the shareholders and shares of the token
        (address[] memory shareholders, uint16[] memory shares) = IProtocolToken(token_).protocolConfig().getRevenueShare();

        if (shareholders.length == 0) { // if no shareholders are defined
            claimable[token_][ownerFeeTreasury] += feeToSplit; // distribute all to factory owner's treasury
            emit FeesMoved(factoryAddress, ownerFeeTreasury, token_, feeToSplit);
        } else { // otherwise distribute the factory's claimable amount to the shareholders
            uint256 remainingFee = feeToSplit;

            for (uint256 i = 0; i < shareholders.length; i++) {

                uint256 feeForShareholder;
                if (i == shareholders.length - 1) {   // if last iteration
                    feeForShareholder = remainingFee; // use the remaining fee amount
                } else {
                    // Precision loss here is fine - see above
                    // wake-disable-next-line divide-before-multiply
                    feeForShareholder = (feeToSplit * shares[i]) / Const.BPS_DENOMINATOR;
                }
                remainingFee -= feeForShareholder;

                claimable[token_][shareholders[i]] += feeForShareholder;
                emit FeesMoved(factoryAddress, shareholders[i], token_, feeForShareholder);
            }
        }
    }

    /// @inheritdoc IFeeRouter
    function claim(address claimant_, address token_, uint256 amount_, UniversalRouterParams memory swap_) public
        onlyValidProtocolToken(token_)
        returns (uint256)
    {
        // Fees for the factory must be distributed to the factory owner or shareholders
        require(claimant_ != address(factory), CannotClaimForFactory());

        // if the factory owner is claiming, move the fees from his treasury to his address
        if (factory.isFactoryOwner(claimant_)) {
            uint256 treasuryBalance = claimable[token_][ownerFeeTreasury];
            claimable[token_][claimant_] += treasuryBalance;
            claimable[token_][ownerFeeTreasury] = 0;
            emit FeesMoved(ownerFeeTreasury, claimant_, token_, treasuryBalance);
        }

        uint256 claimableAmount = claimable[token_][claimant_];

        if (claimableAmount == 0) {
            return 0; // no fees to claim
        }

        if (amount_ == type(uint256).max) {
            // if amount is max, claim all available
            amount_ = claimableAmount;
        } else {
            // if amount is not max, verify it's not greater than the claimable amount
            require(amount_ <= claimableAmount, InsufficientBalance());
        }

        // can't overflow because amount <= claimableAmount in all cases
        unchecked {
            claimable[token_][claimant_] -= amount_;
        }

        // @note OK: no reentrancy possible here, token_ was already checked to be deployed by the factory
        // wake-disable-next-line reentrancy
        (address nativeToken, uint256 nativeAmount) = IProtocolToken(token_).claimFees(claimant_, amount_, swap_);

        emit FeesClaimed(claimant_, token_, amount_, nativeToken, nativeAmount);

        return amount_;
    }

    /// @inheritdoc IFeeRouter
    function multiClaim(address[] calldata claimants_, address[] calldata tokens_, uint256[] calldata amounts_, UniversalRouterParams[] calldata swaps_) external
        returns (uint256[] memory)
    {
        // validate the input
        require(tokens_.length > 0, InvalidArrayLength());
        require(tokens_.length == amounts_.length, InvalidArrayLength());
        require(tokens_.length == swaps_.length, InvalidArrayLength());

        // save the amounts claimed
        uint256[] memory amountsClaimed = new uint256[](tokens_.length);

        for (uint256 i = 0; i < tokens_.length; i++) {
            amountsClaimed[i] = claim(claimants_[i], tokens_[i], amounts_[i], swaps_[i]);
        }

        return amountsClaimed;
    }
}
