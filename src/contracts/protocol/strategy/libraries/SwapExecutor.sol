// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20}           from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Commands}         from "@uniswap/universal-router/contracts/libraries/Commands.sol";
import {IUniversalRouter} from "@uniswap/universal-router/contracts/interfaces/IUniversalRouter.sol";
import {Actions}          from "@uniswap/v4-periphery/src/libraries/Actions.sol";
import {ActionConstants}  from "@uniswap/v4-periphery/src/libraries/ActionConstants.sol";

import "../../../../interfaces/common/structs.sol";

/// @notice Library for controlled swap execution for the Universal Router
library SwapExecutor {

    // -------------------------------- Errors --------------------------------

    /// @notice If given routing contains invalid commands, actions or custom recipient
    error CommandNotAllowed(uint8 command, uint8 action);

    /// @notice If given routing contains invalid commands, actions or custom recipient
    error CommandHasInvalidAddress(address expected, address actual);

    /// @notice If router spent different value than expected
    error RouterSpentDifferentValue(address token, uint256 expectedBalanceAfter, uint256 actualBalanceAfter);

    // -------------------------- Internal functions --------------------------

    /// @notice Swaps an already transferred input token for the output token using a given path
    /// @notice Verifies the amount of input token is exactly spent and the output amount is increased
    /// @dev If tokenInBalanceAfter_ is type(uint256).max, the output amount is not checked
    /// @dev based on the guide:  https://docs.uniswap.org/contracts/v4/quickstart/swap
    /// @param tokenIn_              The input token
    /// @param tokenOut_             The output token
    /// @param tokenInAmount_        The amount of the input token to be swapped
    /// @param tokenInBalanceAfter_  The expected amount of the input token after the swap
    /// @param swap_                 The swap execution passed to uniswap router
    /// @return outputAmount         The amount of the output token received from the swap
    function swapExactInputByPath(
        IUniversalRouter router_,
        address tokenIn_,
        address tokenOut_,
        uint256 tokenInAmount_,
        uint256 tokenInBalanceAfter_,
        UniversalRouterParams memory swap_
    )
        internal
        returns (uint256 outputAmount)
    {
        // Verify the given routing is valid
        _onlyValidUniversalRouterParams(swap_);

        // If the input and output tokens are the same one, return the input amount
        if (tokenOut_ == tokenIn_)
            return tokenInAmount_;

        // Get the balance of the output token before the swap
        uint256 tokenOutBalanceBefore = IERC20(tokenOut_).balanceOf(address(this));

        // Execute the given execution
        // @audit Router must be trusted, otherwise reentrancy is possible
        router_.execute(swap_.commands, swap_.inputs, swap_.deadline);

        // Calculate and verify the output amount
        uint256 tokenOutBalanceAfter = IERC20(tokenOut_).balanceOf(address(this));
        require(
            tokenOutBalanceAfter > tokenOutBalanceBefore,
            RouterSpentDifferentValue(tokenOut_, tokenOutBalanceBefore + 1, tokenOutBalanceAfter)
        );
        unchecked { // No overflow possible - checked above
            outputAmount = tokenOutBalanceAfter - tokenOutBalanceBefore;
        }

        // Skip check if max amount is used
        if (tokenInBalanceAfter_ == type(uint256).max)
            return outputAmount;

        // Check if exact amount of input tokens were spent during the swap execution
        require(
            IERC20(tokenIn_).balanceOf(address(this)) == tokenInBalanceAfter_,
            RouterSpentDifferentValue(tokenIn_, tokenInBalanceAfter_, IERC20(tokenIn_).balanceOf(address(this)))
        );

        return outputAmount;
    }

    // ---------------------------- Pure functions ----------------------------

    /// @notice Modifier to check if the commands are from the allowed list
    /// @param execution_  The swap execution
    function _onlyValidUniversalRouterParams(UniversalRouterParams memory execution_) private pure {
        // loop through all given commands, execute them and pass along outputs as defined
        for (uint256 commandToken = 0; commandToken < execution_.commands.length; commandToken++) {

            // 1) Extract loop variables
            bytes1 command = execution_.commands[commandToken];
            bytes memory inputs = execution_.inputs[commandToken];
            // 2) Ensure V4 swap is not using custom recipient actions
            if (command == bytes1(uint8(Commands.V4_SWAP))) {
                // Decode the first parameter (bytes actions) from abi.encoded (bytes, bytes[])
                bytes memory actions;
                assembly ("memory-safe") {
                    // Skip the first 32 bytes (bytes length prefix) to point at the ABI-encoded data
                    let abiData := add(inputs, 0x20)
                    // Load the offset to the first bytes parameter from ABI data
                    let actionsOffset := mload(abiData)
                    // Point to the actual bytes data structure (abiData + offset)
                    actions := add(abiData, actionsOffset)
                }

                for (uint256 actionToken = 0; actionToken < actions.length; actionToken++) {
                    uint256 action = uint8(actions[actionToken]);

                    // NOTE: we don't need to check ALL V4 ACTIONS, because:
                    // - we do not allow positions modifications - Commands.V4_POSITION_MANAGER_CALL not allowed
                    // - Commands.V4_SWAP supports only swap related actions - see V4Router.sol

                    // We ban TAKE and TAKE_PORTION actions, because they allow to specify custom recipient
                    require(action != Actions.TAKE && action != Actions.TAKE_PORTION, CommandNotAllowed(uint8(Commands.V4_SWAP), uint8(action)));
                }
                continue;
            }

            // 3) Ensure custom recipient is not used for:
            address recipient;
            if (command == bytes1(uint8(Commands.SWEEP))) { // Sweep
                // Extract only the second parameter from abi.encoded (address, address, uint256)
                assembly ("memory-safe") {
                    // Skip the first 32 bytes (bytes length prefix) + skip first address (32 bytes)
                    // Then load the second address parameter
                    recipient := mload(add(inputs, 0x40))
                }
            } else { // V3/V2 swap
                require(
                    command <= bytes1(uint8(Commands.V3_SWAP_EXACT_OUT)) || // V3_SWAP_EXACT_IN or V3_SWAP_EXACT_OUT
                    command == bytes1(uint8(Commands.V2_SWAP_EXACT_IN))  ||
                    command == bytes1(uint8(Commands.V2_SWAP_EXACT_OUT)),
                    CommandNotAllowed(uint8(command), 0)
                );

                // Extract only the first parameter from abi.encoded (address, uint256, uint256, bytes, bool)
                assembly ("memory-safe") {
                    // Skip the first 32 bytes (bytes length prefix) to point at the ABI-encoded data
                    // Then load the first 32 bytes of ABI data which contains the address parameter
                    recipient := mload(add(inputs, 0x20))
                }
            }

            require(recipient == ActionConstants.MSG_SENDER, CommandHasInvalidAddress(ActionConstants.MSG_SENDER, recipient));
        }
    }
}
