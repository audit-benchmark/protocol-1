// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Pausable}      from "@openzeppelin/contracts/utils/Pausable.sol";
import {TransientSlot} from "@openzeppelin/contracts/utils/TransientSlot.sol";

import {RolesProtocol}               from "./RolesProtocol.sol";
import {IProtocolConfig}             from "../../interfaces/protocol/IProtocolConfig.sol";
import {IPausable}                from "../../interfaces/common/IPausable.sol";
import {ReentrancyGuardTransient} from "../../libraries/ReentrancyGuardTransient.sol";
import "../../interfaces/common/structs.sol";

/// @notice Defines and holds the configuration (including roles) for the protocol token and its staking contract
contract ProtocolConfig is
    IProtocolConfig,
    RolesProtocol,
    Pausable,
    ReentrancyGuardTransient
{
    using TransientSlot for *;

    // --------------------------------- State --------------------------------

    /// @notice The slot for the transient storage of exception for limited accounts
    /// @dev computed as: keccak256(abi.encodePacked("limited-accounts-exception.slot-offset"))
    bytes32 internal constant _LIMITED_ACCOUNT_EXCEPTION = 0xbd0d09d26d6bba154dba18107de9d12c9dd7e2f8c008f69fa85ad9344863b034;

    /// @inheritdoc IProtocolConfig
    address public protocolToken;
    /// @inheritdoc IProtocolConfig
    address public stakingContract;

    /// @notice Protocol hook address
    address internal protocolHook;

    /// @notice Revenue sharing shareholders
    address[] internal revenueShareholders;

    /// @notice Revenue sharing shares (in basis points)
    uint16[] internal revenueShares;

    /// @notice Fee structure for the protocol operations
    Fees internal fees;

    /// @inheritdoc IProtocolConfig
    uint16 public minStakeThreshold;

    /// @inheritdoc IProtocolConfig
    uint16 public lpDisbalanceLimit;

    /// @inheritdoc IProtocolConfig
    address public nativeToken;

    /// @inheritdoc IProtocolConfig
    uint16 public maxMint;

    /// @inheritdoc IProtocolConfig
    uint16 public maxBurn;

    /// @notice Custom fee discounts for specific accounts
    /// @dev Mapping: account => its fee discount
    mapping(address => Fees) internal discount;

    /// @inheritdoc IProtocolConfig
    /// @dev Mapping: account => is frozen
    mapping(address => bool) public frozenAccounts;

    /// @inheritdoc IProtocolConfig
    /// @dev Mapping: account => is limited
    mapping(address => bool) public limitedAccounts;

    /// @inheritdoc IProtocolConfig
    /// @dev Mapping: account => is exception
    mapping(address => bool) public accountLimitExceptions;

    // ------------------------------ Initializer -----------------------------

    /// @inheritdoc IProtocolConfig
    function initialize(address issuer_, address protocolToken_, address protocolHook_)
        external
        proxyInitializer
    {
        _initRolesProtocol(issuer_);

        // Limit Uniswap V4 Pool Manager - it can't receive Protocol Tokens as liquidity from anyone
        limitedAccounts[_factoryDuringConstruction().uniswapV4PoolManager()] = true;

        // Set the protocol token and give it exception (so it can add liquidity)
        protocolToken = protocolToken_;
        accountLimitExceptions[protocolToken] = true;

        // Set the protocol hook
        protocolHook = protocolHook_;
    }

    // ------------------------------ Modifiers ------------------------------

    /// @notice Modifier to check if the caller is the protocol hook
    modifier onlyProtocolHook() {
        require(msg.sender == protocolHook, SenderNotProtocolHook());
        _;
    }

    // ---------------------- Public & external functions ---------------------

    /// @inheritdoc IProtocolConfig
    function setStakingContract(address newStakingContract_) external
        onlyProxy
        onlyFactory
    {
        address oldStakingContract = stakingContract;
        require(oldStakingContract == address(0), ContractWasAlreadySetTo(oldStakingContract));
        stakingContract = newStakingContract_;
    }

    /// @inheritdoc IProtocolConfig
    function giveExceptionToLimited(address account_, int256 amount_) external
        onlyProtocolHook
    {
        int256 exceptionAmount = _getLimitedAccountExceptionSlotFor(account_).tload();
        _getLimitedAccountExceptionSlotFor(account_).tstore(amount_ + exceptionAmount);
    }

    // ------------------------- Validation functions -------------------------

    /// @inheritdoc IProtocolConfig
    /// @dev Any form of transfers from/to frozen accounts are forbidden
    /// @dev Any form of transfers to limited accounts are forbidden unless the sender is an exception
    function validateTransfer(address from_, address to_, uint256 amount_) external
        whenNotPaused
    {
        // Can't transfer with frozen accounts
        require(!frozenAccounts[to_] && !frozenAccounts[from_], AccountIsFrozen());

        // if the receiver is limited, proceed with the exception check
        if (limitedAccounts[to_]) {

            // if the sender has a permanent exception, pass
            if (accountLimitExceptions[from_]) {
                return;
            }

            int256 signedAmount = int256(amount_);
            require(signedAmount >= 0, AccountIsLimited());

            // Otherwise, load transient exception amount and check it's enough
            int256 exceptionAmount = _getLimitedAccountExceptionSlotFor(to_).tload();
            require(exceptionAmount >= signedAmount, AccountIsLimited());

            // Store the remaining exception amount
            _getLimitedAccountExceptionSlotFor(to_).tstore(exceptionAmount - signedAmount);
        }
    }

    /// @inheritdoc IProtocolConfig
    function validateClaimFees() external view
        whenNotPaused
        returns (address nativeToken_)
    {
        nativeToken_ = nativeToken;
    }

    /// @inheritdoc IProtocolConfig
    function validateNotPausedNotReentrant() public
        nonReentrant
        whenNotPaused   
    {}

    /// @inheritdoc IProtocolConfig
    function validateMintBurn(bool isMint_, address user_) external
        returns (OperationParams memory)
    {
        validateNotPausedNotReentrant();
        if (isMint_) {
            return OperationParams({
                stakingContract: stakingContract,
                userOpDiscount: discount[user_].mint,
                feeOp: fees.mint,
                lpDisbalanceLimit: lpDisbalanceLimit,
                maxOp: maxMint
            });
        } else {
            return OperationParams({
                stakingContract: stakingContract,
                userOpDiscount: discount[user_].burn,
                feeOp: fees.burn,
                lpDisbalanceLimit: lpDisbalanceLimit,
                maxOp: maxBurn
            });
        }
    }

    // ----------------------- Roles controlled setters -----------------------

    /// @inheritdoc IPausable
    function pause() external
    {
        _onlyWith(SET_PAUSE_ROLE);
        _pause();
    }

    /// @inheritdoc IPausable
    function unpause() external
    {
        _onlyWith(SET_PAUSE_ROLE);
        _unpause();
    }

    /// @inheritdoc IProtocolConfig
    /// @dev Calls multiple setters in single call - sender must have all the roles
    function setMultipleParams(ProtocolTokenConfigParams memory params_) external {

        setFees(params_.fees);
        setMinStakeThreshold(params_.minStakeThreshold);
        setLpDisbalanceLimit(params_.lpDisbalanceLimit);
        setNativeToken(params_.nativeToken);
        setMaxMint(params_.maxMint);
        setMaxBurn(params_.maxBurn);

        // Set frozen accounts
        if (params_.frozenAccounts.length > 0) {
            _onlyWith(SET_USER_FREEZE_ROLE);
            for (uint256 i = 0; i < params_.frozenAccounts.length; i++) {
                frozenAccounts[params_.frozenAccounts[i]] = true;
            }
        }

        // Set limited accounts
        if (params_.limitedAccounts.length > 0) {
            _onlyWith(SET_CONTRACT_LIMIT_ROLE);
            for (uint256 i = 0; i < params_.limitedAccounts.length; i++) {
                limitedAccounts[params_.limitedAccounts[i]] = true;
            }
        }
    }

    /// @inheritdoc IProtocolConfig
    function setRevenueShare(address[] memory shareholders_, uint16[] memory shares_) external
    {
        _onlyWith(SET_REVENUE_SHARE_ROLE);
        // Check arrays are same length
        require(shareholders_.length == shares_.length, MismatchedArrayLengths());

        // Check that shares sum to 100%
        uint256 totalShares = 0;
        for (uint256 i = 0; i < shares_.length; i++) {
            totalShares += shares_[i];
        }
        require(totalShares == Const.BPS_DENOMINATOR, InvalidSharesSum());

        // Distribute current revenue using the old rules
        // @note OK: fee router is deployed and approved by the factory
        // wake-disable-next-line reentrancy
        feeRouter.splitRevenue(address(this));

        // Clear existing arrays
        delete revenueShareholders;
        delete revenueShares;

        // Copy new values
        for (uint256 i = 0; i < shareholders_.length; i++) {
            revenueShareholders.push(shareholders_[i]);
            revenueShares.push(shares_[i]);
        }
    }

    /// @inheritdoc IProtocolConfig
    function setFees(Fees memory fees_) public
    {
        _onlyWith(SET_FEES_ROLE);
        require(fees_.mint <= Const.MAX_MINT_FEE, BpsValueOutOfLimit(fees_.mint, 0, Const.MAX_MINT_FEE));
        require(fees_.burn <= Const.MAX_BURN_FEE, BpsValueOutOfLimit(fees_.burn, 0, Const.MAX_BURN_FEE));
        require(fees_.prof <= Const.MAX_PROF_FEE, BpsValueOutOfLimit(fees_.prof, 0, Const.MAX_PROF_FEE));
        require(fees_.mngm <= Const.MAX_MNGM_FEE, BpsValueOutOfLimit(fees_.mngm, 0, Const.MAX_MNGM_FEE));

        fees = fees_;
    }

    /// @inheritdoc IProtocolConfig
    function setMinStakeThreshold(uint16 threshold_) public
    {
        _onlyWith(SET_MIN_STAKE_THRESHOLD_ROLE);
        require(threshold_ <= Const.MAX_MIN_STAKE_THRESHOLD, BpsValueOutOfLimit(threshold_, 0, Const.MAX_MIN_STAKE_THRESHOLD));

        minStakeThreshold = threshold_;
    }

    /// @inheritdoc IProtocolConfig
    function setLpDisbalanceLimit(uint16 limit_) public
    {
        _onlyWith(SET_LP_DISBALANCE_LIMIT_ROLE);
        require(
            limit_ >= Const.MIN_LP_DISBALANCE_LIMIT &&
            limit_ <= Const.MAX_LP_DISBALANCE_LIMIT,
            BpsValueOutOfLimit(limit_, Const.MIN_LP_DISBALANCE_LIMIT, Const.MAX_LP_DISBALANCE_LIMIT)
        );
        lpDisbalanceLimit = limit_;
    }

    /// @inheritdoc IProtocolConfig
    function setNativeToken(address token_) public
    {
        _onlyWith(SET_NATIVE_TOKEN_ROLE);
        nativeToken = token_;
    }

    /// @inheritdoc IProtocolConfig
    function setMaxMint(uint16 amount_) public
    {
        _onlyWith(SET_MAX_MINT_ROLE);
        require(
            amount_ >= Const.MIN_MAX_MINT_BURN &&
            amount_ <= Const.BPS_DENOMINATOR,
            BpsValueOutOfLimit(amount_, Const.MIN_MAX_MINT_BURN, Const.BPS_DENOMINATOR)
        );
        maxMint = amount_;
    }

    /// @inheritdoc IProtocolConfig
    function setMaxBurn(uint16 amount_) public
    {
        _onlyWith(SET_MAX_BURN_ROLE);
        require(
            amount_ >= Const.MIN_MAX_MINT_BURN &&
            amount_ <= Const.BPS_DENOMINATOR,
            BpsValueOutOfLimit(amount_, Const.MIN_MAX_MINT_BURN, Const.BPS_DENOMINATOR)
        );
        maxBurn = amount_;
    }

    /// @inheritdoc IProtocolConfig
    function setAccountFeePrivileges(address account_, Fees calldata feeDiscount_) external
    {
        _onlyWith(SET_USER_FEE_PRIVILEGES_ROLE);
        require(feeDiscount_.mint <= Const.MAX_USER_FEE_PRIVILEGES, BpsValueOutOfLimit(feeDiscount_.mint, 0, Const.MAX_USER_FEE_PRIVILEGES));
        require(feeDiscount_.burn <= Const.MAX_USER_FEE_PRIVILEGES, BpsValueOutOfLimit(feeDiscount_.burn, 0, Const.MAX_USER_FEE_PRIVILEGES));
        require(feeDiscount_.prof <= Const.MAX_USER_FEE_PRIVILEGES, BpsValueOutOfLimit(feeDiscount_.prof, 0, Const.MAX_USER_FEE_PRIVILEGES));
        require(feeDiscount_.mngm <= Const.MAX_USER_FEE_PRIVILEGES, BpsValueOutOfLimit(feeDiscount_.mngm, 0, Const.MAX_USER_FEE_PRIVILEGES));

        discount[account_] = feeDiscount_;
    }

    /// @inheritdoc IProtocolConfig
    function setAccountFreeze(address account_, bool isFrozen_) external
    {
        _onlyWith(SET_USER_FREEZE_ROLE);
        frozenAccounts[account_] = isFrozen_;
    }

    /// @inheritdoc IProtocolConfig
    function setAccountLimit(address account_, bool isLimited_) external
    {
        _onlyWith(SET_CONTRACT_LIMIT_ROLE);
        limitedAccounts[account_] = isLimited_;
    }

    /// @inheritdoc IProtocolConfig
    function setAccountLimitException(address account_, bool isException_) external
    {
        _onlyWith(SET_CONTRACT_LIMIT_EXCEPTION_ROLE);
        accountLimitExceptions[account_] = isException_;
    }

    // ------------------------- View & pure functions ------------------------

    /// @inheritdoc IPausable
    function paused() public view override(IPausable, Pausable) returns (bool) {
        return super.paused();
    }

    /// @inheritdoc IProtocolConfig
    function getFees() external view returns (Fees memory) {
        return fees;
    }

    /// @inheritdoc IProtocolConfig
    function getDiscount(address account_) external view returns (Fees memory) {
        return discount[account_];
    }

    /// @inheritdoc IProtocolConfig
    function getRevenueShare()
        external view
        returns (address[] memory shareholders_, uint16[] memory shares_)
    {
        return (revenueShareholders, revenueShares);
    }

    // --------------------- Private & internal functions ---------------------

    function _getLimitedAccountExceptionSlotFor(address account_) internal pure
        returns (TransientSlot.Int256Slot slot_)
    {
        slot_ = keccak256(abi.encodePacked(account_, _LIMITED_ACCOUNT_EXCEPTION)).asInt256();
    }
}
