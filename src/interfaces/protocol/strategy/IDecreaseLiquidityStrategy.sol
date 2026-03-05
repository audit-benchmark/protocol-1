// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {LiquidityCalculator} from "../../../contracts/protocol/strategy/libraries/LiquidityCalculator.sol";
import "../../../interfaces/common/structs.sol";

/// @notice Interface for decreasing the liquidities of all positions the ProtocolToken holds
interface IDecreaseLiquidityStrategy {

    // -------------------------------- Events --------------------------------

    /// @notice Emitted when liquidity is decreased
    /// @param protocolToken        The address of the protocol token
    /// @param protocolAmount       The amount of protocol tokens removed
    /// @param collateralToken   The address of the collateral token
    /// @param collateralAmount  The amount of collateral tokens removed
    event LiquidityDecreased(address indexed protocolToken, uint256 protocolAmount, address indexed collateralToken, uint256 collateralAmount);

    // -------------------------------- Errors --------------------------------

    // placeholder

    // ---------------------- Public & external functions ---------------------

    /// @notice Decreases the liquidity of all the collateral pools.
    /// @dev Burns the protocol tokens & spends the collaterals either by:
    /// (1) swapping the collaterals for the tokenOut_ and transferring it to the receiver_; or
    /// (2) transferring the collaterals directly to the receiver_ (tokenOut_ = 0x0, swaps_ = [])
    /// @dev DOES NOT TRANSFER the protocol tokens from user (fees must be deducted first).
    /// @dev Burn fee MUST BE calculated BEFORE calling this function.
    /// @dev "burned from user" == @param amountIn_ (burns the FULL amountIn_ of the protocol tokens from the THIS CONTRACT)
    /// @dev Does transfer ALL the released collaterals (or swapped tokenOut_) to the receiver_.
    /// ---
    /// @param pools_             The pools to decrease the liquidity on
    /// @param protocolTotalSupply_  The total supply of the protocol token
    /// @param amountIn_          The amount of the protocol token to be burned from the sender
    /// @param burnDiffLimit_     The limit for the difference between actual protocol token distribution in LPs and the distribution by weight (in basis points)
    /// @return burnedFromLPs_    The amount of protocol tokens burned from the liquidity positions (LPs)
    /// @return params_           The parameters for the liquidity decrease
    function calculateLiquiditiesDecrease(
        CollateralPool[] memory pools_,
        uint256 protocolTotalSupply_,
        uint256 amountIn_,
        uint16 burnDiffLimit_
    ) external view returns (uint256 burnedFromLPs_, LiquidityCalculator.Params[] memory params_);

    /// @notice Executes the liquidity decrease on the pools
    /// @param pools_     The pools to decrease the liquidity on
    /// @param p_         The parameters for the liquidity decrease
    /// @param receiver_  The address to receive the collateral tokens
    function executeLiquiditiesDecrease(
        CollateralPool[] memory pools_,
        LiquidityCalculator.Params[] memory p_,
        address receiver_
    ) external;
}
