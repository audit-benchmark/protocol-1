// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IImmutableState} from "../../interfaces/common/IImmutableState.sol";
import "../../interfaces/common/structs.sol";

/// @notice Immutable state for the factory contract
abstract contract ImmutableState is IImmutableState {

    // --------------------------------- State ---------------------------------

    /// @inheritdoc IImmutableState
    address public immutable override uniswapV4PoolManager;

    /// @inheritdoc IImmutableState
    address public immutable override uniswapV4PositionManager;

    /// @inheritdoc IImmutableState
    address public immutable override uniswapRouter;

    /// @inheritdoc IImmutableState
    address public immutable override uniswapPermit2;

    // ------------------------------ Constructor -----------------------------
    // wake-disable unchecked-return-value

    /// @notice Sets the immutable state
    /// @param addresses_  The addresses of the integration contracts
    constructor(IntegrationAddresses memory addresses_) {
        require(
            address(0) != addresses_.poolMan &&
            address(0) != addresses_.posMan &&
            address(0) != addresses_.router &&
            address(0) != addresses_.permit2,
            ConstructorZeroAddress()
        );

        uniswapV4PoolManager     = addresses_.poolMan;
        uniswapV4PositionManager = addresses_.posMan;
        uniswapRouter            = addresses_.router;
        uniswapPermit2           = addresses_.permit2;
    }
}
