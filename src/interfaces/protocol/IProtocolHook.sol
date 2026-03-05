// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";

import "../../interfaces/common/structs.sol";

/// @notice Interface for the Uniswap V4 hook implementation allowing swaps on limited accounts
interface IProtocolHook is IHooks {

    // -------------------------------- Errors --------------------------------

    /// @notice If an account is not allowed by factory (or factory owner) to add liquidity (or allow pools)
    /// @param account  The account address
    error LiquidityProviderNotAllowed(address account);

    /// @notice If the caller is not the factory owner
    /// @param sender  The sender address
    error SenderCantAllowPools(address sender);

    /// @notice If a pool is not allowed by factory (or factory owner) to add liquidity
    /// @param poolKey  The pool key
    error PoolNotAllowed(PoolKey poolKey);

    // ---------------------- Public & external functions ---------------------

    /// @notice Registers a protocol token and its config
    /// @dev Only the factory can register a protocol token and its config
    /// @param protocolToken_   The address of the protocol token
    /// @param protocolConfig_  The address of the protocol config
    /// @dev Only the factory can register a protocol token and its config
    function registerProtocolToken(address protocolToken_, address protocolConfig_) external;

    /// @notice Allows multiple pools to be able to (work) be inicialized with protocol hook
    /// @param pools_  The pools to allow
    /// @dev Only protocol token can allow its pools
    function allowPools(CollateralPool[] memory pools_) external;

    /// @notice Allows a pool to be able to (work) be inicialized with protocol hook
    /// @param token0_  The token0 address
    /// @param token1_  The token1 address
    /// @param fee_     The fee
    /// @dev Only factory owner can allow additional pools (for example native fee pool)
    function allowPool(address token0_, address token1_, uint24 fee_) external;

    /// @notice Allows an account to add liquidity to on specificified pool
    /// @dev Only the factory owner can allow / deny an account to add liquidity to a specific pool
    /// @param account_    The account to allow
    /// @param token0_     The token0 address
    /// @param token1_     The token1 address
    /// @param fee_        The fee
    /// @param isAllowed_  Whether the account is allowed to add liquidity
    /// @dev Only factory owner can allow additional liquidity providers (protocol tokens enabled implicitly)
    function setAllowedLiquidityProvider(address account_, address token0_, address token1_, uint24 fee_, bool isAllowed_) external;

    // ------------------------- View & pure functions ------------------------

    /// @notice Returns the pool ID for a given token pair and fee
    /// @param token0_   The token0 address
    /// @param token1_   The token1 address
    /// @param fee_      The fee
    /// @return poolId_  The pool ID
    function getPoolId(address token0_, address token1_, uint24 fee_) external view returns (PoolId);

    /// @notice Returns whether an account is allowed to add liquidity to a specific pool
    /// @param account_  The account address
    /// @param poolId_   The pool ID
    /// @return          True if the account is allowed to add liquidity to the pool, false otherwise
    function allowedLPsOnPool(address account_, PoolId poolId_) external view returns (bool);

    /// @notice Returns whether a pool is allowed to be used with this hook
    /// @param poolId_  The pool ID
    /// @return         True if the pool is allowed, false otherwise
    function allowedPools(PoolId poolId_) external view returns (bool);
}
