// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";

/// @notice Library for global constants
library Const {

    // ---------------------------- Protocol constants ---------------------------

    /// @dev The denominator for percentage values in basis points (1% = 100)
    uint16 public constant BPS_DENOMINATOR = 10_000; // 100%

    /// @dev The maximum mint fee that can be set on a protocol token in basis points (1% = 100)
    uint16 public constant MAX_MINT_FEE = 500; // 5%

    /// @dev The maximum burn fee that can be set on a protocol token in basis points (1% = 100)
    uint16 public constant MAX_BURN_FEE = 2_000; // 20%

    /// @dev The maximum profit fee that can be set on a protocol token in basis points (1% = 100)
    uint16 public constant MAX_PROF_FEE = 7_000; // 70%

    /// @dev The maximum management fee that can be set on a protocol token in basis points (1% = 100)
    uint16 public constant MAX_MNGM_FEE = 2_000; // 20%

    /// @dev The maximum value of the minStakeThreshold that can be set on a protocol token in basis points (1% = 100)
    uint16 public constant MAX_MIN_STAKE_THRESHOLD = 8_000; // 80%

    /// @dev The minimum value of the lpDisbalanceLimit that can be set on a protocol token in basis points (1% = 100)
    uint16 public constant MIN_LP_DISBALANCE_LIMIT = 500; // 5%

    /// @dev The maximum value of the lpDisbalanceLimit that can be set on a protocol token in basis points (1% = 100)
    uint16 public constant MAX_LP_DISBALANCE_LIMIT = 9_500; // 95%

    /// @dev The minimum value of the maxMint/maxBurn that can be set on a protocol token in basis points (1% = 100)
    uint16 public constant MIN_MAX_MINT_BURN = 100; // 1%

    /// @dev The maximum discount that can be set on any specific fee type (for a user) in basis points (1% = 100)
    uint16 public constant MAX_USER_FEE_PRIVILEGES = 8_000; // 80%

    /// @dev The precision for calculations of token amounts
    uint256 public constant PRECISION = 10 ** 18;

    /// @dev The offset for the implementation type
    uint32 public constant IMPLEMENTATION_TYPE_OFFSET = 1024; // 2^10

    /// @dev The address of the fee treasury
    /// @dev Can recieve fees ONLY IN ProtocolToken(s)
    address public constant FEE_TREASURY = address(0xFee);

    /// @dev The maximum number of collateral pools that can be created in a protocol token
    uint16 public constant MAX_COLLATERAL_POOLS = 10;

    // ----------------------------- Uniswap constants ----------------------------

    /// @dev The maximum fee that can be set on a pool (in pips, 1000 pips = 0.1%)
    uint24 public constant MAX_FEE = 50_000; // 5%

    /// @dev Turned off slippage protection for the swaps
    uint128 public constant ZERO_SLIPPAGE = 0;

    /// @dev Liquidity fix value for liquidity, so no reverts are thrown in liquidity calculations
    uint256 public constant LIQUIDITY_VALUE_FIX = 1;

    /// @dev Liquidity fix value for token amounts, so no reverts are thrown in liquidity calculations
    /// @dev Liquidity is 128 bits => there is 64 bits precision for each token amount
    uint256 public constant TOKEN_BOUND_FIX = 64; // allows for tiny error in token amounts

    /// @dev The minimum amount of the collateral token to be ignored in the swaps
    uint256 public constant DUST_TO_IGNORE = 10_000;

    /// @dev The Q192 constant - double precision of Uniswap's Q96 (2^96 * 2^96 = 2^192)
    /// @dev It is used for multiplication before applying square root (sqrt(2^192) = 2^96)
    /// @dev Constant for handling binary fixed point numbers, see https://en.wikipedia.org/wiki/Q_(number_format)
    uint256 public constant Q192 = 0x1000000000000000000000000000000000000000000000000;
}

// ---------------------------------- Structs ---------------------------------

/// @notice Defines general fee sharing parameters
/// @param mint  Percentage of minting fees allocated to the role (in basis points)
/// @param burn  Percentage of burning fees allocated to the role (in basis points)
/// @param prof  Percentage of profit sharing allocated to the role (in basis points)
/// @param mngm  Percentage of management fees allocated to the role (in basis points)
struct Fees {
    uint16 mint;
    uint16 burn;
    uint16 prof;
    uint16 mngm;
}

/// @notice Defines general terms and it's state
/// @param feeShare      Share of individual fees the party is entitled to
/// @param accepted      Whether the terms have been accepted by the counterparty
/// @param lastModified  Timestamp of the last modification
struct Terms {
    Fees feeShare;
    bool accepted;
    uint256 lastModified;
}

/// @notice Defines subject-specific metadata
/// @param name  Name of the subject
/// @param id    ID of the subject
/// @param addr  Address of the subject
struct SubjectMetadata {
    string name;
    string id;
    string addr;
}

/// @notice Defines subject-specific metadata extended with jurisdiction
/// @param name          Name of the subject
/// @param id            ID of the subject
/// @param addr          Address of the subject
/// @param jurisdiction  Legal jurisdiction of the subject
struct SubjectMetadataJur {
    string name;
    string id;
    string addr;
    string jurisdiction;
}

/// @notice Defines issuer-specific terms
/// @param metadata  Metadata of the issuer
/// @param licensor  Address of the licensor who granted created the issuer
/// @param active    Whether the issuer is currently active
struct IssuerPact {
    SubjectMetadata metadata;
    address licensor;
    bool active;
}

/// @notice Defines licensor-specific terms
/// @param metadata  Metadata of the licensor
/// @param active    Whether the licensor is currently active
struct LicensorPact {
    SubjectMetadata metadata;
}

/// @notice Defines partner-specific proposal
/// @dev does not have accepted field, because the proposal is cleared after acceptance
/// @param fees          Fees for the partner
/// @param lastModified  Timestamp of the last modification
/// @param owner         Address of the owner
/// @param licensor      Address of the licensor
/// @param metadata      Metadata of the partner
struct PartnerProposal {
    Fees fees;
    uint256 lastModified;
    address owner;
    address licensor;
    SubjectMetadataJur metadata;
}

/// @notice Defines partner-specific terms
/// @param terms       General terms for the partner
/// @param active      Whether the partner is currently active (can be used to block the partner)
/// @param fixedTerms  Whether the terms can be modified (if true, terms cannot be modified)
/// @param licensor    Address of the licensor
/// @param owner       Address of the owner
/// @param metadata    Metadata of the partner
struct PartnerPact {
    Terms terms;
    bool active;
    bool fixedTerms;
    address licensor;
    address owner;
    SubjectMetadataJur metadata;
}

/// @notice Defines agent-specific terms
/// @param terms       General terms for the agent
/// @param active      Whether the agent is currently active
/// @param fixedTerms  Whether the terms can be modified (if true, terms cannot be modified)
/// @param metadata    Metadata of the agent
struct AgentPact {
    Terms terms;
    bool active;
    bool fixedTerms;
    SubjectMetadata metadata;
}

/// @notice Defines the types of addresses for dynamic slot & implementation types
enum AddressOf {
    Self,

    IPoolManager,
    IPositionManager,
    IUniversalRouter,
    IPermit2,

    ProtocolToken,
    PartnerCompliant,
    PartnerNonCompliant,
    Staking,

    ProtocolTokenConfig,
    ICreatePoolStrategy,
    IIncreaseLiquidityStrategy,
    IDecreaseLiquidityStrategy,
    IUtilityStrategy,

    IProtocolHook
}

/// @notice Defines addresses of the integration contracts
/// @param poolMan  The address of the Uniswap V4 Pool Manager
/// @param posMan   The address of the Uniswap V4 Position Manager
/// @param router   The address of the Uniswap Universal Router
/// @param permit2  The address of the Permit2
struct IntegrationAddresses {
    address poolMan;
    address posMan;
    address router;
    address permit2;
}

/// @notice Defines parameters for initializing a protocol token (the default implementation)
/// @param name                       The name of the protocol token
/// @param symbol                     The symbol of the protocol token
/// @param issuer                     The address of the issuer
/// @param integrationAddresses       The addresses of the integration contracts
/// @param protocolTokenConfig         The address of the protocol token config
/// @param createPoolStrategy         The address of the create pool strategy
/// @param decreaseLiquidityStrategy  The address of the decrease liquidity strategy
/// @param increaseLiquidityStrategy  The address of the increase liquidity strategy
/// @param utilityStrategy            The address of the utility strategy
/// @param protocolHook               The address of the protocol hook
struct ProtocolInitParams {
    string name;
    string symbol;
    address issuer;

    IntegrationAddresses integrationAddresses;

    address protocolTokenConfig;
    address createPoolStrategy;
    address decreaseLiquidityStrategy;
    address increaseLiquidityStrategy;
    address utilityStrategy;
    address protocolHook;
}

/// @notice Defines parameters for initializing an protocol token (v1)
/// @param fees               The fees of the protocol token
/// @param minStakeThreshold  The minimum stake threshold (in basis points)
/// @param lpDisbalanceLimit  The LP disbalance limit (in basis points)
/// @param nativeToken        The native token
/// @param maxMint            The maximum mint amount (in basis points)
/// @param maxBurn            The maximum burn amount (in basis points)
/// @param frozenAccounts     The addresses of the frozen accounts (can be empty)
/// @param limitedAccounts    The addresses of the limited accounts (can be empty)
struct ProtocolTokenConfigParams {
    Fees fees;
    uint16 minStakeThreshold;
    uint16 lpDisbalanceLimit;
    address nativeToken;
    uint16 maxMint;
    uint16 maxBurn;
    address[] frozenAccounts;
    address[] limitedAccounts;
}

struct OperationParams {
    address stakingContract;
    uint16 userOpDiscount;
    uint16 feeOp;
    uint16 lpDisbalanceLimit;
    uint16 maxOp;
}

/// @notice Data passed from partner contract to protocol/staking
/// @param user        Address of the user that initiated the call
/// @param agent       Address of the agent eligible for the fee
/// @param agentShare  Share of the fees allocated to the agent
struct CallContext {
    address user;
    address agent;
    Fees agentShare;
}

/// @notice Data passed to the router for a swap
/// @param commands  The commands to execute (each command is 1 byte)
/// @param inputs    The inputs to the commands
/// @param deadline  The deadline for the execution (type(uint256).max = for max deadline)
/// @dev Parameters passed to the Universal Router, see https://docs.uniswap.org/contracts/universal-router/technical-reference
/// @dev Valid commands combinations are:
/// - Commands.V4_SWAP - without custom recipient actions (Actions.TAKE and Actions.TAKE_PORTION)
/// - Commands.V3_SWAP_EXACT_IN  - with only ActionConstants.MSG_SENDER as recipient
/// - Commands.V3_SWAP_EXACT_OUT - with only ActionConstants.MSG_SENDER as recipient
/// - Commands.V2_SWAP_EXACT_IN  - with only ActionConstants.MSG_SENDER as recipient
/// - Commands.V2_SWAP_EXACT_OUT - with only ActionConstants.MSG_SENDER as recipient
struct UniversalRouterParams {
    bytes commands;
    bytes[] inputs;
    uint256 deadline;
}

/// @notice Holds accumulated values of minting and burning in the current block
/// @param blockNumber     The block number of the current block
/// @param startingSupply  The starting supply of the protocol token (at the beginning of the block)
/// @param minted          The amount of tokens that were minted in the current block
/// @param burned          The amount of tokens that were burned in the current block
struct BlockLimits {
    uint256 blockNumber;
    uint256 startingSupply;
    uint256 minted;
    uint256 burned;
}

/// @notice Represents a collateral pool and the LP position
/// @param poolKey        Key for the pool
/// @param token0IsProtocolToken  Whether the token0 is the protocol token
/// @param weightBps      Weight of the collateral token in the protocol token (in basis points)
/// @param tokenId        Token ID of the LP NFT position token
struct CollateralPool {
    PoolKey poolKey;
    bool token0IsProtocolToken;
    uint16  weightBps;
    uint256 tokenId;
}

/// @notice Represents single collateral token in the protocol
/// @param token      Address of the token
/// @param uniLpFee   Uniswap LP fee of the corresponding pool (in pips, 1000 pips = 0.1%)
/// @param weightBps  Weight of the token in the protocol (in basis points)
struct CollateralInfo {
    address token;
    uint24  uniLpFee;
    uint16  weightBps;
}

/// @notice Represents the state of a liquidity pool and it's minted LP (liquidity position)
/// @param weightBps          Weight of the token in the protocol token (in basis points)
/// @param collateral         Address of the collateral token
/// @param uniLpFee           Uniswap LP fee of the corresponding pool (in pips, 1000 pips = 0.1%)
/// @param tickSpacing        Tick spacing of the pool
/// @param tickCurrent        Current tick of the pool
/// @param tickLower          Lower (minimum) tick of the minted LP
/// @param tickUpper          Upper (maximum) tick of the minted LP
/// @param priceCurrentQX96   Current price of the pool (in sqrt X96 format)
/// @param priceLowerQX96     Price at the lower bound of the minted LP (in sqrt X96 format)
/// @param priceUpperQX96     Price at the upper bound of the minted LP (in sqrt X96 format)
/// @param liquidity          Liquidity of the minted LP
/// @param reserveProtocolToken         Reserve of the protocol token in the minted LP
/// @param reserveCollateral  Reserve of the collateral token in the minted LP
struct PoolState {
    uint16 weightBps;
    address collateral;
    uint24 uniLpFee;
    int24 tickSpacing;
    int24 tickCurrent;
    int24 tickLower;
    int24 tickUpper;
    uint160 priceCurrentQX96;
    uint160 priceLowerQX96;
    uint160 priceUpperQX96;
    uint128 liquidity;
    uint256 reserveProtocolToken;
    uint256 reserveCollateral;
}

/// @notice Represents staking information
/// @param staked        Amount of tokens currently staked
/// @param shares        Number of shares representing ownership in the staking pool
/// @param partner       Address of the partner associated with this stake
/// @param agent         Address of the agent associated with this stake
/// @param lastAction    Timestamp of the last action (stake, or unstake)
/// @param mngmFeeBase   Base of the management fee
struct Stake {
    uint256 staked;
    uint256 shares;
    address partner;
    address agent;
    uint256 lastAction;
    uint256 mngmFeeBase;
}
