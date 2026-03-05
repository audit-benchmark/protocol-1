from wake.testing import *
from tests.config import *
from tests.helpers import *

from pytypes.src.contracts.factory.Factory import Factory
from pytypes.src.interfaces.protocol.IProtocolToken import IProtocolToken
from pytypes.src.interfaces.protocol.IProtocolConfig import IProtocolConfig
from pytypes.src.interfaces.protocol.strategy.common.IStrategy import IStrategy
from pytypes.src.interfaces.protocol.strategy.ICreatePoolStrategy import ICreatePoolStrategy
from pytypes.src.interfaces.common.structs import Const, ProtocolInitParams

from pytypes.tests.mock.UniswapV4Helper import UniswapV4Helper

from pytypes.node_modules.openzeppelin.contracts.token.ERC20.IERC20 import IERC20
from pytypes.node_modules.openzeppelin.contracts.access.IAccessControl import IAccessControl

FACTORY_OWNER : Address
FACTORY : Factory
ISSUER : Address
USER : Address
INIT_PARAMS : ProtocolInitParams
CONST : Const

def init():
    global FACTORY_OWNER
    global FACTORY
    global ISSUER
    global USER
    global INIT_PARAMS
    global CONST
    global PARTNER_OWNER
    global PARTNER_CONTRACT
    global AGENT
    global UNIV4_HELPER
    global PROTOCOL_HOOK

    FACTORY_OWNER = default_chain.accounts[0]
    PARTNER_OWNER = default_chain.accounts[5]
    AGENT = default_chain.accounts[6]
    USER = default_chain.accounts[9]

    CONST = Const.deploy(from_=FACTORY_OWNER)
    FACTORY = deploy_factory(FACTORY_OWNER)

    INIT_PARAMS = ProtocolInitParams(
        fees=Fees(mint=100, burn=200, prof=300, mngm=400),
        minStakeThreshold=2000,
        lpDisbalanceLimit=2500,
        nativeToken=WETH,
        maxMint=1000,
        maxBurn=1000,
        frozenAccounts=[],
        limitedAccounts=[],
    )

    ISSUER = add_issuer(FACTORY, default_chain.accounts[1], from_ = FACTORY_OWNER)

    PARTNER_CONTRACT = deploy_partner(FACTORY, FACTORY_OWNER, PARTNER_OWNER, False)

    PARTNER_CONTRACT.proposeAgent(AGENT, get_valid_subject_metadata(), get_valid_fees(), from_=PARTNER_OWNER)
    PARTNER_CONTRACT.acceptAgent(from_= AGENT)

    PROTOCOL_HOOK = ProtocolHook(FACTORY.getImplementation(type_=AddressOf.IProtocolHook, version_=1), chain=FACTORY.chain)
    UNIV4_HELPER = UniswapV4Helper.deploy(get_integration_addresses(), PROTOCOL_HOOK)

def generate_fees_on_all_pools(protocol_token: IProtocolToken):
    # Generate some fees
    swap_on_protocol_token_pool(UNIV4_HELPER, protocol_token, 0, True, 4_124_542, USER)
    swap_on_protocol_token_pool(UNIV4_HELPER, protocol_token, 1, True, 74 * 10**17, USER)
    swap_on_protocol_token_pool(UNIV4_HELPER, protocol_token, 2, True, 191 * 10**15, USER)

@chain.connect(fork=CHAIN_URL)
def test_cant_init_implementation():
    init()

    protocol_v1_impl = ProtocolToken.deploy(from_=FACTORY_OWNER)

    params = ProtocolInitParams(
        name="Test Protocol",
        symbol="TP",
        issuer=ISSUER,
        integrationAddresses=get_integration_addresses(),
        protocolConfig=Address.ZERO,
        createPoolStrategy=Address.ZERO,
        decreaseLiquidityStrategy=Address.ZERO,
        increaseLiquidityStrategy=Address.ZERO,
        utilityStrategy=Address.ZERO,
        protocolHook=Address.ZERO,
    )

    with must_revert(IProtocolToken.NotProxy):
        protocol_v1_impl.initialize(params, from_=FACTORY_OWNER)
@chain.connect(fork=CHAIN_URL)
def test_create_protocol():
    init()

    name = "Test Protocol"
    symbol = "PTK"

    with must_revert(IAccessControl.AccessControlUnauthorizedAccount):
         FACTORY.createProtocol(name_=name, symbol_=symbol, version_=1, from_=USER)

    protocol, protocol_config = deploy_protocol(FACTORY, ISSUER, name, symbol)

    assert protocol.factory().address == FACTORY.address
    assert protocol.owner() == ISSUER
    assert protocol.name() == name
    assert protocol.symbol() == symbol

    assert protocol.protocolConfig() == protocol_config

    assert protocol_config.factory().address == FACTORY.address
    assert protocol_config.owner() == ISSUER

@chain.connect(fork=CHAIN_URL)
@on_revert(revert_handler)
def test_initialize():
    init()

    protocol_token, protocol_token_config = deploy_protocol_token(FACTORY, ISSUER, "Test Protocol", "PTK")

    protocol_token_config.setMultipleParams(INIT_PARAMS, from_=ISSUER)
    assert protocol_token_config.getFees() == INIT_PARAMS.fees
    assert protocol_token_config.minStakeThreshold() == INIT_PARAMS.minStakeThreshold
    assert protocol_token_config.lpDisbalanceLimit() == INIT_PARAMS.lpDisbalanceLimit
    assert protocol_token_config.nativeToken() == INIT_PARAMS.nativeToken
    assert protocol_token_config.maxMint() == INIT_PARAMS.maxMint
    assert protocol_token_config.maxBurn() == INIT_PARAMS.maxBurn

    ammount_mint = 1000 * E18
    uni_lp_fee = 100
    collaterals = get_collaterals(uni_lp_fee)
    transfers = [100 * E18, 200 * E18, 300 * E18]

    with must_revert(IStrategy.LengthMismatchOfParams):
        bad_transfers = [1 * E18, 1 * E18]
        protocol_token.initialMint(ammount_mint, collaterals, bad_transfers, from_=ISSUER)

    with must_revert(ICreatePoolStrategy.TokenZeroAddress):
        collaterals[0].token = Address(0) # bad address
        protocol_token.initialMint(ammount_mint, collaterals, transfers, from_=ISSUER)

    with must_revert(ICreatePoolStrategy.FeeTooHigh):
        collaterals[0].token = WETH # fix address
        collaterals[0].uniLpFee = 100_000 # bad fee
        protocol_token.initialMint(ammount_mint, collaterals, transfers, from_=ISSUER)

    with must_revert(ICreatePoolStrategy.InvalidWeightSum):
        collaterals[0].uniLpFee = uni_lp_fee # fix fee
        collaterals[0].weightBps = 4900 # bad weight
        protocol_token.initialMint(ammount_mint, collaterals, transfers, from_=ISSUER)

    collaterals[0].weightBps = 5000 # fix weight

    mint_and_approve_collaterals(protocol_token, collaterals, transfers, ISSUER)

    protocol_token.initialMint(ammount_mint, collaterals, transfers, from_=ISSUER)

@chain.connect(fork=CHAIN_URL)
@on_revert(revert_handler)
def test_mint():
    init()

    protocol_token, protocol_token_config = deploy_protocol_token(FACTORY, ISSUER, "Test Protocol", "PTK")
    protocol_token_config.setMultipleParams(INIT_PARAMS, from_=ISSUER)

    ammount_mint = 1_000_000 * E18
    collaterals = get_collaterals(100)
    transfers = [100 * E18, 200 * E18, 300 * E18]

    mint_and_approve_collaterals(protocol_token, collaterals, transfers, ISSUER)

    protocol_token.initialMint(ammount_mint, collaterals, transfers, from_=ISSUER)

    transfers = [9 * E18, 18 * E18, 25 * E18]
    mint_and_approve_collaterals(protocol_token, collaterals, transfers, USER)

    PARTNER_CONTRACT.mint(protocol_token.address, AGENT, USER, transfers, from_=USER)

@chain.connect(fork=CHAIN_URL)
@on_revert(revert_handler)
def test_burn():
    init()

    protocol_token, protocol_token_config = deploy_protocol_token(FACTORY, ISSUER, "Test Protocol", "PTK")
    protocol_token_config.setMultipleParams(INIT_PARAMS, from_=ISSUER)

    ammount_mint = 1000 * E18
    collaterals = get_collaterals(100)
    transfers = [100 * E6, 8600 * E18, 12 * E18]
    mint_and_approve_collaterals(protocol_token, collaterals, transfers, ISSUER)

    tx = protocol_token.initialMint(ammount_mint, collaterals, transfers, from_=ISSUER)
    print_gas_estimate("Initial mint", tx.gas_used)

    transfers = [9 * E6, 831 * E18, 1 * E18]
    mint_and_approve_collaterals(protocol_token, collaterals, transfers, USER)

    tx = PARTNER_CONTRACT.mint(protocol_token.address, AGENT, USER, transfers, from_=USER)
    print_gas_estimate("Mint .......", tx.gas_used)

    ammount_burn = 10 * E18
    tx = PARTNER_CONTRACT.burn(protocol_token.address, AGENT, ammount_burn, USER, from_=USER)
    print_gas_estimate("Burn .......", tx.gas_used)

@chain.connect(fork=CHAIN_URL)
@on_revert(revert_handler)
def test_mint_with_swaps():
    init()

    protocol_token, protocol_token_config = deploy_protocol_token(FACTORY, ISSUER, "Test Protocol", "PTK")
    protocol_token_config.setMultipleParams(INIT_PARAMS, from_=ISSUER)

    uni_lp_fee = 100
    collaterals = get_collaterals(uni_lp_fee)
    input_token = IERC20(USDC, chain=chain)

    amount_mint = 100_000 * E18
    input_amount = 100_000 * E6
    swaps = mint_and_approve_input_token(UNIV4_HELPER, protocol_token, collaterals, input_token, input_amount, ISSUER)

    tx = protocol_token.initialMint_(amount_mint, collaterals, swaps, input_token, input_amount, from_=ISSUER)
    print_gas_estimate("Initial mint with swaps", tx.gas_used)

    # Do some buys on protocol token pools
    swap_on_protocol_token_pool(UNIV4_HELPER, protocol_token, 0, True, 9_124_542, USER)
    swap_on_protocol_token_pool(UNIV4_HELPER, protocol_token, 1, True, 142 * 10**17, USER)
    swap_on_protocol_token_pool(UNIV4_HELPER, protocol_token, 2, True, 391 * 10**15, USER)

    # Try a sell on protocol token pools
    swap_on_protocol_token_pool(UNIV4_HELPER, protocol_token, 0, False, 32 * E18, USER)
    swap_on_protocol_token_pool(UNIV4_HELPER, protocol_token, 1, False, 112 * E18, USER)
    swap_on_protocol_token_pool(UNIV4_HELPER, protocol_token, 2, False, 34 * E18, USER)

    # Try minting position
    with must_revert() as e:
        wbtc_amount = 10 * E6
        protocol_token_amount = 184 * E18
        protocol_token.transfer(UNIV4_HELPER, protocol_token_amount, from_=USER)
        mint_erc20(IERC20(WBTC, chain=chain), UNIV4_HELPER, wbtc_amount)
        UNIV4_HELPER.approveUniswapIntegration(WBTC)
        UNIV4_HELPER.approveUniswapIntegration(protocol_token.address)
        UNIV4_HELPER.mintPosition(protocol_token.address, WBTC, uni_lp_fee, protocol_token_amount, wbtc_amount, from_=USER)
    assert_root_error(e, "LiquidityProviderNotAllowed")

    # Minting position should work after allowing the provider
    PROTOCOL_HOOK.setAllowedLiquidityProvider(UNIV4_HELPER, protocol_token.address, WBTC, uni_lp_fee, True, from_=FACTORY_OWNER)
    UNIV4_HELPER.mintPosition(protocol_token.address, WBTC, uni_lp_fee, protocol_token_amount, wbtc_amount, from_=USER)

    input_amount = 3_000 * E6
    swaps = mint_and_approve_input_token(UNIV4_HELPER, protocol_token, collaterals, input_token, input_amount, USER)

    tx = PARTNER_CONTRACT.mint_(protocol_token.address, AGENT, USER, swaps, input_token, input_amount, from_=USER)
    print_gas_estimate("Mint with swaps .......", tx.gas_used)