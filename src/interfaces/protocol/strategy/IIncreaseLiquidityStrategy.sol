// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {LiquidityCalculator} from "../../../contracts/protocol/strategy/libraries/LiquidityCalculator.sol";
import "../../../interfaces/common/structs.sol";

/// @notice Interface for increasing the liquidities of all positions the ProtocolToken holds
interface IIncreaseLiquidityStrategy {

    // -------------------------------- Events --------------------------------

    /// @notice Emitted when liquidity is increased
    /// @param protocolToken        The address of the protocol token
    /// @param protocolAmount       The amount of protocol tokens added
    /// @param collateralToken   The address of the collateral token
    /// @param collateralAmount  The amount of collateral tokens added
    event LiquidityIncreased(address indexed protocolToken, uint256 protocolAmount, address indexed collateralToken, uint256 collateralAmount);
    // -------------------------------- Errors --------------------------------

    // placeholder

    // ---------------------- Public & external functions ---------------------

    /// @notice Increases the liquidity of all the collateral pools.
    /// @dev Mints more protocol tokens & obtains the collaterals either by:
    /// (1) transferring the tokenIn_ from the sender_ and swapping it for the collaterals in defined ratios (transfers_ = []); or
    /// (2) transferring the collaterals directly from the sender_ (tokenIn_ = 0x0, amountIn_ = 0, swaps_ = [])
    /// @dev DOES NOT TRANSFER the minted protocol tokens to user (fees must be deducted first).
    /// @dev Mint fee MUST BE calculated AFTER calling this function.
    /// @dev Does take the FULL amountIn_ of the tokenIn_ from user.
    /// @dev Does transfer the input token to the contract (no fees here).
    /// ---
    /// @param pools            The pools to increase the liquidity on
    /// @param sender_         The address of the sender
    /// @param mintDiffLimit_  The limit for the difference between actual minted and minted by weight (in basis points)
    /// @param transfers_      The amounts of the collateral tokens (for transferring)
    /// @param swaps_          The swap executions passed to uniswap router (for swapping)
    /// @param tokenIn_        The input token (for swapping)
    /// @param amountIn_       The amount of the input token (for swapping)
    /// @return mintedToLPs_   The amount of protocol tokens minted to the liquidity positions (LPs)
    /// @return mintedToUser_  The amount of protocol tokens that should be transferred to the user (does not include mint fee)
    /// @return params_        The parameters for the liquidity increase
    function calculateLiquiditiesIncrease(
        CollateralPool[] memory pools,
        address sender_,
        uint16 mintDiffLimit_,
        uint256[] memory transfers_,
        UniversalRouterParams[] memory swaps_,
        address tokenIn_,
        uint256 amountIn_
    ) external returns (uint256 mintedToLPs_, uint256 mintedToUser_, LiquidityCalculator.Params[] memory params_);

    /// @notice Executes the liquidity increase on the pools
    /// @param pools_  The pools to increase the liquidity on
    /// @param p_      The parameters for the liquidity increase
    function executeLiquiditiesIncrease(
        CollateralPool[] memory pools_,
        LiquidityCalculator.Params[] memory p_
    ) external;
}
