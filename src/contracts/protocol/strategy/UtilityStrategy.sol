// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20}           from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IUniversalRouter} from "@uniswap/universal-router/contracts/interfaces/IUniversalRouter.sol";
import {Commands}         from "@uniswap/universal-router/contracts/libraries/Commands.sol";
import {Currency}         from "@uniswap/v4-core/src/types/Currency.sol";
import {StateLibrary}     from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {IPoolManager}     from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {IPositionManager} from "@uniswap/v4-periphery/src/interfaces/IPositionManager.sol";
import {IV4Router}        from "@uniswap/v4-periphery/src/interfaces/IV4Router.sol";
import {Actions}          from "@uniswap/v4-periphery/src/libraries/Actions.sol";
import {LiquidityAmounts} from "@uniswap/v3-periphery/contracts/libraries/LiquidityAmounts.sol";

import {Strategy}         from "./common/Strategy.sol";
import {FullRange}        from "./libraries/FullRange.sol";
import {SwapExecutor}     from "./libraries/SwapExecutor.sol";
import {DynamicSlot}      from "../../common/DynamicSlot.sol";
import {IUtilityStrategy} from "../../../interfaces/protocol/strategy/IUtilityStrategy.sol";
import "../../../interfaces/common/structs.sol";

/// @notice Implements utility functions - swapping of fees into native tokens, refreshing approvals and viewing pools
/// @dev Implementation contract to be delegate-called from ProtocolToken
contract UtilityStrategy is IUtilityStrategy, Strategy {

    using DynamicSlot for AddressOf;
    using StateLibrary for IPoolManager;
    using SwapExecutor for IUniversalRouter;

    // ------------------------------ Constructor -----------------------------

    /// @notice Deploys the utility strategy contract and sets the dynamic addresses for the Uniswap V4 contracts
    /// @param addresses_  The addresses of the Uniswap V4 contracts
    constructor(IntegrationAddresses memory addresses_) Strategy(addresses_) {}

    // ---------------------- Public & external functions ---------------------

    /// @inheritdoc IUtilityStrategy
    function refreshUniswapApprovals(CollateralPool[] calldata pools_) external
        onlyProxy
    {
        address router = AddressOf.IUniversalRouter.getDynamic();
        address posMan = AddressOf.IPositionManager.getDynamic();

        // Approve the protocol token
        _approveTokenFor(address(this), type(uint256).max, posMan);

        for (uint256 i; i < pools_.length; i++) {
            // Approve all the collateral tokens
            address collateralToken = _getCollateralToken(pools_[i].poolKey, pools_[i].token0IsProtocolToken);
            _approveTokenFor(collateralToken, type(uint256).max, router);
            _approveTokenFor(collateralToken, type(uint256).max, posMan);
        }
    }

    /// @inheritdoc IUtilityStrategy
    function swapIntoNativeToken(
        address nativeToken_,
        uint256 tokenInAmount_,
        uint256 tokenInBalanceAfter_,
        UniversalRouterParams memory swap_
    )
        external
        onlyProxy
        returns (uint256 outputAmount)
    {
        IUniversalRouter router = IUniversalRouter(AddressOf.IUniversalRouter.getDynamic());
        return router.swapExactInputByPath(address(this), nativeToken_, tokenInAmount_, tokenInBalanceAfter_, swap_);
    }

    // ------------------------- View & pure functions ------------------------

    /// @inheritdoc IUtilityStrategy
    function getPoolState(CollateralPool memory pool_) external view
        returns (PoolState memory s_)
    {
        // Get the pool configuration
        s_.weightBps = pool_.weightBps;
        s_.collateral = _getCollateralToken(pool_.poolKey, pool_.token0IsProtocolToken);
        s_.uniLpFee = pool_.poolKey.fee;
        s_.tickSpacing = pool_.poolKey.tickSpacing;

        IPoolManager poolManager = IPoolManager(AddressOf.IPoolManager.getDynamic());
        IPositionManager positionManager = IPositionManager(AddressOf.IPositionManager.getDynamic());

        // Get current state of the pool – prices and ticks (current, lower, upper)
        (s_.priceCurrentQX96, s_.tickCurrent, , ) = poolManager.getSlot0(pool_.poolKey.toId());
        (s_.tickLower, s_.tickUpper) = FullRange.getFullRangeTicks(pool_.poolKey.tickSpacing);
        (s_.priceLowerQX96, s_.priceUpperQX96) = FullRange.getFullRangePrices(s_.tickLower, s_.tickUpper);

        // Get the liquidity of the position and calculate the reserves
        s_.liquidity = positionManager.getPositionLiquidity(pool_.tokenId);
        (uint256 token0Amount, uint256 token1Amount) =
            LiquidityAmounts.getAmountsForLiquidity(s_.priceCurrentQX96, s_.priceLowerQX96, s_.priceUpperQX96, s_.liquidity);

        (s_.reserveProtocolToken, s_.reserveCollateral) = _getTokenAmounts(token0Amount, token1Amount, pool_.token0IsProtocolToken);
    }
}
