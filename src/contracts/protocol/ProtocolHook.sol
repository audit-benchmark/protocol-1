// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {BaseHook}              from "@openzeppelin/uniswap-hooks/src/base/BaseHook.sol";
import {Hooks}                 from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {IHooks}                from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {IPoolManager}          from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {Currency}              from "@uniswap/v4-core/src/types/Currency.sol";
import {BalanceDelta}          from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {BalanceDeltaLibrary}   from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {ModifyLiquidityParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {SwapParams}            from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {PoolKey}               from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";

import {PoolKeyHelper}  from "./strategy/libraries/PoolKeyHelper.sol";
import {FactoryChild}   from "../common/FactoryChild.sol";
import {ImmutableState} from "../common/ImmutableState.sol";
import {IProtocolConfig}   from "../../interfaces/protocol/IProtocolConfig.sol";
import {IProtocolHook}     from "../../interfaces/protocol/IProtocolHook.sol";
import {IMsgSender}     from "../../libraries/IMsgSender.sol";
import "../../interfaces/common/structs.sol";

/// @notice Contract registered on ProtocolToken pools, which enables swaps and adding liquidity
contract ProtocolHook is IProtocolHook, BaseHook, FactoryChild, ImmutableState {

    using PoolIdLibrary for PoolKey;
    using BalanceDeltaLibrary for BalanceDelta;

    // --------------------------------- State --------------------------------

    /// @dev Constant for clearly highlighting enabled permissions
    bool private constant _PERMISSION_ENABLED = true;

    /// @dev Mapping: Protocol Token address => Protocol Config address
    mapping(address => address) internal configs;

    /// @inheritdoc IProtocolHook
    /// @dev Mapping: Provider account address => Pool Key => is allowed
    mapping(address => mapping(PoolId => bool)) public allowedLPsOnPool;

    /// @inheritdoc IProtocolHook
    /// @dev Mapping: Pool ID => is allowed
    mapping(PoolId => bool) public allowedPools;

    // ------------------------------ Constructor -----------------------------

    /// @notice Initializes the ProtocolHook contract
    /// @param addresses_  The addresses of the integration contracts
    constructor(IntegrationAddresses memory addresses_)
        ImmutableState(addresses_)
        BaseHook(IPoolManager(addresses_.poolMan))
    {
        // owner is `0xDead` to signal this contract is unowned
        _initFactoryChild(address(0xDead));
    }

    // ------------------------------ Modifiers ------------------------------

    /// @notice Only allow calls from the allowed pools
    modifier onlyAllowedPool(PoolKey calldata key_) {
        require(allowedPools[key_.toId()], PoolNotAllowed(key_));
        _;
    }

    /// @notice Only allow calls from protocol token deployed by the factory
    modifier onlyProtocolToken() {
        require(factory.tokens(msg.sender), SenderCantAllowPools(msg.sender));
        _;
    }

    // ---------------------- Public & external functions ---------------------

    /// @inheritdoc IProtocolHook
    function registerProtocolToken(address protocolToken_, address protocolConfig_) external
        onlyFactory
    {
        // Set the protocol config
        configs[protocolToken_] = protocolConfig_;
    }

    /// @inheritdoc IProtocolHook
    function allowPools(CollateralPool[] memory pools_) external
        onlyProtocolToken
    {
        for (uint256 i; i < pools_.length; i++) {
            allowedPools[pools_[i].poolKey.toId()] = true;
        }
    }

    /// @inheritdoc IProtocolHook
    function allowPool(address token0_, address token1_, uint24 fee_) external
        onlyFactoryOwner
    {
        (PoolKey memory poolKey, ) = PoolKeyHelper.createPoolKey(token0_, token1_, fee_, address(this));
        allowedPools[poolKey.toId()] = true;
    }

    /// @inheritdoc IProtocolHook
    function setAllowedLiquidityProvider(address account_, address token0_, address token1_, uint24 fee_, bool isAllowed_) external
        onlyFactoryOwner
    {
        (PoolKey memory poolKey, ) = PoolKeyHelper.createPoolKey(token0_, token1_, fee_, address(this));
        allowedLPsOnPool[account_][poolKey.toId()] = isAllowed_;
    }

    // --------------------------------- Hooks --------------------------------

    /// @inheritdoc IHooks
    function beforeInitialize(
        address /*sender*/,
        PoolKey calldata key,
        uint160 /*sqrtPriceX96*/
    )
        external view override(BaseHook, IHooks)
        onlyPoolManager
        onlyAllowedPool(key) // Pool key must be allowed in advance
        returns (bytes4)
    {
        // This hook will be only willing to work with allowed pools
        return BaseHook.beforeInitialize.selector;
    }

    /// @inheritdoc IHooks
    function afterSwap(
        address /*sender*/,
        PoolKey calldata key,
        SwapParams calldata /*params*/,
        BalanceDelta delta,
        bytes calldata /*hookData*/
    )
        external override(BaseHook, IHooks)
        onlyPoolManager
        onlyAllowedPool(key)
        returns (bytes4, int128)
    {
        // Load tokens and check if any exception may be needed
        (address token0, address config0, int128 amount0) = _loadAsProtocolToken(key, delta, 0);
        (address token1, address config1, int128 amount1) = _loadAsProtocolToken(key, delta, 1);

        if (!_isSomeExceptionNeeded(config0, config1))
            return (BaseHook.afterSwap.selector, 0);

        // Don't need to know the sender - anyone can swap, with any router - there are no other restrictions
        address msgSender = address(0xDead);

        _giveExceptionToLimited(msgSender, token0, config0, amount0);
        _giveExceptionToLimited(msgSender, token1, config1, amount1);

        return (BaseHook.afterSwap.selector, 0);
    }

    /// @inheritdoc IHooks
    function afterAddLiquidity(
        address /*sender*/,
        PoolKey calldata key,
        ModifyLiquidityParams calldata /*params*/,
        BalanceDelta delta,
        BalanceDelta /*feesAccrued*/,
        bytes calldata /*hookData*/
    )
        external override(BaseHook, IHooks)
        onlyPoolManager
        onlyAllowedPool(key)
        returns (bytes4, BalanceDelta)
    {
        // Load tokens and get the sender
        (address token0, address config0, int128 amount0) = _loadAsProtocolToken(key, delta, 0);
        (address token1, address config1, int128 amount1) = _loadAsProtocolToken(key, delta, 1);

        address msgSender = IMsgSender(uniswapV4PositionManager).msgSender();

        // Check if any exception may be needed - using sender from position manager (protocol token calls it directly)
        if (!_isSomeExceptionNeeded(token0, config0, token1, config1, msgSender))
            return (BaseHook.afterAddLiquidity.selector, delta);

        // If the caller used universal router, it will be sender of position manager (and we want original sender)
        if (msgSender == uniswapRouter)
            msgSender = IMsgSender(uniswapRouter).msgSender();

        // Only valid liquidity provider – either implicitly (some protocol token) or explicitly (by setAllowedLiquidityProvider)
        require(_isSenderAllowed(key, msgSender, token0, config0, token1, config1), LiquidityProviderNotAllowed(msgSender));

        _giveExceptionToLimited(msgSender, token0, config0, amount0);
        _giveExceptionToLimited(msgSender, token1, config1, amount1);

        return (BaseHook.afterAddLiquidity.selector, delta);
    }

    // ------------------------- View & pure functions ------------------------

    /// @inheritdoc BaseHook
    function getHookPermissions() public pure override
        returns (Hooks.Permissions memory)
    {
        return Hooks.Permissions({
            beforeInitialize: _PERMISSION_ENABLED,
            afterInitialize: false,
            beforeAddLiquidity: false,
            afterAddLiquidity: _PERMISSION_ENABLED,
            beforeRemoveLiquidity: false,
            afterRemoveLiquidity: false,
            beforeSwap: false,
            afterSwap: _PERMISSION_ENABLED,
            beforeDonate: false,
            afterDonate: false,
            beforeSwapReturnDelta: false,
            afterSwapReturnDelta: false,
            afterAddLiquidityReturnDelta: false,
            afterRemoveLiquidityReturnDelta: false
        });
    }

    /// @inheritdoc IProtocolHook
    function getPoolId(address token0_, address token1_, uint24 fee_) external view
        returns (PoolId)
    {
        (PoolKey memory poolKey, ) = PoolKeyHelper.createPoolKey(token0_, token1_, fee_, address(this));
        return poolKey.toId();
    }

    // --------------------- Private & internal functions ---------------------

    /// @notice Checks if the token is the protocol token
    /// @param token_   The token
    /// @param config_  The protocol config
    function _giveExceptionToLimited(address sender_, address token_, address config_, int128 amount_) internal
    {
        // We need to give (also can give) exception only if all of the following are true:
        // (1). Config is not address(0) => token_ is the protocol token
        //      (we can't give exception on non-protocol tokens)
        // (2). Sender is not the protocol token => we need to give exception only if sender is not the same protocol token
        //      (protocol token itself already have permanent exception to send protocol tokens INTO the limited accounts)
        // (3). Amount not zero => we need to update exception only if amount is not zero
        //      (for zero amount, we don't need to give exception, because no transfer will be made)
        if (
            /* (1) */ config_ != address(0) &&
            /* (2) */ sender_ != token_   &&
            /* (3) */ amount_ != 0
        )
            // @note OK: config is trusted – deployed and registered by the factory
            // wake-disable-next-line reentrancy
            IProtocolConfig(config_).giveExceptionToLimited(uniswapV4PoolManager, amount_);
    }

    // ------------------------- View & pure functions ------------------------

    /// @notice Loads the token details for the given currency and delta
    /// @param key_           The pool key of – protocol token and some collateral token
    /// @param delta_         The balance delta of the token
    /// @param tokenNumber_   The number of the token (0 or 1)
    /// @return protocolToken_   The address of the token
    /// @return protocolConfig_  The address of the protocol config if token is the protocol token, otherwise address(0)
    /// @return protocolAmount_  The amount of protocol tokens to set special exception for, otherwise 0
    function _loadAsProtocolToken(PoolKey memory key_, BalanceDelta delta_, uint8 tokenNumber_) internal view
        returns (address protocolToken_, address protocolConfig_, int128 protocolAmount_)
    {
        if (tokenNumber_ == 0) {
            protocolToken_ = Currency.unwrap(key_.currency0);
            protocolConfig_ = configs[protocolToken_];
            protocolAmount_ = -delta_.amount0(); // negative = sender taken from the pool (owes to the pool)
        } else {
            protocolToken_ = Currency.unwrap(key_.currency1);
            protocolConfig_ = configs[protocolToken_];
            protocolAmount_ = -delta_.amount1(); // negative = sender taken from the pool (owes to the pool)
        }
    }

    /// @notice Checks if any exception may be needed to be given to the limited account
    /// @param config0_  The protocol config of token0
    /// @param config1_  The protocol config of token1
    /// @return          True if any of the exceptions may be needed, otherwise false
    function _isSomeExceptionNeeded(address config0_, address config1_) internal pure
        returns (bool)
    {
        if (config0_ != address(0)) // token0 is protocol token
            return true;

        if (config1_ != address(0)) // token1 is protocol token
            return true;

        return false;
    }

    /// @notice Checks if any exception may be needed to be given to the limited account
    /// @param token0_     The token0
    /// @param config0_    The protocol config of token0
    /// @param token1_     The token1
    /// @param config1_    The protocol config of token1
    /// @param msgSender_  The sender of the transaction
    /// @return            True if any of the exceptions may be needed, otherwise false
    function _isSomeExceptionNeeded(address token0_, address config0_, address token1_, address config1_, address msgSender_) internal pure
        returns (bool)
    {
        if (config0_ != address(0) && token0_ != msgSender_) // token0 is protocol token and msgSender_ is not this protocol token
            return true;

        if (config1_ != address(0) && token1_ != msgSender_) // token1 is protocol token and msgSender_ is not this protocol token
            return true;

        return false;
    }

    /// @notice Checks if the sender is allowed to add liquidity to the pool - either explicitly (any account) or implicitly (some protocol token)
    /// @param key_        The pool key
    /// @param msgSender_  The sender of the transaction
    /// @param token0_     The token0
    /// @param config0_    The protocol config of token0 (to check if token0 is protocol token -> protocol tokens are always valid liquidity providers)
    /// @param token1_     The token1
    /// @param config1_    The protocol config of token1 (to check if token1 is protocol token -> protocol tokens are always valid liquidity providers)
    function _isSenderAllowed(PoolKey calldata key_, address msgSender_, address token0_, address config0_, address token1_, address config1_) internal view
        returns (bool)
    {
        return (
            allowedLPsOnPool[msgSender_][key_.toId()]            ||
            (config0_ != address(0) && token0_ == msgSender_) || // token0 is protocol token & sender (at the same time) => protocol is provider, implicitly valid
            (config1_ != address(0) && token1_ == msgSender_)    // token1 is protocol token & sender (at the same time) => protocol     is provider, implicitly valid
        );
    }
}
