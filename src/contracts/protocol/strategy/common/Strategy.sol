// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20}    from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {IPermit2}  from "@uniswap/permit2/src/interfaces/IPermit2.sol";
import {PoolKey}   from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Currency}  from "@uniswap/v4-core/src/types/Currency.sol";

import {DynamicSlot}   from "../../../common/DynamicSlot.sol";
import {AddressSetter} from "./AddressSetter.sol";
import {IStrategy}     from "../../../../interfaces/protocol/strategy/common/IStrategy.sol";
import "../../../../interfaces/common/structs.sol";

/// @notice Defines common functions for all the strategies
abstract contract Strategy is IStrategy, AddressSetter {

    using SafeERC20 for IERC20;
    using DynamicSlot for AddressOf;

    // ------------------------------ Constructor -----------------------------

    /// @notice Deploys the strategy contract and sets the dynamic addresses for the Uniswap V4 contracts
    /// @dev Necessary step allowing to call view functions directly by interface call instead of dynamic delegatecall
    /// @dev Dynamic calls cannot be made from view functions (not even to view functions)
    /// @dev We can't tell in advance if the caller will modify the state
    /// @param addresses_  The addresses of the Uniswap V4 contracts
    constructor(IntegrationAddresses memory addresses_) {
        _initAddressSetter(addresses_);
    }

    // --------------------- Private & internal functions ---------------------

    /// @notice Approves the input token so it can be transferred out by the spender
    /// @param tokenIn_   The input token
    /// @param amountIn_  The minimal amount of the input token to be spent by the spender
    /// @param spender_   The spender allowed to spend the token
    function _approveTokenFor(address tokenIn_, uint256 amountIn_, address spender_) internal {
        // Native token is not approved, but sent as part of the transaction
        if (tokenIn_ == address(0)) return;

        IPermit2 permit2 = IPermit2(AddressOf.IPermit2.getDynamic());

        // Get the remaining allowance
        (uint160 remainingAllowance, , ) = permit2.allowance(address(this), tokenIn_, spender_);

        // Check allowance and (re-)approve if needed
        if (remainingAllowance < amountIn_) {
            // Max approval 1: on the token contract - for the permit2 contract
            IERC20(tokenIn_).forceApprove(address(permit2), type(uint256).max);
            // Max approval 2: on the permit2 contract - for the router - for the specified token
            // @note OK: Permit2 address is set by the factory
            // wake-disable-next-line reentrancy
            permit2.approve(tokenIn_, spender_, type(uint160).max, type(uint48).max);
        }
    }

    // ------------------------- View & pure functions ------------------------

    /// @notice Gets the collateral token from a pool
    /// @param poolKey_           The pool key
    /// @param token0IsProtocolToken_     Whether the token0 is the protocol token
    /// @return collateralToken_  Collateral token
    function _getCollateralToken(PoolKey memory poolKey_, bool token0IsProtocolToken_) internal pure
        returns (address collateralToken_)
    {
        if (token0IsProtocolToken_)
            return Currency.unwrap(poolKey_.currency1);
        else
            return Currency.unwrap(poolKey_.currency0);
    }

    /// @notice Gets the amounts of the protocol and collateral tokens based on the token0IsProtocolToken_ parameter
    /// @param amount0_                 The amount of the token0
    /// @param amount1_                 The amount of the token1
    /// @param token0IsProtocolToken_   Whether the token0 is the protocol token
    /// @return protocolTokenAmount_       The amount of the protocol token
    /// @return collateralTokenAmount_  The amount of the collateral token
    function _getTokenAmounts(uint256 amount0_, uint256 amount1_, bool token0IsProtocolToken_) internal pure
        returns (uint256 protocolTokenAmount_, uint256 collateralTokenAmount_)
    {
        if (token0IsProtocolToken_)
            return (amount0_, amount1_);
        else
            return (amount1_, amount0_);
    }
}
