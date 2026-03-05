from wake.testing import *
from tests.config import *
from tests.hook_salt_finder import get_hook_salt
from wake.development.call_trace import CallTrace
from wake.development.transactions import ExceptionWrapper

from pytypes.src.contracts.factory.Factory import Factory
from pytypes.src.contracts.feerouter.FeeRouter import FeeRouter
from pytypes.src.interfaces.common.structs import *
from pytypes.src.contracts.protocol.ProtocolToken import ProtocolToken
from pytypes.src.contracts.protocol.ProtocolConfig import ProtocolConfig
from pytypes.src.contracts.protocol.ProtocolHook import ProtocolHook
from pytypes.src.contracts.protocol.strategy.CreatePoolStrategy import CreatePoolStrategy
from pytypes.src.contracts.protocol.strategy.DecreaseLiquidityStrategy import DecreaseLiquidityStrategy
from pytypes.src.contracts.protocol.strategy.IncreaseLiquidityStrategy import IncreaseLiquidityStrategy
from pytypes.src.contracts.protocol.strategy.UtilityStrategy import UtilityStrategy
from pytypes.src.contracts.partner.PartnerCompliant import PartnerCompliant
from pytypes.src.contracts.partner.PartnerNonCompliant import PartnerNonCompliant
from pytypes.src.contracts.partner.BasePartner import BasePartner
from pytypes.src.interfaces.factory.IFactory import IFactory
from pytypes.src.contracts.protocol.Staking import Staking

from pytypes.tests.mock.UniswapV4Helper import UniswapV4Helper
from pytypes.tests.mock.HookMinterContract import HookMinterContract

from pytypes.node_modules.openzeppelin.contracts.token.ERC20.IERC20 import IERC20
from pytypes.node_modules.openzeppelin.contracts.token.ERC20.extensions.IERC20Metadata import IERC20Metadata
from pytypes.node_modules.uniswap.universalrouter.contracts.interfaces.IUniversalRouter import IUniversalRouter
from pytypes.node_modules.uniswap.permit2.src.interfaces.IPermit2 import IPermit2

#Print failing tx call trace
def revert_handler(e: TransactionRevertedError):
    if e.tx is not None:
        print(e.tx.call_trace)

def deploy_fee_router(owner : Address) -> FeeRouter:
    return FeeRouter.deploy(owner, from_=owner)

def deploy_factory(owner : Address) -> Factory:
    # Set integration addresses
    integration_addresses = get_integration_addresses()

    # Deploy FeeRouter and Factory and connect them together
    fee_router = deploy_fee_router(owner)
    factory = Factory.deploy(owner, fee_router.address, integration_addresses, from_=owner)
    fee_router.setFactory(factory.address, from_=owner)

    # ProtocolToken
    protocol_token =  ProtocolToken.deploy(from_=owner)
    protocol_config = ProtocolConfig.deploy(from_=owner)

    factory.setImplementation(type_=AddressOf.ProtocolToken, version_=1, impl_=protocol_token.address, from_=owner)
    factory.setImplementation(type_=AddressOf.ProtocolConfig, version_=1, impl_=protocol_config.address, from_=owner)
    # Strategies
    create_pool_strategy = CreatePoolStrategy.deploy(integration_addresses, from_=owner)
    decrease_liquidity_strategy = DecreaseLiquidityStrategy.deploy(integration_addresses, from_=owner)
    increase_liquidity_strategy = IncreaseLiquidityStrategy.deploy(integration_addresses, from_=owner)
    utility_strategy = UtilityStrategy.deploy(integration_addresses, from_=owner)

    factory.setImplementation(type_=AddressOf.ICreatePoolStrategy, version_=1, impl_=create_pool_strategy.address, from_=owner)
    factory.setImplementation(type_=AddressOf.IDecreaseLiquidityStrategy, version_=1, impl_=decrease_liquidity_strategy.address, from_=owner)
    factory.setImplementation(type_=AddressOf.IIncreaseLiquidityStrategy, version_=1, impl_=increase_liquidity_strategy.address, from_=owner)
    factory.setImplementation(type_=AddressOf.IUtilityStrategy, version_=1, impl_=utility_strategy.address, from_=owner)

    # ProtocolHook
    protocol_hook = deploy_protocol_hook(factory, owner)
    factory.setImplementation(type_=AddressOf.IProtocolHook, version_=1, impl_=protocol_hook, from_=owner)

    # Staking
    staking = Staking.deploy(from_=owner)
    factory.setImplementation(type_=AddressOf.Staking, version_=1, impl_=staking.address, from_=owner)

    # Partners
    partner_compliant_impl = PartnerCompliant.deploy(from_=owner)
    partner_non_compliant_impl = PartnerNonCompliant.deploy(from_=owner)

    factory.setImplementation(type_=AddressOf.PartnerCompliant, version_=1, impl_=partner_compliant_impl.address, from_=owner)
    factory.setImplementation(type_=AddressOf.PartnerNonCompliant, version_=1, impl_=partner_non_compliant_impl.address, from_=owner)

    return factory

def deploy_partner(factory : Factory, factory_owner : Address, partner_owner : Address, compliant : bool) -> BasePartner:
    factory.proposePartner(partnerOwner_=partner_owner, metadata_=get_valid_subject_metadata_jur(), feeShare_=get_valid_fees(), from_=factory_owner)
    partner = BasePartner(factory.acceptPartnership(compliant, factory.getPartnerProposal(partner_owner).lastModified, 1, from_=partner_owner).return_value)
    return partner

def deploy_protocol_token(factory: Factory, owner: Address, name: str, symbol: str) -> tuple[ProtocolToken, ProtocolConfig]:
    protocol_token, protocol_config = factory.createProtocolToken(name_=name, symbol_=symbol, version_=1, from_=owner).return_value
    protocol_token = ProtocolToken(protocol_token, chain=factory.chain)
    protocol_config = ProtocolConfig(protocol_config, chain=factory.chain)
    return protocol_token, protocol_config
def deploy_protocol_hook(factory: Factory, factory_owner: Address) -> ProtocolHook:
    # Get hook details
    creation_code = bytes.fromhex(ProtocolHook._creation_code)
    deployment_args = abi.encode(get_integration_addresses())

    def protocol_hook_flags(hook_miner: HookMinterContract) -> uint160:
        return uint160(
            hook_miner.BEFORE_INITIALIZE_FLAG() |
            hook_miner.AFTER_ADD_LIQUIDITY_FLAG() |
            hook_miner.AFTER_SWAP_FLAG()
        )

    _, salt = get_hook_salt(factory.address, ProtocolHook, protocol_hook_flags, deployment_args)

    protocol_hook = factory.deployWithCreate2(creation_code, deployment_args, salt, from_=factory_owner).return_value

    return protocol_hook

def add_licensor(factory : Factory, licensor : Account | Address, from_ : Address) -> Address:
    factory.addLicensor(account_ = licensor,
                        metadata_ = get_valid_subject_metadata(),
                        from_ = from_)
    return licensor.address if isinstance(licensor, Account) else licensor

def add_issuer(factory : Factory, issuer : Account | Address, from_ : Address) -> Address:
    factory.addProtocolIssuer(account_ = issuer,
                           metadata_ = get_valid_subject_metadata(),
                           from_ = from_)

    return issuer.address if isinstance(issuer, Account) else issuer

def add_agent(partner_contract : BasePartner, partner_owner : Address, agent : Account, fees : Fees) -> Address:
    partner_contract.proposeAgent(agent, get_valid_subject_metadata(), fees, from_=partner_owner)
    partner_contract.acceptAgent(from_=agent)

def add_agent_default(partner_contract : BasePartner, partner_owner : Address, agent : Account) -> Address:
    return add_agent(partner_contract, partner_owner, agent, get_valid_fees())

def get_integration_addresses() -> IntegrationAddresses:
    return IntegrationAddresses(
        poolMan=UNI_V4_POOL_MANAGER,
        posMan=UNI_V4_POSITION_MANAGER,
        router=UNI_V4_UNIVERSAL_ROUTER,
        permit2=UNI_PERMIT_2
    )

def get_valid_subject_metadata() -> SubjectMetadata:
    return SubjectMetadata(name = "Test Subject",
                           id = "TS",
                           addr = "Test Subject Address")

def get_valid_subject_metadata_jur() -> SubjectMetadataJur:
    return SubjectMetadataJur(name = "Test Partner",
                              id = "TP",
                              addr = "Test Partner Address",
                              jurisdiction = "XX")

def get_valid_fees() -> Fees:
    return Fees(mint=100, burn=100, prof=100, mngm=100)

def get_collaterals(uni_lp_fee: int) -> list[CollateralInfo]:
    return [
        CollateralInfo(token=WBTC, uniLpFee=uni_lp_fee, weightBps=5000),
        CollateralInfo(token=UNI , uniLpFee=uni_lp_fee, weightBps=3000),
        CollateralInfo(token=PAXG, uniLpFee=uni_lp_fee, weightBps=2000)
    ]

def get_input_swaps(univ4_helper: UniswapV4Helper, amounts: list[int]) -> list[UniversalRouterParams]:
    return [
        univ4_helper.buildExactInputSingleSwap(USDC, WBTC, POOL_USDC_WBTC_FEE, False, amounts[0]),
        univ4_helper.buildExactInputSingleSwap(USDC, UNI , POOL_USDC_UNI_FEE , False, amounts[1]),
        univ4_helper.buildExactInputSingleSwap(USDC, PAXG, POOL_USDC_PAXG_FEE, False, amounts[2])
    ]

def get_output_swaps(univ4_helper: UniswapV4Helper, amounts: list[int]) -> list[UniversalRouterParams]:
    return [
        univ4_helper.buildExactInputSingleSwap(WBTC, USDC, POOL_USDC_WBTC_FEE, False, amounts[0]),
        univ4_helper.buildExactInputSingleSwap(UNI , USDC, POOL_USDC_UNI_FEE , False, amounts[1]),
        univ4_helper.buildExactInputSingleSwap(PAXG, USDC, POOL_USDC_PAXG_FEE, False, amounts[2])
    ]

def mint_and_approve_input_token(univ4_helper: UniswapV4Helper, protocolToken: ProtocolToken, collaterals: list[CollateralInfo], input_token: IERC20, total_mint: int, user: Address) -> list[UniversalRouterParams]:
    amounts = []
    for i, coll in enumerate(collaterals):
        amounts.append(total_mint * coll.weightBps // 10_000)

    swaps = get_input_swaps(univ4_helper, amounts)
    mint_erc20(input_token, user, total_mint)
    input_token.approve(protocolToken.address, total_mint, from_=user)
    return swaps

def mint_and_approve_collaterals(protocolToken: ProtocolToken, collaterals: list[CollateralInfo], amounts: list[int], user: Address):
    for i, coll in enumerate(collaterals):
        token = IERC20(coll.token, chain=protocolToken.chain)
        mint_erc20(token, user, amounts[i])
        token.approve(protocolToken.address, amounts[i], from_=user) # approve protocolToken to spend them

def permit2_max_approve(token: Address, spender: Address | Account, from_: Address, chain_: Chain):
    IERC20(token, chain=chain_).approve(UNI_PERMIT_2, (2**256)-1, from_=from_)
    IPermit2(UNI_PERMIT_2, chain=chain_).approve(token, spender, (2**160)-1, (2**48)-1, from_=from_)

def swap_on_protocol_token_pool(univ4_helper: UniswapV4Helper, protocolToken: ProtocolToken, collateral_idx: int, buy_protocol_token: bool, swap_amount: int, user: Address):
    # load pool data from protocolToken
    pool_state = protocolToken.getPoolState()
    collateral = pool_state[collateral_idx].collateral
    uni_lp_fee = pool_state[collateral_idx].uniLpFee

    some_collateral = IERC20(collateral, chain=protocolToken.chain)

    if buy_protocol_token:
        mint_erc20(some_collateral, user, swap_amount)
    else:
        # we can't use mint_erc20 on protocolToken - it would destroy it's invariant of fair price
        assert protocolToken.balanceOf(user) >= swap_amount, "User doesn't have enough protocol tokens"

    input, output = (some_collateral.address, protocolToken.address) if buy_protocol_token else (protocolToken.address, some_collateral.address)

    permit2_max_approve(input, UNI_V4_UNIVERSAL_ROUTER, user, protocolToken.chain)

    router_params = univ4_helper.buildExactInputSingleSwap(input, output, uni_lp_fee, True, swap_amount, from_=user)

    IUniversalRouter(UNI_V4_UNIVERSAL_ROUTER, chain=protocolToken.chain).execute(router_params.commands, router_params.inputs, 2**256-1, from_=user)

def assert_root_error(e: ExceptionWrapper, error_name: str):
    revert_err: TransactionRevertedError = e.value
    root_trace: CallTrace = revert_err.tx.call_trace
    while (root_trace.subtraces != ()): # Go all the way down to the root
        root_trace = root_trace.subtraces[-1]
    while root_trace.error_name is None: # Go up until the first error
        root_trace = root_trace.parent

    if not root_trace.error_name == error_name:
        breakpoint()

def print_separator(text: str):
    print("-" * 100)
    print(text)
    print("-" * 100)

def print_protocol_token_state(protocolToken: ProtocolToken, issuer: Address, user: Address, factory: Address, fee_treasury: Address, num: int = 0):
    print_separator(f"Protocol state {num if num > 0 else ''}")
    pools_idx_sum = 0
    for i, pool in enumerate(protocolToken.getPoolState()):
        print(f"Pool {i}:")
        print_pool_state(pool, protocolToken.address)
        pools_idx_sum += pool.reserveProtocolToken

    print("Protocol token total supply : ", protocolToken.totalSupply())
    print("Protocol token in pools     : ", pools_idx_sum)
    print("Protocol token in market")
    print("   Protocol token contract  : ", format_token_amount(protocolToken.balanceOf(protocolToken.address), 18))
    print("   Fee Treasury    : ", format_token_amount(protocolToken.balanceOf(fee_treasury), 18))
    print("   Factory         : ", format_token_amount(protocolToken.balanceOf(factory), 18))
    print("   Fee Router      : ", format_token_amount(protocolToken.balanceOf(IFactory(factory).feeRouter()), 18))
    print("   Issuer          : ", format_token_amount(protocolToken.balanceOf(issuer), 18))
    print("   User            : ", format_token_amount(protocolToken.balanceOf(user), 18))

    print("Protocol token contract dust: ")
    for i, pool in enumerate(protocolToken.getPoolState()):
        token = IERC20Metadata(pool.collateral, chain=protocolToken.chain)
        print("   ", token.symbol(), "          : ", token.balanceOf(protocolToken.address))

def print_token_pools(protocolToken: ProtocolToken):
    print(f"Total Supply: {format_amount(protocolToken.totalSupply())}")
    for i, pool in enumerate(protocolToken.getPoolState()):
        print(f"Pool {i}:")
        print_pool_state(pool, protocolToken.address)

def print_pool_state(pool: PoolState, protocol_token_address: Address):
    token_symbol, token_decimals = get_token_info(protocol_token_address)
    collateral_symbol, collateral_decimals = get_token_info(pool.collateral)

    reserve_token_formatted = format_token_amount(pool.reserveProtocolToken, token_decimals)
    reserve_collateral_formatted = format_token_amount(pool.reserveCollateral, collateral_decimals)

    # Format fee percentage
    fee_percent = pool.uniLpFee / 10000  # Convert pips to percentage

    # Determine token ordering (Uniswap orders by address: token0 < token1)
    token_is_token0 = protocol_token_address < pool.collateral

    if token_is_token0:
        # Protocol token is token0, collateral is token1
        # Price represents collateral/protocol token (token1/token0)
        price_collateral_per_token = format_price_qx96(pool.priceCurrentQX96, token_decimals, collateral_decimals)
    else:
        # Collateral is token0, protocol token is token1
        # Price represents protocol token/collateral (token1/token0)
        # So we need to invert to get collateral/protocol token
        price_token_per_collateral = format_price_qx96(pool.priceCurrentQX96, collateral_decimals, token_decimals)
        price_collateral_per_token = 1.0 / float(price_token_per_collateral) if float(price_token_per_collateral) != 0 else 0
        price_collateral_per_token = f"{price_collateral_per_token:.6f}".rstrip('0').rstrip('.')

    reverse_price = 1.0 / float(price_collateral_per_token) if float(price_collateral_per_token) != 0 else 0

    print(f"  🏊 Pool: {token_symbol}/{collateral_symbol} ({fee_percent:.3f}%)")
    print(f"  📊 Weight: {format_bps(pool.weightBps)}")
    print(f"  🏷️  Collateral: {collateral_symbol} - {pool.collateral}")
    print(f"  💰 Reserves:")
    print(f"    • {token_symbol}: {reserve_token_formatted}")
    print(f"    • {collateral_symbol}: {reserve_collateral_formatted}")
    print(f"  📏 Price:")
    print(f"    • {token_symbol}: {price_collateral_per_token}", collateral_symbol)
    print(f"    • {collateral_symbol}: {reverse_price:.6f}".rstrip('0').rstrip('.'), token_symbol)
    print(f"  💧 Liquidity: {pool.liquidity}")
    print(f"  🎯 Ticks: {pool.tickCurrent} from: [{pool.tickLower}, {pool.tickUpper}]")

def print_stake_state(stake : Stake):
    print(f"Staked: {stake.staked}")
    print(f"Shares: {stake.shares}")
    print(f"Unpaid Fees: {stake.unpaidFees}")
    print(f"Last Action: {stake.lastAction}")

def print_gas_estimate(op_type: str, gas: int):
    gas_in_millions = gas / 1_000_000
    estimated_gas_in_millions = (10 * gas // 3) / 1_000_000
    print(f"{op_type} gas (3 collaterals): {gas_in_millions:.2f} M --- Estimate for (10 collaterals): {estimated_gas_in_millions:.2f} M")

def format_amount(amount: int) -> str:
    return f"{amount / E18:.2f}"

def format_bps(bps: int) -> str:
    return f"{bps / 100:.2f}%"

def get_token_info(addr: Address) -> tuple[str, int]:
    """
    Get token symbol and decimals for a given address.
    Handles zero address as ETH correctly.
    """
    if addr == Address.ZERO:
        return " ETH", 18
    else:
        try:
            token = IERC20Metadata(addr)
            return token.symbol(), token.decimals()
        except:
            # Fallback if metadata is not available
            return f"Token({str(addr)[:8]}...)", 18

def format_token_amount(amount: int, decimals: int) -> str:
    """
    Format token amount with proper decimal places.
    Removes trailing zeros and decimal point if not needed.
    """
    if amount == 0:
        return "0"
    formatted = f"{amount / (10 ** decimals):.{decimals}f}".rstrip('0').rstrip('.')
    return formatted if formatted else "0"

def format_price_qx96(price: int, token0_decimals: int = 18, token1_decimals: int = 18) -> str:
    """
    Format Uniswap's sqrt price X96 format to actual price.
    Uniswap stores prices as sqrt(price) * 2^96, so we need to:
    1. Square the price and divide by 2^192 to get the raw price ratio
    2. Adjust for token decimal differences

    The price represents token1/token0 in terms of their raw units.
    """
    if price == 0:
        return "0"

    # Convert from sqrt price X96 to raw price ratio
    exp_price = price ** 2
    raw_price = exp_price / (2 ** 192)

    # Adjust for decimal differences: multiply by (10^token0_decimals / 10^token1_decimals)
    decimal_adjustment = (10 ** token0_decimals) / (10 ** token1_decimals)
    actual_price = raw_price * decimal_adjustment

    # Format with appropriate precision
    if actual_price > 1:
        return f"{actual_price:.8f}"
    elif actual_price > 0.0001:
        return f"{actual_price:.12f}"
    elif actual_price > 0.00000001:
        return f"{actual_price:.16f}"
    elif actual_price > 0.0000000000000001:
        return f"{actual_price:.20f}"
    else:
        return f"{actual_price:.40f}"
