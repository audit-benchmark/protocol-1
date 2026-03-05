from wake.testing import *
from pytypes.src.contracts.factory.Factory import Factory
from tests.config import *
from tests.helpers import *
from pytypes.src.contracts.protocol.Staking import Staking
from pytypes.src.interfaces.partner.IPartner import IPartner
from pytypes.src.interfaces.common.IFactoryChild import IFactoryChild
from pytypes.src.interfaces.protocol.IProtocolToken import IProtocolToken
from pytypes.src.interfaces.protocol.IProtocolConfig import IProtocolConfig
from pytypes.src.interfaces.common.structs import Const
from pytypes.tests.mock.UniswapV4Helper import UniswapV4Helper
from pytypes.src.interfaces.protocol.IStaking import IStaking
from pytypes.src.interfaces.common.IOwnable import IOwnable
from pytypes.node_modules.openzeppelin.contracts.utils.Pausable import Pausable

from pytypes.node_modules.openzeppelin.contracts.token.ERC20.IERC20 import IERC20

FACTORY_OWNER : Address
FACTORY : Factory
PARTNER_CONTRACT : BasePartner
CONST : Const
AGENT : Address
USER : Address
PROTOCOL_TOKEN : IProtocolToken
PROTOCOL_CONFIG : IProtocolConfig
STAKING : IStaking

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
    global PROTOCOL_TOKEN
    global PROTOCOL_CONFIG
    global STAKING

    FACTORY_OWNER = default_chain.accounts[0]
    PARTNER_OWNER = default_chain.accounts[5]
    AGENT = default_chain.accounts[6]
    USER = default_chain.accounts[9]

    CONST = Const.deploy(from_=FACTORY_OWNER)
    FACTORY = deploy_factory(FACTORY_OWNER)

    INIT_PARAMS = ProtocolTokenConfigParams(
        fees=Fees(mint=100, burn=200, prof=300, mngm=500),
        minStakeThreshold=5000,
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

    PROTOCOL_TOKEN, PROTOCOL_CONFIG = deploy_protocol_token(FACTORY, ISSUER, "Test Protocol Token", "PTK")

    PROTOCOL_CONFIG.setMultipleParams(INIT_PARAMS, from_=ISSUER)

    ammount_mint = 1000 * E18
    uni_lp_fee = 100
    collaterals = get_collaterals(uni_lp_fee)
    transfers = [100 * E18, 200 * E18, 300 * E18]
    mint_and_approve_collaterals(PROTOCOL_TOKEN, collaterals, transfers, ISSUER)

    PROTOCOL_TOKEN.initialMint(ammount_mint, collaterals, transfers, from_=ISSUER)
    STAKING = Staking(FACTORY.createStaking(PROTOCOL_TOKEN.address, 1, from_=ISSUER).return_value, chain=PROTOCOL_TOKEN.chain)
    amount_mint = 1000 * E18
    mint_erc20(PROTOCOL_TOKEN, ISSUER, amount_mint)
    mint_erc20(PROTOCOL_TOKEN, USER, amount_mint)

def init_stake(amount_init_stake: int):
    PROTOCOL_TOKEN.approve(STAKING.address, amount_init_stake, from_=ISSUER)
    STAKING.initialStake(amount_init_stake, from_=ISSUER)

@chain.connect(fork=CHAIN_URL)
def test_init_stake():
    init()
    mint_erc20(PROTOCOL_TOKEN, ISSUER, 1000 * E18)

    amount_init_stake = 100 * E18

    with must_revert(IOwnable.SenderNotOwner):
        STAKING.initialStake(amount_init_stake, from_=USER)

    init_stake(amount_init_stake)

    with must_revert(IStaking.StakingAlreadyInitialized):
        STAKING.initialStake(amount_init_stake, from_=ISSUER)

    stake_issuer = STAKING.stakeOf(ISSUER)
    assert stake_issuer.staked == amount_init_stake
    assert stake_issuer.shares == amount_init_stake

@chain.connect(fork=CHAIN_URL)
def test_stake():
    init()

    amount_init_stake = 100 * E18
    amount_user_stake = 200 * E18

    with must_revert(IFactory.PartnerNotAccepted):
        STAKING.stake(amount_user_stake, CallContext(user=USER, agent=AGENT, agentShare=get_valid_fees()), from_=USER)

    with must_revert(IStaking.StakingNotInitialized):
        PARTNER_CONTRACT.stake(PROTOCOL_TOKEN, AGENT, amount_user_stake, from_=USER)

    init_stake(amount_init_stake)

    PROTOCOL_TOKEN.approve(STAKING.address, amount_user_stake, from_=USER)

    user_balance_before = PROTOCOL_TOKEN.balanceOf(USER)
    contract_balance_before = PROTOCOL_TOKEN.balanceOf(STAKING.address)
    PARTNER_CONTRACT.stake(PROTOCOL_TOKEN, AGENT, amount_user_stake, from_=USER)
    user_balance_after = PROTOCOL_TOKEN.balanceOf(USER)
    contract_balance_after = PROTOCOL_TOKEN.balanceOf(STAKING.address)

    assert user_balance_after == user_balance_before - amount_user_stake
    assert contract_balance_after == contract_balance_before + amount_user_stake

    stake_user = STAKING.stakeOf(USER)

    assert stake_user.staked == amount_user_stake
    assert stake_user.shares == amount_user_stake
    assert stake_user.partner == PARTNER_CONTRACT._address
    assert stake_user.agent == AGENT._address

@chain.connect(fork=CHAIN_URL)
def test_unstake():
    init()

    amount_stake = 100 * E18
    amount_unstake = 50 * E18

    init_stake(100 * E18)

    PROTOCOL_TOKEN.approve(STAKING.address, amount_stake, from_=USER)
    PARTNER_CONTRACT.stake(PROTOCOL_TOKEN, AGENT, amount_stake, from_=USER)

    with must_revert(IFactory.PartnerNotAccepted):
        STAKING.unstake(amount_unstake, CallContext(user=USER, agent=AGENT, agentShare=get_valid_fees()), from_=USER)

    user_balance_before = PROTOCOL_TOKEN.balanceOf(USER)
    PARTNER_CONTRACT.unstake(PROTOCOL_TOKEN, AGENT, amount_unstake, from_=USER)
    user_balance_after = PROTOCOL_TOKEN.balanceOf(USER)

    assert user_balance_after == user_balance_before + amount_unstake

    stake_user = STAKING.stakeOf(USER)
    assert stake_user.staked == amount_stake - amount_unstake
    assert stake_user.shares == amount_stake - amount_unstake

@chain.connect(fork=CHAIN_URL)
def test_unstake_all():
    init()

    amount_stake = 100 * E18

    init_stake(100 * E18)

    user_balance_before = PROTOCOL_TOKEN.balanceOf(USER)

    PROTOCOL_TOKEN.approve(STAKING.address, amount_stake, from_=USER)
    PARTNER_CONTRACT.stake(PROTOCOL_TOKEN, AGENT, amount_stake, from_=USER)

    with must_revert(IFactory.PartnerNotAccepted):
        STAKING.unstakeAll(CallContext(user=USER, agent=AGENT, agentShare=get_valid_fees()), from_=USER)

    PARTNER_CONTRACT.unstakeAll(PROTOCOL_TOKEN, AGENT, from_=USER)

    user_balance_after = PROTOCOL_TOKEN.balanceOf(USER)

    assert user_balance_before == user_balance_after

    stake_user = STAKING.stakeOf(USER)

    assert stake_user.staked == 0
    assert stake_user.shares == 0

@chain.connect(fork=CHAIN_URL)
def test_unstake_cannot_cover_fees():
    init()

    amount_stake = 100 * E18
    init_stake(100 * E18)

    PROTOCOL_TOKEN.approve(STAKING.address, amount_stake, from_=USER)
    PARTNER_CONTRACT.stake(PROTOCOL_TOKEN, AGENT, amount_stake, from_=USER)

    chain.mine(lambda x: x + (21*365*24*60*60))

    with must_revert(IStaking.CannotCoverFees):
        PARTNER_CONTRACT.unstakeAll(PROTOCOL_TOKEN, AGENT, from_=USER)

@chain.connect(fork=CHAIN_URL)
def test_claim_rewards():
    init()

    amount_stake = 100 * E18

    init_stake(100 * E18)

    PROTOCOL_TOKEN.approve(STAKING.address, amount_stake, from_=USER)
    PARTNER_CONTRACT.stake(PROTOCOL_TOKEN, AGENT, amount_stake, from_=USER)

    mint_erc20(PROTOCOL_TOKEN, STAKING.address, 10 * E18)

    user_balance_before = PROTOCOL_TOKEN.balanceOf(USER)
    rewards = PARTNER_CONTRACT.claimRewards(PROTOCOL_TOKEN, AGENT, from_=USER).return_value
    user_balance_after = PROTOCOL_TOKEN.balanceOf(USER)

    assert rewards == user_balance_after - user_balance_before

    user_balance_before = PROTOCOL_TOKEN.balanceOf(USER)
    rewards = PARTNER_CONTRACT.claimRewards(PROTOCOL_TOKEN, AGENT, from_=USER).return_value
    user_balance_after = PROTOCOL_TOKEN.balanceOf(USER)

    assert rewards == 0
    assert user_balance_after == user_balance_before

    pass

@chain.connect(fork=CHAIN_URL)
def test_slash():
    init()
    amount_stake = 100 * E18
    init_stake(100 * E18)

    PROTOCOL_TOKEN.approve(STAKING.address, amount_stake, from_=USER)
    PARTNER_CONTRACT.stake(PROTOCOL_TOKEN, AGENT, amount_stake, from_=USER)

    chain.mine(lambda x: x + (5*365*24*60*60))

    with must_revert(IStaking.StakeThresholdNotReached):
        PARTNER_CONTRACT.slashStaker(PROTOCOL_TOKEN, USER, AGENT, from_=default_chain.accounts[8])

    chain.mine(lambda x: x + (6*365*24*60*60))

    PARTNER_CONTRACT.slashStaker(PROTOCOL_TOKEN, USER, AGENT, from_=default_chain.accounts[8])

    with must_revert(IStaking.StakeNotFound):
        PARTNER_CONTRACT.unstakeAll(PROTOCOL_TOKEN, AGENT, from_=USER)

@chain.connect(fork=CHAIN_URL)
def test_slash_cannot_cover_fees():
    init()
    amount_stake = 100 * E18
    init_stake(100 * E18)

    PROTOCOL_TOKEN.approve(STAKING.address, amount_stake, from_=USER)
    PARTNER_CONTRACT.stake(PROTOCOL_TOKEN, AGENT, amount_stake, from_=USER)
    chain.mine(lambda x: x + (21*365*24*60*60))

    with must_revert(IStaking.CannotCoverFees):
        PARTNER_CONTRACT.slashStaker(PROTOCOL_TOKEN, USER, AGENT, from_=default_chain.accounts[8])


@chain.connect(fork=CHAIN_URL)
def test_move_stake():
    init()

    amount_stake = 100 * E18

    init_stake(100 * E18)

    PROTOCOL_TOKEN.approve(STAKING.address, amount_stake, from_=USER)
    PARTNER_CONTRACT.stake(PROTOCOL_TOKEN, AGENT, amount_stake, from_=USER)

    with must_revert(IFactory.PartnerNotAccepted):
        STAKING.moveStake(PARTNER_CONTRACT.address, AGENT, CallContext(user=USER, agent=AGENT, agentShare=get_valid_fees()), from_=USER)

    PARTNER_OWNER_NEW = default_chain.accounts[4]
    PARTNER_CONTRACT_NEW = deploy_partner(FACTORY, FACTORY_OWNER, PARTNER_OWNER_NEW, False)
    AGENT_NEW = default_chain.accounts[7]

    with must_revert(IPartner.AgentNotActive):
        PARTNER_CONTRACT_NEW.unstakeAll(PROTOCOL_TOKEN, AGENT, from_=USER)

    with must_revert(IPartner.AgentNotActive):
        PARTNER_CONTRACT_NEW.moveStake(PROTOCOL_TOKEN, AGENT, PARTNER_CONTRACT, AGENT, from_=USER)

    add_agent(PARTNER_CONTRACT_NEW, PARTNER_OWNER_NEW, AGENT_NEW, get_valid_fees())

    PROTOCOL_TOKEN.approve(STAKING.address, amount_stake, from_=USER)
    PARTNER_CONTRACT_NEW.moveStake(PROTOCOL_TOKEN, AGENT_NEW, PARTNER_CONTRACT, AGENT, from_=USER)

    with must_revert(IStaking.PartnerMismatch):
        PARTNER_CONTRACT.unstakeAll(PROTOCOL_TOKEN, AGENT, from_=USER)

    PARTNER_CONTRACT_NEW.unstakeAll(PROTOCOL_TOKEN, AGENT_NEW, from_=USER)

@chain.connect(fork=CHAIN_URL)
def test_pause():
    init()
    amount_stake = 100 * E18
    init_stake(100 * E18)

    with must_revert(IOwnable.SenderNotOwner):
        STAKING.pause(from_=USER)

    STAKING.pause(from_=ISSUER)

    with must_revert(Pausable.EnforcedPause()):
        PARTNER_CONTRACT.stake(PROTOCOL_TOKEN, AGENT, amount_stake, from_=USER)

    with must_revert(Pausable.EnforcedPause()):
        PARTNER_CONTRACT.unstake(PROTOCOL_TOKEN, AGENT, amount_stake, from_=USER)
    with must_revert(Pausable.EnforcedPause()):
        PARTNER_CONTRACT.unstakeAll(PROTOCOL_TOKEN, AGENT, from_=USER)

    with must_revert(Pausable.EnforcedPause()):
        PARTNER_CONTRACT.claimRewards(PROTOCOL_TOKEN, AGENT, from_=USER)

@chain.connect(fork=CHAIN_URL)
def test_fees():
    init()