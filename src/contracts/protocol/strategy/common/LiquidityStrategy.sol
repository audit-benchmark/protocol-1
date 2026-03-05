// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20}           from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Commands}         from "@uniswap/universal-router/contracts/libraries/Commands.sol";
import {IUniversalRouter} from "@uniswap/universal-router/contracts/interfaces/IUniversalRouter.sol";
import {Currency}         from "@uniswap/v4-core/src/types/Currency.sol";
import {PoolKey}          from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Actions}          from "@uniswap/v4-periphery/src/libraries/Actions.sol";
import {IPositionManager} from "@uniswap/v4-periphery/src/interfaces/IPositionManager.sol";
import {IV4Router}        from "@uniswap/v4-periphery/src/interfaces/IV4Router.sol";

import {DynamicSlot}        from "../../../common/DynamicSlot.sol";
import {Strategy}           from "./Strategy.sol";
import {ILiquidityStrategy} from "../../../../interfaces/protocol/strategy/common/ILiquidityStrategy.sol";
import "../../../../interfaces/common/structs.sol";

/// @notice Defines common fee collection function for increasing and decreasing liquidity strategies
abstract contract LiquidityStrategy is ILiquidityStrategy, Strategy {

    using DynamicSlot for AddressOf;

    // ------------------------------ Constructor -----------------------------

    /// @notice Deploys the liquidity strategy contract and sets the dynamic addresses for the Uniswap V4 contracts
    /// @param addresses_  The addresses of the Uniswap V4 contracts
    constructor(IntegrationAddresses memory addresses_) Strategy(addresses_) {}

    // ---------------------- Public & external functions ---------------------

    /// @inheritdoc ILiquidityStrategy
    /// @dev claiming based on the guide:  https://docs.uniswap.org/contracts/v4/guides/position-manager#collecting-fees
    /// @dev swapping based on the guide:  https://docs.uniswap.org/contracts/v4/quickstart/swap#37-returning-the-result
    function collectFees(CollateralPool[] memory pools_) external
        onlyProxy
    {
        // 1) Collect fees from all the positions
        {
            // Prepare actions and params for PositionManager
            uint256 actionsLength = 2 * pools_.length; // 2 actions for each pool to collect fees
            uint8[] memory actions = new uint8[](actionsLength);
            bytes[] memory params = new bytes[](actionsLength);

            for (uint256 i; i < pools_.length; i++) {
                uint256 protocolToken = 2 * i; // token of the first action
                actions[protocolToken] = uint8(Actions.DECREASE_LIQUIDITY); // decrease the liquidity by 0 == take fees
                params[protocolToken] = abi.encode(pools_[i].tokenId, 0, 0, 0, "");

                address collateralToken = _getCollateralToken(pools_[i].poolKey, pools_[i].token0IsProtocolToken);

                protocolToken++; // move to the second action
                if (i == pools_.length - 1) { // if last pool
                    actions[protocolToken] = uint8(Actions.TAKE_PAIR); // take both tokens (protocol token & collateral)
                    params[protocolToken] = abi.encode(pools_[i].poolKey.currency0, pools_[i].poolKey.currency1, address(this));
                } else {
                    actions[protocolToken] = uint8(Actions.CLOSE_CURRENCY); // take only the collateral token
                    params[protocolToken] = abi.encode(Currency.wrap(collateralToken));
                }
            }

            // Execute fee collection in a single call
            IPositionManager positionManager = IPositionManager(AddressOf.IPositionManager.getDynamic());
            // @note OK: PositionManager is set by the factory
            // wake-disable-next-line reentrancy
            positionManager.modifyLiquidities(abi.encode(_encodeActions(actions), params), block.timestamp);
        }

        // 2) Swap all the collateral tokens into protocol tokens using the pools
        {
            // 2.1) Count non-zero amounts
            uint256 nonZeroSwaps = 0;
            uint128[] memory amounts = new uint128[](pools_.length);

            for (uint256 i; i < pools_.length; i++) {
                address collateralToken = _getCollateralToken(pools_[i].poolKey, pools_[i].token0IsProtocolToken);
                amounts[i] = uint128(IERC20(collateralToken).balanceOf(address(this)));
                if (amounts[i] > Const.DUST_TO_IGNORE) nonZeroSwaps++;
            }

            // 2.2) If there are any non-zero collateral amounts, swap them into protocol tokens
            if (nonZeroSwaps > 0) {
                // 2.2.1) Prepare actions and params
                uint256 actionsLength = 2 * nonZeroSwaps + 1; // 2 actions for each swap + 1 action for taking out the protocol tokens
                uint8[] memory actions = new uint8[](actionsLength);
                bytes[] memory params = new bytes[](actionsLength);

                uint256 actionToken = 0;
                for (uint256 i; i < pools_.length; i++) {
                    if (amounts[i] <= Const.DUST_TO_IGNORE) continue; // Skip zero amounts

                    PoolKey memory key = pools_[i].poolKey;
                    address collateralToken = _getCollateralToken(key, pools_[i].token0IsProtocolToken);
                    // 2.2.2) Swap the collateral token into protocol token
                    actions[actionToken] = uint8(Actions.SWAP_EXACT_IN_SINGLE);
                    params[actionToken] = abi.encode(
                        IV4Router.ExactInputSingleParams({
                            poolKey: key,
                            zeroForOne: !pools_[i].token0IsProtocolToken,
                            amountIn: amounts[i],
                            amountOutMinimum: Const.ZERO_SLIPPAGE,
                            hookData: bytes("")
                        })
                    );
                    actionToken++;

                    // 2.2.3) (Pay for swap) Actions.SETTLE_ALL - address input_token, uint128 amountIn
                    actions[actionToken] = uint8(Actions.SETTLE_ALL);
                    params[actionToken] = abi.encode(collateralToken, amounts[i]);
                    actionToken++;
                }

                // 2.2.4) (Take swap output) Actions.TAKE_ALL - address output_token, uint128 amountOutMinimum
                actions[actionToken] = uint8(Actions.TAKE_ALL);
                params[actionToken] = abi.encode(address(this), Const.ZERO_SLIPPAGE);
                actionToken++;

                // 2.2.5) Execute the swaps
                // Prepare command and input for Universal Router
                bytes memory commands = abi.encodePacked(uint8(Commands.V4_SWAP));
                bytes[] memory inputs = new bytes[](1);

                // Combine actions and params into inputs
                inputs[0] = abi.encode(_encodeActions(actions), params);

                // Execute the swaps
                IUniversalRouter router = IUniversalRouter(AddressOf.IUniversalRouter.getDynamic());
                router.execute(commands, inputs, block.timestamp);
            }
        }
    }

    // --------------------- Private & internal functions ---------------------

    /// @notice Encodes uint8 array without array length prefix (removes array_length)
    /// @param actions_  The uint8 array to encode
    /// @return result_  The packed bytes without array length prefix
    function _encodeActions(uint8[] memory actions_) internal pure
        returns (bytes memory result_)
    {
        for (uint i = 0; i < actions_.length; i++) {
            // encode as single and concat
            result_ = bytes.concat(result_, abi.encodePacked(actions_[i]));
        }
    }
}
