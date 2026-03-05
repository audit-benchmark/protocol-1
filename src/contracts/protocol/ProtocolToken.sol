// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20}    from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import {AddressSetter}              from "./strategy/common/AddressSetter.sol";
import {LiquidityCalculator}        from "./strategy/libraries/LiquidityCalculator.sol";
import {FactoryChild}               from "../common/FactoryChild.sol";
import {DynamicSlot}                from "../common/DynamicSlot.sol";
import {SafeDelegatecall}           from "../common/SafeDelegatecall.sol";
import {ICreatePoolStrategy}        from "../../interfaces/protocol/strategy/ICreatePoolStrategy.sol";
import {IIncreaseLiquidityStrategy} from "../../interfaces/protocol/strategy/IIncreaseLiquidityStrategy.sol";
import {IDecreaseLiquidityStrategy} from "../../interfaces/protocol/strategy/IDecreaseLiquidityStrategy.sol";
import {IUtilityStrategy}           from "../../interfaces/protocol/strategy/IUtilityStrategy.sol";
import {ILiquidityStrategy}         from "../../interfaces/protocol/strategy/common/ILiquidityStrategy.sol";
import {ERC20}                      from "../../libraries/ERC20Initializable.sol";
import {IProtocolToken}                from "../../interfaces/protocol/IProtocolToken.sol";
import {IProtocolConfig}               from "../../interfaces/protocol/IProtocolConfig.sol";
import "../../interfaces/common/structs.sol";

/// @notice Token representing a basket of collateral tokens in a fixed defined ratio
/// @dev Holds the underlying collateral tokens in Uniswap V4 pools against the token itself
/// @dev All generated fees are swapped into the ProtocolToken and held at address(feeTreasury)
contract ProtocolToken is ERC20, IProtocolToken, FactoryChild, AddressSetter {

    using SafeERC20 for IERC20;
    using DynamicSlot for AddressOf;
    using SafeDelegatecall for address;

    // --------------------------------- State --------------------------------

    /// @inheritdoc IProtocolToken
    IProtocolConfig public protocolConfig;

    /// @notice Accumulated values of minting and burning in the current block
    BlockLimits internal blockLimits;

    /// @notice Information about collateral tokens and their pools used in this protocol token
    CollateralPool[] internal collateralPools;

    // ------------------------------ Initializer -----------------------------

    /// @inheritdoc IProtocolToken
    function initialize(ProtocolInitParams memory params_)
        external
        proxyInitializer
    {
        _initERC20(params_.name, params_.symbol);
        _initFactoryChild(params_.issuer);
        _initAddressSetter(params_.integrationAddresses);

        require(
            address(0) != params_.protocolTokenConfig &&
            address(0) != params_.createPoolStrategy &&
            address(0) != params_.decreaseLiquidityStrategy &&
            address(0) != params_.increaseLiquidityStrategy &&
            address(0) != params_.utilityStrategy,
            InitializeZeroAddress()
        );

        // Set the protocol config
        protocolConfig = IProtocolConfig(params_.protocolTokenConfig);
        // Set the dynamic addresses for the strategies
        AddressOf.ICreatePoolStrategy.setDynamic(params_.createPoolStrategy);
        AddressOf.IDecreaseLiquidityStrategy.setDynamic(params_.decreaseLiquidityStrategy);
        AddressOf.IIncreaseLiquidityStrategy.setDynamic(params_.increaseLiquidityStrategy);
        AddressOf.IUtilityStrategy.setDynamic(params_.utilityStrategy);
        AddressOf.IProtocolHook.setDynamic(params_.protocolHook);
    }

    // -------------------------- Modifiers & Checks --------------------------

    /// @notice Modifier to check if the initial mint was not executed yet
    modifier onlyNotYetMinted() {
        require(totalSupply() == 0, InitialMintAlreadyExecuted());
        _;
    }

    /// @notice Modifier to check if the initial mint was executed
    modifier onlyAlreadyMinted() {
        require(totalSupply() > 0, InitialMintNotYetExecuted());
        _;
    }

    // ---------------------- Public & external functions ---------------------

    /// @inheritdoc IProtocolToken
    function initialMint(uint256 amountMint_, CollateralInfo[] calldata infos_, uint256[] calldata transfers_) external {
        _initialMint(amountMint_, infos_, transfers_, new UniversalRouterParams[](0), address(0), 0);
    }

    /// @inheritdoc IProtocolToken
    function initialMint(uint256 amountMint_, CollateralInfo[] calldata infos_, UniversalRouterParams[] memory swaps_, address tokenIn_, uint256 amountIn_) external {
        _initialMint(amountMint_, infos_, new uint256[](0), swaps_, tokenIn_, amountIn_);
    }

    /// @inheritdoc IProtocolToken
    /// @dev Can be used, if some token run out of approval (for ex.: because it does not support unlimited approvals)
    function refreshUniswapApprovals() external
        onlyAlreadyMinted
    {
        CollateralPool[] memory pools = collateralPools;
        address utilityStrategy = AddressOf.IUtilityStrategy.getDynamic();

        utilityStrategy.safeDelegatecallEmpty(
            abi.encodeWithSelector(IUtilityStrategy.refreshUniswapApprovals.selector, pools)
        );
    }

    /// @inheritdoc IProtocolToken
    function mint(address receiver_, CallContext memory context_, uint256[] calldata transfers_) external
        returns (uint256 userReceived_, uint256 lpsMinted_, uint256 totalFee_)
    {
        return _mint(receiver_, context_, transfers_, new UniversalRouterParams[](0), address(0), 0);
    }

    /// @inheritdoc IProtocolToken
    function mint(address receiver_, CallContext memory context_, UniversalRouterParams[] calldata swaps_, address tokenIn_, uint256 amountIn_) external
        returns (uint256 userReceived_, uint256 lpsMinted_, uint256 totalFee_)
    {
        return _mint(receiver_, context_, new uint256[](0), swaps_, tokenIn_, amountIn_);
    }

    /// @inheritdoc IProtocolToken
    function burn(uint256 amountIn_, address receiver_, CallContext memory context_) external
        returns (uint256 userLost_, uint256 lpsBurned_, uint256 totalFee_)
    {
        return _burn(amountIn_, receiver_, context_);
    }

    /// @inheritdoc IProtocolToken
    function claimFees(address recipient_, uint256 amount_, UniversalRouterParams memory swap_) external
        onlyProxy
        onlyFeeRouter
        // Reentrant <- we want to be able to claim for multiple recipients in the same transaction
        returns (address token, uint256 amountClaimed)
    {
        address nativeToken_ = protocolConfig.validateClaimFees();

        // Save the balance of the protocol token before the fees are transferred
        uint256 balanceBefore = balanceOf(address(this));

        // Get the fees from the treasury
        _transfer(Const.FEE_TREASURY, address(this), amount_);

        // Swap the fees into the native token
        bytes memory data = AddressOf.IUtilityStrategy.getDynamic().safeDelegatecall(
            abi.encodeWithSelector(IUtilityStrategy.swapIntoNativeToken.selector,
            nativeToken_, amount_, balanceBefore, swap_)
        );
        uint256 feesSent_ = abi.decode(data, (uint256));

        // Transfer the native tokens to the recipient
        IERC20(nativeToken_).safeTransfer(recipient_, feesSent_);

        return (nativeToken_, feesSent_);
    }

    // ------------------------- View & pure functions ------------------------

    /// @inheritdoc IProtocolToken
    function getBlockLimits() external view returns (BlockLimits memory) {
        return blockLimits;
    }

    /// @inheritdoc IProtocolToken
    function getPoolState() external view
        returns (PoolState[] memory state)
    {
        // Cache variables
        CollateralPool[] memory pools = collateralPools;
        IUtilityStrategy utilityStrategy = IUtilityStrategy(AddressOf.IUtilityStrategy.getDynamic());

        state = new PoolState[](pools.length);

        for (uint256 i = 0; i < pools.length; i++) {
            state[i] = utilityStrategy.getPoolState(pools[i]);
        }
    }

    // --------------------- Private & internal functions ---------------------

    /// @inheritdoc ERC20
    function _update(address from_, address to_, uint256 amount_) internal override(ERC20) {
        // @note OK: ProtocolConfig is deployed and set by the factory
        // wake-disable-next-line reentrancy
        protocolConfig.validateTransfer(from_, to_, amount_);
        super._update(from_, to_, amount_);
    }

    /// @notice Creates the liquidity for the protocol token either by swapping (input token to collaterals) or by directly transferring the collaterals
    /// @param amountMint_  The amount of protocol tokens to be minted
    /// @param infos_       The information about the collateral pools
    /// @param transfers_   The amounts of collaterals (in the same order as the collateral pools) (for transferring)
    /// @param swaps_       The swap executions passed to uniswap router (for swapping)
    /// @param tokenIn_     The address of the input token (for swapping)
    /// @param amountIn_    The amount of the input token (for swapping)
    function _initialMint(
        uint256 amountMint_,
        CollateralInfo[] calldata infos_,
        uint256[] memory transfers_,
        UniversalRouterParams[] memory swaps_,
        address tokenIn_,
        uint256 amountIn_
    )
        internal
        onlyProxy
        onlyOwner
        onlyNotYetMinted
    {
        // @note OK: ProtocolConfig is deployed and set by the factory
        // wake-disable-next-line reentrancy
        protocolConfig.validateNotPausedNotReentrant();
        address createPoolStrategy = AddressOf.ICreatePoolStrategy.getDynamic();

        // Approve Uniswap's contracts to take the protocol token and the collateral tokens
        createPoolStrategy.safeDelegatecallEmpty(
            abi.encodeWithSelector(ICreatePoolStrategy.approveUniswapIntegration.selector, infos_)
        );

        // 100% legitimate mint of 2x the input amount - once for the owner, once into LPs
        // This can't be spent in execution, because all of it is transferred out (to LPs / owner)
        _mint(address(this), 2 * amountMint_);

        // Initialize the protocol token with initial liquidity using strategy - spent 1x of amountMint_
        // @note OK: CreatePoolStrategy is deployed by the factory
        // wake-disable-next-line unsafe-delegatecall
        bytes memory data = createPoolStrategy.safeDelegatecall(
            abi.encodeWithSelector(ICreatePoolStrategy.initPoolsAndLiquidities.selector, amountMint_, infos_, transfers_, swaps_, tokenIn_, amountIn_)
        );

        CollateralPool[] memory pools = abi.decode(data, (CollateralPool[]));
        collateralPools = pools;

        // Transfer all the protocol tokens to the owner = no fees are charged for the initial mint
        // Spent the rest - 1x of amountMint_
        _transfer(address(this), owner, amountMint_);

        emit ProtocolTokenInitialized(address(this), amountMint_, pools, tokenIn_, amountIn_);
    }

    /// @notice Mints protocol tokens either by swapping (input token to collaterals) or by directly transferring the collaterals
    /// --- IN
    /// @param receiver_       The address receiving the minted protocol tokens
    /// @param context_        The data about the call context passed from partner contract
    /// @param transfers_      The amounts of collaterals (in the same order as the collateral pools) (for transferring)
    /// @param swaps_          The swap executions passed to uniswap router (for swapping)
    /// @param tokenIn_        The address of the input token (for swapping)
    /// @param amountIn_       The amount of the input token (for swapping)
    /// --- OUT
    /// @return userReceived_  The amount of protocol tokens received by user
    /// @return lpsMinted_     The total amount of protocol tokens minted into liquidity positions (LPs)
    /// @return totalFee_      The total amount of protocol tokens paid as fees to the protocol
    function _mint(
        address receiver_,
        CallContext memory context_,
        uint256[] memory transfers_,
        UniversalRouterParams[] memory swaps_,
        address tokenIn_,
        uint256 amountIn_
    )
        internal
        onlyAlreadyMinted
        returns (uint256 userReceived_, uint256 lpsMinted_, uint256 totalFee_)
    {
        (Fees memory partnerShare, address partnerOwner) = factory.validatePartner(msg.sender);
        // @note OK: ProtocolConfig is deployed and set by the factory
        // wake-disable-next-line reentrancy
        OperationParams memory opParams = protocolConfig.validateMintBurn(true, context_.user);

        // Cache variables
        CollateralPool[] memory pools = collateralPools; // cache
        address increaseLiquidityStrategy = AddressOf.IIncreaseLiquidityStrategy.getDynamic();

        _collectAndDistributeLiquidityFees(increaseLiquidityStrategy, pools, opParams.stakingContract);

        // Calculate the parameters for the liquidity increase, verify they are within the limits
        LiquidityCalculator.Params[] memory params;
        {
            bytes memory data = increaseLiquidityStrategy.safeDelegatecall(
                abi.encodeWithSelector(IIncreaseLiquidityStrategy.calculateLiquiditiesIncrease.selector,
                pools, context_.user, opParams.lpDisbalanceLimit, transfers_, swaps_, tokenIn_, amountIn_)
            );
            (lpsMinted_, userReceived_, params) = abi.decode(data, (uint256, uint256, LiquidityCalculator.Params[]));
            _checkAndUpdateBlockLimits(true, (lpsMinted_ + userReceived_), opParams.maxOp);
        }

        // Mint the required amounts and execute the liquidity increase on the pools
        _mint(address(this), lpsMinted_ + userReceived_);
        increaseLiquidityStrategy.safeDelegatecallEmpty(
            abi.encodeWithSelector(IIncreaseLiquidityStrategy.executeLiquiditiesIncrease.selector,
            pools, params)
        );

        // Calculate the fees and save the accounting
        // @note OK: fee router is deployed and approved by the factory
        // wake-disable-next-line reentrancy
        totalFee_ = feeRouter.distributeFees(
            address(this), userReceived_, opParams.userOpDiscount, opParams.feeOp,
            partnerShare.mint, context_.agentShare.mint, partnerOwner, context_.agent
        );
        userReceived_ -= totalFee_;

        // Transfer to the user amount decreased by the fees, then transfer the fees to the fee treasury
        _transfer(address(this), receiver_, userReceived_);
        _transfer(address(this), Const.FEE_TREASURY, totalFee_);

        return (userReceived_, lpsMinted_, totalFee_);
    }

    /// @notice Burns protocol tokens in exchange for multiple output tokens
    /// --- IN
    /// @param amountIn_    The amount of the protocol token to be burned from the sender
    /// @param receiver_    The address receiving the output collaterals
    /// @param context_     The data about the call context passed from partner contract
    /// --- OUT
    /// @return userLost_   The amount of protocol tokens taken from user (including fees)
    /// @return lpsBurned_  The amount of protocol tokens burned from liquidity positions (LPs)
    /// @return totalFee_   The total amount of protocol tokens paid as fees to the protocol
    function _burn(
        uint256 amountIn_,
        address receiver_,
        CallContext memory context_
    )
        internal
        onlyAlreadyMinted
        returns (uint256 userLost_, uint256 lpsBurned_, uint256 totalFee_)
    {
        (Fees memory partnerShare, address partnerOwner) = factory.validatePartner(msg.sender);
        // @note OK: ProtocolConfig is deployed and set by the factory
        // wake-disable-next-line reentrancy
        OperationParams memory opParams = protocolConfig.validateMintBurn(false, context_.user);

        // Cache variables
        CollateralPool[] memory pools = collateralPools;
        address decreaseLiquidityStrategy = AddressOf.IDecreaseLiquidityStrategy.getDynamic();

        _collectAndDistributeLiquidityFees(decreaseLiquidityStrategy, pools, opParams.stakingContract);

        // Calculate the fees and save the accounting to obtain the amount of fees to be paid
        // @note OK: fee router is deployed and approved by the factory
        // wake-disable-next-line reentrancy
        totalFee_ = feeRouter.distributeFees(
            address(this), amountIn_, opParams.userOpDiscount, opParams.feeOp,
            partnerShare.burn, context_.agentShare.burn, partnerOwner, context_.agent
        );

        // Transfer full amountIn_ from user, then transfer the fees to the fee treasury
        _transfer(context_.user, address(this), amountIn_);
        _transfer(address(this), Const.FEE_TREASURY, totalFee_);

        // Calculate the parameters for the liquidity decrease, verify they are within the limits
        LiquidityCalculator.Params[] memory params;
        {
            bytes memory data = decreaseLiquidityStrategy.safeDelegatecall(
                abi.encodeWithSelector(IDecreaseLiquidityStrategy.calculateLiquiditiesDecrease.selector,
                pools, totalSupply(), (amountIn_ - totalFee_), opParams.lpDisbalanceLimit)
            );
            (lpsBurned_, params) = abi.decode(data, (uint256, LiquidityCalculator.Params[]));
            _checkAndUpdateBlockLimits(false, (lpsBurned_ + amountIn_), opParams.maxOp);
        }

        // Execute the liquidity decrease on the pools and burn the released amount
        decreaseLiquidityStrategy.safeDelegatecallEmpty(
            abi.encodeWithSelector(IDecreaseLiquidityStrategy.executeLiquiditiesDecrease.selector,
            pools, params, receiver_)
        );
        _burn(address(this), (amountIn_ - totalFee_) + lpsBurned_);

        return (amountIn_, lpsBurned_, totalFee_);
    }

    /// @notice Collects fees from LPs into this contract and distributes them to the owner or the staking contract
    /// @dev MUST BE CALLED BEFORE MODIFYING LIQUIDITIES - LIQUIDITY MODIFICATION CLEARS ALL FEES
    /// @dev SENDS ALL PROTOCOL TOKENS in this contract to either the fee treasury or the staking contract
    function _collectAndDistributeLiquidityFees(address liquidityStrategy_, CollateralPool[] memory pools, address stakingContract_) internal {

        // Claim liquidity fees from LPs into this contract
        liquidityStrategy_.safeDelegatecallEmpty(
            abi.encodeWithSelector(ILiquidityStrategy.collectFees.selector, pools)
        );

        // Check fees received
        uint256 feesRecieved_ = balanceOf(address(this));
        if (feesRecieved_ == 0) {
            return; // skip zero transfers
        }
        address receiver_;

        if (stakingContract_ == address(0)) { // if staking contract is not deployed (yet)
            // Claim fees from LPs into the fee treasury
            receiver_ = Const.FEE_TREASURY;
            // Distribute all the fees to the factory (owner / shareholders)
            // @note OK: fee router is deployed and approved by the factory
            // wake-disable-next-line reentrancy
            feeRouter.distributeFeesToFactory(feesRecieved_);
        } else {
            // Claim fees from LPs into the staking contract - no extra accounting is needed
            receiver_ = stakingContract_;
        }

        _transfer(address(this), receiver_, feesRecieved_);
    }

    /// @notice Checks if the operation is within the limit (reverts otherwise) and updates the block limits
    /// @dev MUST BE CALLED BEFORE the operation changing the total supply is executed
    /// @param isMint_    True if the operation is a mint, false if it is a burn
    /// @param amount_    The amount of the tokens being minted (or burned) in the current operation
    /// @param opMaxBps_  The maximum total supply change in single block (in basis points)
    function _checkAndUpdateBlockLimits(bool isMint_, uint256 amount_, uint16 opMaxBps_) internal {

        // if we are in a new block, reset the limits and save the starting supply
        BlockLimits memory limits = blockLimits; // cache block limits
        if (limits.blockNumber != block.number) {
            limits.blockNumber = block.number;
            limits.startingSupply = totalSupply();
            limits.minted = 0;
            limits.burned = 0;
        }

        // load current amount for the operation
        if (isMint_) {
            limits.minted += amount_; // add the amount of tokens minted in this transaction
            amount_ = limits.minted; // update the amount
        } else {
            limits.burned += amount_; // add the amount of tokens burned in this transaction
            amount_ = limits.burned; // update the amount
        }

        // check if the operation is within the limits
        uint256 opMaxAmount = (opMaxBps_ * limits.startingSupply) / Const.BPS_DENOMINATOR;
        require(amount_ <= opMaxAmount, BlockLimitExceeded());

        // update the block limits
        blockLimits = limits;
    }
}
