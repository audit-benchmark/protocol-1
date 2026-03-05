// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20}           from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20}        from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {IUniversalRouter} from "@uniswap/universal-router/contracts/interfaces/IUniversalRouter.sol";
import {Commands}         from "@uniswap/universal-router/contracts/libraries/Commands.sol";
import {PoolKey}          from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolIdLibrary}    from "@uniswap/v4-core/src/types/PoolId.sol";
import {Currency}         from "@uniswap/v4-core/src/types/Currency.sol";
import {IPoolManager}     from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {IHooks}           from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {TickMath}         from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {StateLibrary}     from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {IV4Router}        from "@uniswap/v4-periphery/src/interfaces/IV4Router.sol";
import {IPositionManager} from "@uniswap/v4-periphery/src/interfaces/IPositionManager.sol";
import {Actions}          from "@uniswap/v4-periphery/src/libraries/Actions.sol";
import {ActionConstants}  from "@uniswap/v4-periphery/src/libraries/ActionConstants.sol";
import {LiquidityAmounts} from "@uniswap/v3-periphery/contracts/libraries/LiquidityAmounts.sol";
import {IPermit2}         from "@uniswap/permit2/src/interfaces/IPermit2.sol";

import {PoolKeyHelper}    from "../../../src/contracts/protocol/strategy/libraries/PoolKeyHelper.sol";
import {FullRange}        from "../../../src/contracts/protocol/strategy/libraries/FullRange.sol";

import "../../../src/interfaces/common/structs.sol";

contract UniswapV4Helper {

    using SafeERC20 for IERC20;
    using PoolIdLibrary for PoolKey;
    using StateLibrary for IPoolManager;

    // ------------------------------ State ---------------------------------

    IUniversalRouter public immutable router;
    IPoolManager public immutable poolManager;
    IPositionManager public immutable positionManager;
    IPermit2 public immutable permit2;

    IHooks public immutable hook;

    struct UniPool {
        PoolKey poolKey;
        int24 tickCurrent;
        uint160 priceCurrentQX96;
        uint128 liquidity;
        uint256 reserveToken0;
        uint256 reserveToken1;
    }

    // ------------------------------ Constructor -----------------------------

    constructor(IntegrationAddresses memory integrationAddresses_, address hook_) {
        router = IUniversalRouter(integrationAddresses_.router);
        poolManager = IPoolManager(integrationAddresses_.poolMan);
        positionManager = IPositionManager(integrationAddresses_.posMan);
        permit2 = IPermit2(integrationAddresses_.permit2);
        hook = IHooks(hook_);
    }

    // ---------------------- Public & external functions ---------------------

    /// @notice Builds a Universal Router params for a swap
    /// @param inputToken_   The input token
    /// @param outputToken_  The output token
    /// @param poolFee_      The pool fee
    /// @param amountIn_     The amount of input tokens to swap
    /// @return amountOut_   The amount of output tokens received
    function buildExactInputSingleSwap(
        address inputToken_,
        address outputToken_,
        uint24 poolFee_,
        bool useHook_,
        uint128 amountIn_
    ) public view returns (UniversalRouterParams memory) {

        // Encode V4Router actions
        bytes memory actions = abi.encodePacked(
            uint8(Actions.SWAP_EXACT_IN_SINGLE),
            uint8(Actions.SETTLE_ALL),
            uint8(Actions.TAKE_ALL)
        );

        IHooks hook_ = useHook_ ? hook : IHooks(address(0));
        (PoolKey memory key, bool token0IsFirst) = createPoolKey(inputToken_, outputToken_, poolFee_, hook_);

        // Actions.SWAP_EXACT_IN_SINGLE - IV4Router.ExactInputSingleParams
        bytes[] memory params = new bytes[](3);
        params[0] = abi.encode(
            IV4Router.ExactInputSingleParams({
                poolKey: key,
                zeroForOne: token0IsFirst,
                amountIn: amountIn_,
                amountOutMinimum: 1,
                hookData: bytes("")
            })
        );
        // Actions.SETTLE_ALL - address input_token, uint128 amountIn
        params[1] = abi.encode(token0IsFirst ? key.currency0 : key.currency1, amountIn_);
        // Actions.TAKE_ALL - address output_token, uint128 amountOutMinimum
        params[2] = abi.encode(token0IsFirst ? key.currency1 : key.currency0, 1);

        // Encode the Universal Router command
        bytes memory commands = abi.encodePacked(uint8(Commands.V4_SWAP));
        bytes[] memory inputs = new bytes[](1);

        // Combine actions and params into inputs
        inputs[0] = abi.encode(actions, params);

        return UniversalRouterParams({
            commands: commands,
            inputs: inputs,
            deadline: block.timestamp + 20
        });
    }

    function buildMintPosition(
        address firstToken_,
        address secondToken_,
        uint24 poolFee_,
        uint256 firstTokenAmount_,
        uint256 secondTokenAmount_
    ) public view returns (bytes memory encodedParams) {
        (PoolKey memory key, bool token0IsFirst) = createPoolKey(firstToken_, secondToken_, poolFee_, hook);

        // Specify actions to be executed, prepare params for them
        bytes memory actions = abi.encodePacked(uint8(Actions.MINT_POSITION), uint8(Actions.SETTLE_PAIR));
        bytes[] memory params = new bytes[](2);

        (uint160 currentPriceQX96, , , ) = poolManager.getSlot0(key.toId());
        (int24 tickLower, int24 tickUpper) = FullRange.getFullRangeTicks(key.tickSpacing);
        (uint160 lowerPriceQX96, uint160 upperPriceQX96) = FullRange.getFullRangePrices(tickLower, tickUpper);

        (uint256 token0Amount, uint256 token1Amount) = token0IsFirst ? (firstTokenAmount_, secondTokenAmount_) : (secondTokenAmount_, firstTokenAmount_);
        uint128 liquidity = LiquidityAmounts.getLiquidityForAmounts(currentPriceQX96, lowerPriceQX96, upperPriceQX96, token0Amount, token1Amount);

        // Parameters for MINT_POSITION - PoolKey, tickLower, tickUpper, liquidity, amount0Max, amount1Max, owner, hookData
        params[0] = abi.encode(key, tickLower, tickUpper, liquidity, token0Amount, token1Amount, address(this), "");

        // Parameters for SETTLE_PAIR - currency0, currency1
        params[1] = abi.encode(key.currency0, key.currency1);

        encodedParams = abi.encode(actions, params);
    }

    /// @notice Swaps an exact amount of input tokens for an output token
    /// @param inputToken_   The input token
    /// @param outputToken_  The output token
    /// @param poolFee_      The pool fee
    /// @param amountIn_     The amount of input tokens to swap
    /// @return amountOut_   The amount of output tokens received
    function swapExactInputSingle(
        address inputToken_,
        address outputToken_,
        uint24 poolFee_,
        bool useHook_,
        uint128 amountIn_
    ) external returns (uint256 amountOut_) {
        // Verify and return the output amount
        uint256 balanceBefore = IERC20(outputToken_).balanceOf(address(this));

        UniversalRouterParams memory params = buildExactInputSingleSwap(inputToken_, outputToken_, poolFee_, useHook_, amountIn_);
        router.execute(params.commands, params.inputs, params.deadline);

        // Verify and return the output amount
        return IERC20(outputToken_).balanceOf(address(this)) - balanceBefore;
    }

    function mintPosition(
        address firstToken_,
        address secondToken_,
        uint24 poolFee_,
        uint256 firstTokenAmount_,
        uint256 secondTokenAmount_
    ) external returns (uint256 tokenId_) {
        bytes memory encodedParams = buildMintPosition(firstToken_, secondToken_, poolFee_, firstTokenAmount_, secondTokenAmount_);

        // Save the tokenId of the minted position before the execution
        tokenId_ = positionManager.nextTokenId();

        positionManager.modifyLiquidities(encodedParams, block.timestamp);
    }

    /// @notice Gets the state of the pool
    /// @param key_  The pool key
    /// @return s_   The state of the pool
    function getPoolState(PoolKey memory key_) external view
        returns (UniPool memory s_)
    {
        // Get the pool configuration
        s_.poolKey = key_;

        // Get current state of the pool – prices and ticks (current, lower, upper)
        (s_.priceCurrentQX96, s_.tickCurrent, , ) = poolManager.getSlot0(key_.toId());
        (int24 tickLower, int24 tickUpper) = FullRange.getFullRangeTicks(key_.tickSpacing);
        (uint160 priceLowerQX96, uint160 priceUpperQX96) = FullRange.getFullRangePrices(tickLower, tickUpper);

        // Get total liquidity of the pool
        s_.liquidity = StateLibrary.getLiquidity(poolManager, key_.toId());

        // Get the reserves of the pool
        (s_.reserveToken0, s_.reserveToken1) = LiquidityAmounts.getAmountsForLiquidity(
            s_.priceCurrentQX96, priceLowerQX96, priceUpperQX96, s_.liquidity
        );
    }

    // Allow ETH to be sent to the contract
    receive() external payable {}

    // ---------------------------- View functions ----------------------------

    /// @notice Constructs a Uniswap V4 pool key for a given token pair
    /// @param firstToken_   The first token
    /// @param secondToken_  The second token
    /// @param fee_          The pool fee
    /// @param hook_         The hook address
    /// @return poolKey      The pool key
    /// @return token0IsFirstToken  Whether the first token is the token0
    function createPoolKey(address firstToken_, address secondToken_, uint24 fee_, IHooks hook_) public pure
        returns (PoolKey memory poolKey, bool token0IsFirstToken)
    {
        (poolKey, token0IsFirstToken) = PoolKeyHelper.createPoolKey(firstToken_, secondToken_, fee_, address(hook_));
    }

    // ---------------------------- Pure functions ----------------------------

    /// @notice Approves the input token so it can be transferred out by the router
    /// @param tokenIn_   The input token
    function approveUniswapIntegration(address tokenIn_) external {
        _approveTokenFor(tokenIn_, type(uint256).max, address(router));
        _approveTokenFor(tokenIn_, type(uint256).max, address(positionManager));
    }

    // -------------------------- Internal functions --------------------------

    /// @notice Approves the input token on Permit2 so it can be transferred out by the spender
    /// @param tokenIn_   The input token
    /// @param amountIn_  The minimal amount of the input token to be spent by the spender
    /// @param spender_   The spender allowed to spend the token
    function _approveTokenFor(address tokenIn_, uint256 amountIn_, address spender_) internal {
        // Native token is not approved, but sent as part of the transaction
        if (tokenIn_ == address(0)) return;

        // Get the remaining allowance
        (uint160 remainingAllowance, , ) = permit2.allowance(address(this), tokenIn_, spender_);

        // Check allowance and (re-)approve if needed
        if (remainingAllowance < amountIn_) {
            // Max approval 1: on the token contract - for the permit2 contract
            IERC20(tokenIn_).forceApprove(address(permit2), type(uint256).max);
            // Max approval 2: on the permit2 contract - for the router - for the specified token
            permit2.approve(tokenIn_, spender_, type(uint160).max, type(uint48).max);
        }
    }
}
