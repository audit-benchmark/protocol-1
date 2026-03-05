from wake.testing import *
from tests.config import *
from tests.helpers import *

from pytypes.node_modules.openzeppelin.contracts.token.ERC20.IERC20 import IERC20
from pytypes.node_modules.openzeppelin.contracts.token.ERC20.extensions.IERC20Metadata import IERC20Metadata
from pytypes.tests.mock.UniswapV4Helper import UniswapV4Helper


def print_unipool_state(unipool: UniswapV4Helper.UniPool):
    token0_symbol, token0_decimals = get_token_info(unipool.poolKey.currency0)
    token1_symbol, token1_decimals = get_token_info(unipool.poolKey.currency1)

    reserve0_formatted = format_token_amount(unipool.reserveToken0, token0_decimals)
    reserve1_formatted = format_token_amount(unipool.reserveToken1, token1_decimals)

    # Format fee in basis points (fee is in pips: 1000 pips = 0.1%)
    fee_percent = unipool.poolKey.fee / 10000  # Convert pips to percentage

    # Show both price directions
    price_token1_per_token0 = format_price_qx96(unipool.priceCurrentQX96, token0_decimals, token1_decimals)
    reverse_price = 1.0 / float(price_token1_per_token0) if float(price_token1_per_token0) != 0 else 0

    print(f"  📊 Pool: {token0_symbol}/{token1_symbol} ({fee_percent:.3f}%)")
    print(f"  🏷️  Tokens:")
    print(f"    • Token0: {token0_symbol} ({token0_decimals}) - {unipool.poolKey.currency0}")
    print(f"    • Token1: {token1_symbol} ({token1_decimals}) - {unipool.poolKey.currency1}")
    print(f"  💰 Reserves:")
    print(f"    • {token0_symbol}: {reserve0_formatted}")
    print(f"    • {token1_symbol}: {reserve1_formatted}")
    print(f"  📏 Price:")
    print(f"    • {token0_symbol}: {price_token1_per_token0}", token1_symbol)
    print(f"    • {token1_symbol}: {reverse_price:.6f}".rstrip('0').rstrip('.'), token0_symbol)
    print(f"  💧 Liquidity: {unipool.liquidity}")
    print(f"  🎯 Current Tick: {unipool.tickCurrent}")

def try_pool_key(univ4_helper: UniswapV4Helper, token0: Address, token1: Address, pool_fee: int):
    amount = 5 * 1_000_000

    if token0 != Address.ZERO:
        univ4_helper.approveUniswapIntegration(token0)
        mint_erc20(IERC20(token0), univ4_helper.address, amount)

    with may_revert() as e:
        univ4_helper.swapExactInputSingle(token0, token1, pool_fee, amount)

    print()

    exist = True
    if e.value:
        error: TransactionRevertedError = e.value
        # then the pool should exist unless the error is PoolNotInitialized
        if error.__class__.__name__ == "PoolNotInitialized":
            exist = False
            print("❌ DOESN'T EXIST")
            token0_symbol, _ = get_token_info(token0)
            token1_symbol, _ = get_token_info(token1)
            fee_percent = pool_fee / 10000  # Convert pips to percentage
            print(f"  📊 Pool: {token0_symbol}/{token1_symbol} ({fee_percent:.3f}%)")
        else:
            print(f"🚧 SWAP FAILED: {error}")

    if exist:
        key, _ = univ4_helper.createPoolKey(token0, token1, pool_fee)
        state = univ4_helper.getPoolState(key)
        print("✅ DOES EXIST")
        print_unipool_state(state)


@chain.connect(fork=CHAIN_URL)
@on_revert(revert_handler)
def test_default():

    univ4_helper = UniswapV4Helper.deploy(UNI_V4_UNIVERSAL_ROUTER, UNI_V4_POOL_MANAGER, UNI_PERMIT_2)

    print()
    print_separator("USDC Pairs")

    try_pool_key(univ4_helper, USDC, WBTC, POOL_USDC_WBTC_FEE)
    try_pool_key(univ4_helper, USDC, UNI , POOL_USDC_UNI_FEE)
    try_pool_key(univ4_helper, USDC, PAXG, POOL_USDC_PAXG_FEE)
    try_pool_key(univ4_helper, USDC, SERV, POOL_USDC_SERV_FEE)
    try_pool_key(univ4_helper, USDC, INCH, POOL_USDC_INCH_FEE)


    print()
    print_separator("ETH Pairs")
    # Pools with ETH - not supported yet, as we support only ERC20 for now

    try_pool_key(univ4_helper, USDC, ETH, 500)
    try_pool_key(univ4_helper, WBTC, ETH, 3000)
    try_pool_key(univ4_helper, UNI , ETH, 3000)

    print()
    print_separator("WETH Pairs")
    # Pools with WETH - uniswap v4 bans it on FE in favor of ETH

    try_pool_key(univ4_helper, USDC, WETH, 500)
    try_pool_key(univ4_helper, WBTC, WETH, 3000)
    try_pool_key(univ4_helper, UNI , WETH, 3000)

    # mint_erc20 fails to mint
    #try_pool_key(univ4_helper, LINK, ETH, 3000)
    #try_pool_key(univ4_helper, USDC, LINK, 3000)
    #try_pool_key(univ4_helper, LINK, WETH, 3000)
