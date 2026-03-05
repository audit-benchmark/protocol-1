// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {BasePartner} from "./BasePartner.sol";
import {IPartner}    from "../../interfaces/partner/IPartner.sol";
import "../../interfaces/common/structs.sol";

/// @notice Implements the compliant version, which by default denies all users, protocol tokens and input/output tokens, but allows to whitelist them
contract PartnerCompliant is BasePartner {

    // -------------------------------- State ---------------------------------

    /// @notice Mapping: user address => is whitelisted
    mapping(address => bool) public whitelistedUsers;

    /// @notice Mapping: protocol token address => is whitelisted
    mapping(address => bool) public whitelistedProtocolTokens;

    /// @notice Mapping: IO token address => is whitelisted
    mapping(address => bool) public whitelistedIOTokens;

    // ------------------------------ Initializer -----------------------------

    /// @notice Initializes the compliant partner contract
    /// @param metadata_  The metadata of the partner
    /// @param owner_     The address of the partner operator (owner)
    function initialize(SubjectMetadataJur memory metadata_, address owner_) external
        proxyInitializer
    {
        _initBasePartner(metadata_, owner_, true);
    }

    // ---------------------- Public & external functions ---------------------

    /// @inheritdoc IPartner
    function allowUser(address user_, bool allow_) external
        onlyProxy
        onlyOwner
    {
        whitelistedUsers[user_] = allow_;
    }

    /// @inheritdoc IPartner
    function allowProtocolToken(address token_, bool allow_) external
        onlyProxy
        onlyOwner
    {
        whitelistedProtocolTokens[token_] = allow_;
    }

    /// @inheritdoc IPartner
    function allowIOToken(address token_, bool allow_) external
        onlyProxy
        onlyOwner
    {
        whitelistedIOTokens[token_] = allow_;
    }

    // ------------------------- View & pure functions ------------------------

    /// @inheritdoc IPartner
    function isUserAllowed(address user_) public view override returns (bool) {
        return whitelistedUsers[user_];
    }

    /// @inheritdoc IPartner
    function isProtocolTokenAllowed(address protocolToken_) public view override returns (bool) {
        return whitelistedProtocolTokens[protocolToken_];
    }

    /// @inheritdoc IPartner
    function isIOTokenAllowed(address ioToken_) public view override returns (bool) {
        return whitelistedIOTokens[ioToken_];
    }
}
