from wake.testing import *
import os
from dotenv import load_dotenv

load_dotenv()  # Load environment variables from .env file

BLOCK_NUMBER = 22686533
CHAIN_URL = f"{os.getenv('WAKE_DEFAULT_RPC_URL')}@{BLOCK_NUMBER}"


# --------------------------------- Uniswap V4 --------------------------------

# https://docs.uniswap.org/contracts/v4/deployments

UNI_V4_POOL_MANAGER : Address = Address("0x000000000004444c5dc75cB358380D2e3dE08A90")
UNI_V4_POSITION_MANAGER : Address = Address("0xbd216513d74c8cf14cf4747e6aaa6420ff64ee9e")
UNI_V4_UNIVERSAL_ROUTER : Address = Address("0x66a9893cc07d91d95644aedd05d03f95e1dba8af")
UNI_PERMIT_2 = Address("0x000000000022D473030F116dDEE9F6B43aC78BA3")

# ----------------------------------- Tokens ----------------------------------

USDC = Address("0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48") # USD Coin

WBTC = Address("0x2260FAC5E5542a773Aa44fBCfeDf7C193bc2C599") # 100.000$ - Wrapped Bitcoin
UNI  = Address("0x1f9840a85d5af5bf1d1762f925bdaddc4201f984") # 7$ - Uniswap
INCH = Address("0x111111111117dc0aa78b770fa6a738034120c302") # 0.17$ - 1inch
PAXG = Address("0x45804880de22913dafe09f4980848ece6ecbaf78") # 3337$ -PAX Gold
SERV = Address("0x40e3d1a4b2c47d9aa61261f5606136ef73e28042") # 0.05$ - Open Serv AI

POOL_USDC_WBTC_FEE = 3000 # 0.03%
POOL_USDC_UNI_FEE  = 3000 # 0.03%
POOL_USDC_PAXG_FEE = 3000 # 0.03%
POOL_USDC_SERV_FEE = 3000 # 0.03%
POOL_USDC_INCH_FEE = 10000 # 0.1%

E18 = 10 ** 18
E8  = 10 ** 8
E6  = 10 ** 6

# -------------------------------- Avoid using --------------------------------

# Pools with ETH - not supported by protocol (yet), as we support only ERC20 for now
ETH = Address.ZERO # Ether

# Pools with WETH - not supported by Uniswap V4 - banned in frontend
# V4 can work with native ETH and it's cheaper to use it
WETH = Address("0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2") # Wrapped Ether

# mint_erc20 fails to mint LINK
LINK = Address("0x514910771AF9Ca656af840dff83E8264EcF986CA") # Chainlink
