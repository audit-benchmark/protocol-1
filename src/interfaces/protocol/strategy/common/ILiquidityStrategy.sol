// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../../../../interfaces/common/structs.sol";

/// @notice Interface for common liquidity strategy functions - collecting fees from LP positions
interface ILiquidityStrategy {

    // -------------------------------- Events --------------------------------

    // placeholder

    // -------------------------------- Errors --------------------------------

    // placeholder

    // ---------------------- Public & external functions ---------------------

    /// @notice Collects accumulated fees from all the positions and swaps all collateral tokens into protocol tokens using the pools
    /// @param pools_  The pools to collect fees from
    function collectFees(CollateralPool[] memory pools_) external;
}
