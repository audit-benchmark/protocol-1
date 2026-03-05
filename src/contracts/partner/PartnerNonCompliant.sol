// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {BasePartner} from "./BasePartner.sol";
import {IPartner}    from "../../interfaces/partner/IPartner.sol";
import "../../interfaces/common/structs.sol";

/// @notice Implements the non-compliant version, which by default allows all users, protocol tokens and input/output tokens, but allows to blacklist them
contract PartnerNonCompliant is BasePartner {

    // -------------------------------- State ---------------------------------

    /// @notice Mapping: user address => is blacklisted
    mapping(address => bool) public blacklistedUsers;

    /// @notice Mapping: protocol token address => is blacklisted
    mapping(address => bool) public blacklistedProtocolTokens;

    /// @notice Mapping: IO token address => is blacklisted
    mapping(address => bool) public blacklistedIOTokens;

    // ------------------------------ Initializer -----------------------------

    /// @notice Initializes the non-compliant partner contract
    /// @param metadata_  The metadata of the partner
    /// @param owner_     The address of the partner operator (owner)
    function initialize(SubjectMetadataJur memory metadata_, address owner_) external
        proxyInitializer
    {
        _initBasePartner(metadata_, owner_, false);
    }

    // ---------------------- Public & external functions ---------------------

    /// @inheritdoc IPartner
    function allowUser(address user_, bool allow_) external
        onlyProxy
        onlyOwner
    {
        if (allow_) {
            delete blacklistedUsers[user_];
        } else {
            blacklistedUsers[user_] = true;
        }
    }

    /// @inheritdoc IPartner
    function allowProtocolToken(address token_, bool allow_) external
        onlyProxy
        onlyOwner
    {
        if (allow_) {
            delete blacklistedProtocolTokens[token_];
        } else {
            blacklistedProtocolTokens[token_] = true;
        }
    }

    /// @inheritdoc IPartner
    function allowIOToken(address token_, bool allow_) external
        onlyProxy
        onlyOwner
    {
        if (allow_) {
            delete blacklistedIOTokens[token_];
        } else {
            blacklistedIOTokens[token_] = true;
        }
    }

    // ------------------------- View & pure functions ------------------------

    /// @inheritdoc IPartner
    function isUserAllowed(address user_) public view override returns (bool) {
        return !blacklistedUsers[user_];
    }

    /// @inheritdoc IPartner
    function isProtocolTokenAllowed(address protocolToken_) public view override returns (bool) {
        return !blacklistedProtocolTokens[protocolToken_];
    }

    /// @inheritdoc IPartner
    function isIOTokenAllowed(address ioToken_) public view override returns (bool) {
        return !blacklistedIOTokens[ioToken_];
    }
}
