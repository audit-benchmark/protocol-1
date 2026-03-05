// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IRolesProtocol} from "./IRolesProtocol.sol";
import {IFactoryChild} from "../common/IFactoryChild.sol";
import {IPausable} from "../common/IPausable.sol";
import "../../interfaces/common/structs.sol";

/// @notice Defines and holds the configuration (including roles) for the protocol token and its staking contract
interface IProtocolConfig is IRolesProtocol, IPausable, IFactoryChild {

    // -------------------------------- Events --------------------------------

    // placeholder

    // -------------------------------- Errors --------------------------------

    /// @notice If the account is limited (can't receive tokens) or the amount beeing transferred exceeds the limits
    error AccountIsLimited();

    /// @notice If the user is frozen
    error AccountIsFrozen();

    /// @notice If parameter in basis points (percentage) is out of limit
    error BpsValueOutOfLimit(uint16 value, uint16 minLimit, uint16 maxLimit);

    /// @notice If array lengths don't match
    error MismatchedArrayLengths();

    /// @notice If staking contract is already deployed
    error ContractWasAlreadySetTo(address contract_);

    /// @notice If shares don't sum to 100%
    error InvalidSharesSum();

    /// @notice If the sender is not the protocol hook
    error SenderNotProtocolHook();

    // ---------------------- Public & external functions ---------------------

    /// @notice Initializes the protocol config
    /// @param issuer_      The address of the issuer
    /// @param protocolToken_  The address of the protocol token of which this config is for
    /// @param protocolHook_   The address of the protocol hook
    function initialize(address issuer_, address protocolToken_, address protocolHook_) external;

    /// @notice Initializes the staking contract and sets it as the staking contract for the protocol token
    /// @dev ONLY CALLABLE BY THE FACTORY
    /// @param stakingContract_  The address of the staking contract
    function setStakingContract(address stakingContract_) external;

    /// @notice Increases the exception amount for a limited account for the current transaction
    /// @param account_  The limited account to get exception (during this transaction) to receive tokens
    /// @param amount_   The amount of tokens the account can receive (CAN BE ALSO NEGATIVE)
    /// @dev Negative amount must be set, so multiple swaps do not increase the limit over the needed amount
    /// @dev Only callable by the protocol hook, valid till the end of the current transaction
    function giveExceptionToLimited(address account_, int256 amount_) external;

    // ------------------------- Validation functions -------------------------

    /// @notice Validates if the transfer is executable - checks pausable and limited / frozen accounts
    /// @param from_    The address of the sender
    /// @param to_      The address of the receiver
    /// @param amount_  The amount of tokens to be transferred
    function validateTransfer(address from_, address to_, uint256 amount_) external;

    /// @notice Validates if the claim fees operation is executable - checks pausable
    /// @return nativeToken_  The address of the native token to swap into
    function validateClaimFees() external view
        returns (address nativeToken_);

    /// @notice Validates if the operation is executable - checks pausable and reentrancy
    function validateNotPausedNotReentrant() external;

    /// @notice Validates if the mint/burn operation is executable - checks pausable and reentrancy
    /// @param isMint_   True if the operation is a mint, false if it is a burn
    /// @param user_     The address of the user (for fee discount)
    /// @return params_  The parameters loaded with config values for the operation
    function validateMintBurn(bool isMint_, address user_) external
        returns (OperationParams memory params_);

    // ----------------------- Roles controlled setters -----------------------

    /// @notice Allows setting multiple parameters in a single call (sender must have all the roles)
    /// @param params_  The parameters for the protocol config
    function setMultipleParams(ProtocolTokenConfigParams memory params_) external;

    /// @notice Sets the revenue sharing structure
    /// @param shareholders_  Array of addresses that receive revenue shares
    /// @param shares_        Corresponding percentage shares for each shareholder (in basis points)
    function setRevenueShare(address[] calldata shareholders_, uint16[] calldata shares_) external;

    /// @notice Sets the fee structure
    /// @param fees_  The new fee structure
    function setFees(Fees calldata fees_) external;

    /// @notice Sets the minimum stake threshold
    /// @param threshold_  The new threshold
    function setMinStakeThreshold(uint16 threshold_) external;

    /// @notice Sets the LP disbalance limit
    /// @param limit_  The new limit
    function setLpDisbalanceLimit(uint16 limit_) external;

    /// @notice Sets the native token
    /// @param token_  The address of the native token
    function setNativeToken(address token_) external;

    /// @notice Sets the maximum mint amount
    /// @param amount_  The new maximum mint amount
    function setMaxMint(uint16 amount_) external;

    /// @notice Sets the maximum burn amount
    /// @param amount_  The new maximum burn amount
    function setMaxBurn(uint16 amount_) external;

    /// @notice Sets custom fee privileges for an account
    /// @param account_      The address of the account
    /// @param feeDiscount_  The custom fee structure
    function setAccountFeePrivileges(address account_, Fees calldata feeDiscount_) external;

    /// @notice Sets the freeze status for an account
    /// @param account_   The address of the account
    /// @param isFrozen_  The new freeze status
    function setAccountFreeze(address account_, bool isFrozen_) external;

    /// @notice Sets the account limit for an account
    /// @param account_    The address of the account
    /// @param isLimited_  The new limit status
    function setAccountLimit(address account_, bool isLimited_) external;

    /// @notice Sets an account limit exception
    /// @param account_      The address of the account
    /// @param isException_  Whether the account is an exception
    function setAccountLimitException(address account_, bool isException_) external;

    // ------------------------- View & pure functions ------------------------

    /// @notice Address of the protocol token associated with this protocol config
    function protocolToken() external view returns (address);

    /// @notice Address of the staking contract associated with this protocol token
    function stakingContract() external view returns (address);

    /// @notice Minimum stake threshold (in basis points)
    function minStakeThreshold() external view returns (uint16);

    /// @notice LP disbalance limit (in basis points)
    function lpDisbalanceLimit() external view returns (uint16);

    /// @notice Native token used for payouts
    function nativeToken() external view returns (address);

    /// @notice Maximum amount that can be minted in one block (in basis points)
    function maxMint() external view returns (uint16);

    /// @notice Maximum amount that can be burned in one block (in basis points)
    function maxBurn() external view returns (uint16);

    /// @notice Frozen accounts can't transfer tokens (send or receive)
    function frozenAccounts(address) external view returns (bool);

    /// @notice Limited accounts can receive tokens only from accounts that are on the exception list
    /// @notice Limited accounts can send tokens freely to other accounts
    function limitedAccounts(address) external view returns (bool);

    /// @notice Exception list of accounts that are allowed to send tokens even to limited accounts
    function accountLimitExceptions(address) external view returns (bool);

    // ---------------------- Explicit getter functions -----------------------

    /// @notice Gets the revenue sharing structure
    /// @return shareholders_  Array of addresses that receive revenue shares
    /// @return shares_        Corresponding percentage shares for each shareholder (in basis points)
    function getRevenueShare() external view returns (address[] memory shareholders_, uint16[] memory shares_);

    /// @notice Gets the fee structure
    /// @return The current fee structure
    function getFees() external view returns (Fees memory);

    /// @notice Gets the fee discount for a user
    /// @param user_ The address of the user
    /// @return The fee discount structure for the user
    function getDiscount(address user_) external view returns (Fees memory);
}
