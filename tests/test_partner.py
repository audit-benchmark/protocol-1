from wake.testing import *
from pytypes.src.contracts.factory.Factory import Factory
from tests.config import *
from tests.helpers import *
from pytypes.src.interfaces.partner.IPartner import IPartner
from pytypes.src.interfaces.common.IFactoryChild import IFactoryChild

OWNER : Address
FACTORY : Factory

def init():
    """Initialize test environment with owner and factory"""
    global OWNER
    global FACTORY
    OWNER = default_chain.accounts[0]
    FACTORY = deploy_factory(OWNER)

def deploy_compliant_partner(owner : Address) -> IPartner:
    """Deploy a compliant partner for testing purposes"""
    FACTORY.proposePartner(partnerOwner_=owner, metadata_=get_valid_subject_metadata_jur(), feeShare_=get_valid_fees(), from_=OWNER)
    partner = IPartner(FACTORY.acceptPartnership(True, FACTORY.getPartnerProposal(owner).lastModified, 1, from_=owner).return_value)
    return partner

def deploy_non_compliant_partner(owner : Address) -> IPartner:
    """Deploy a non-compliant partner for testing purposes"""
    FACTORY.proposePartner(partnerOwner_=owner, metadata_=get_valid_subject_metadata_jur(), feeShare_=get_valid_fees(), from_=OWNER)
    partner = IPartner(FACTORY.acceptPartnership(False, FACTORY.getPartnerProposal(owner).lastModified, 1, from_=owner).return_value)
    return partner

@chain.connect(fork=CHAIN_URL)
def test_constructor():
    """Test partner deployment and basic properties"""
    init()

    # Deploy compliant partner and verify properties
    compliant_partner = deploy_compliant_partner(default_chain.accounts[1])
    assert compliant_partner.getMetadata() == get_valid_subject_metadata_jur()
    assert compliant_partner.compliance() == True

    # Deploy non-compliant partner and verify properties
    non_compliant_partner = deploy_non_compliant_partner(default_chain.accounts[2])
    assert non_compliant_partner.getMetadata() == get_valid_subject_metadata_jur()
    assert non_compliant_partner.compliance() == False

@chain.connect(fork=CHAIN_URL)
def test_propose_agent():
    """Test agent proposal workflow and validation"""
    init()
    partner_owner = default_chain.accounts[1]
    agent = default_chain.accounts[2]
    user = default_chain.accounts[3]
    compliant_partner = deploy_compliant_partner(partner_owner)

    # Prepare test data
    fees = get_valid_fees()
    metadata = get_valid_subject_metadata()

    # Test that non-owner cannot propose agent
    with must_revert(IFactoryChild.SenderNotOwner):
        compliant_partner.proposeAgent(agent, metadata, fees, from_=user)

    # Successfully propose agent as partner owner
    compliant_partner.proposeAgent(agent, metadata, fees, from_=partner_owner)

    # Test that non-proposed agent cannot accept
    with must_revert(IPartner.AgentNotProposed):
        compliant_partner.acceptAgent(from_= user)

    # Test that agent cannot be proposed twice
    with must_revert(IPartner.AgentAlreadyExists):
        compliant_partner.proposeAgent(agent, metadata, fees, from_=partner_owner)

    # Verify agent pact is created correctly with proper default values
    pact_contract = compliant_partner.getAgentPact(agent)
    assert pact_contract.terms.feeShare == fees
    assert pact_contract.terms.lastModified == default_chain.blocks[-1].timestamp
    assert pact_contract.fixedTerms == False
    assert pact_contract.active == False
    assert pact_contract.terms.accepted == False

@chain.connect(fork=CHAIN_URL)
def test_accept_agent():
    """Test agent acceptance workflow"""
    init()
    partner_owner = default_chain.accounts[1]
    agent = default_chain.accounts[2]
    user = default_chain.accounts[3]

    # Set up partner and agent proposal
    partner = deploy_compliant_partner(partner_owner)
    partner.proposeAgent(agent, get_valid_subject_metadata(), get_valid_fees(), from_=partner_owner)

    # Test that non-proposed agent cannot accept
    with must_revert(IPartner.AgentNotProposed):
        partner.acceptAgent(from_= user)

    # Agent successfully accepts proposal
    partner.acceptAgent(from_= agent)

    # Test that agent cannot accept twice
    with must_revert(IPartner.AgentAlreadyExists):
        partner.acceptAgent(from_= agent)

@chain.connect(fork=CHAIN_URL)
def test_set_agent_active():
    """Test setting agent active/inactive status"""
    init()
    partner_owner = default_chain.accounts[1]
    agent = default_chain.accounts[2]
    user = default_chain.accounts[3]

    # Set up partner with accepted agent
    partner = deploy_compliant_partner(partner_owner)
    partner.proposeAgent(agent, get_valid_subject_metadata(), get_valid_fees(), from_=partner_owner)
    partner.acceptAgent(from_= agent)

    # Test that non-owner cannot change agent status
    with must_revert(IFactoryChild.SenderNotOwner):
        partner.setAgentActive(agent, True, from_=user)

    # Partner owner can deactivate agent
    partner.setAgentActive(agent, False, from_=partner_owner)
    assert partner.getAgentPact(agent).active == False

    # Partner owner can reactivate agent
    partner.setAgentActive(agent, True, from_=partner_owner)
    assert partner.getAgentPact(agent).active == True

@chain.connect(fork=CHAIN_URL)
def test_set_agent_terms():
    """Test updating agent fee terms"""
    init()
    partner_owner = default_chain.accounts[1]
    agent = default_chain.accounts[2]
    user = default_chain.accounts[3]

    # Set up partner with accepted agent
    partner = deploy_compliant_partner(partner_owner)
    partner.proposeAgent(agent, get_valid_subject_metadata(), get_valid_fees(), from_=partner_owner)
    partner.acceptAgent(from_= agent)

    # Test that non-owner cannot update agent terms
    with must_revert(IFactoryChild.SenderNotOwner):
        partner.setAgentTerms(agent, get_valid_fees(), from_=user)


    # Partner owner can update agent terms
    fees = Fees(10,20,30,40)
    partner.setAgentTerms(agent, fees, from_=partner_owner)
    assert partner.getAgentPact(agent).terms.feeShare == fees

@chain.connect(fork=CHAIN_URL)
def test_fix_agent_terms():
    """Test fixing agent terms to prevent future changes"""
    init()
    partner_owner = default_chain.accounts[1]
    agent = default_chain.accounts[2]
    user = default_chain.accounts[3]

    # Set up partner with accepted agent
    partner = deploy_compliant_partner(partner_owner)
    partner.proposeAgent(agent, get_valid_subject_metadata(), get_valid_fees(), from_=partner_owner)
    partner.acceptAgent(from_= agent)

    # Test that non-owner cannot fix agent terms
    with must_revert(IFactoryChild.SenderNotOwner):
        partner.fixAgentTerms(agent, from_=user)

    # Test that non-existent agent terms cannot be fixed
    with must_revert(IPartner.AgentNotExists):
        partner.fixAgentTerms(user, from_=partner_owner)


    # Update and then fix agent terms
    partner.setAgentTerms(agent, get_valid_fees(), from_=partner_owner)
    partner.fixAgentTerms(agent, from_=partner_owner)

    # Verify terms are now fixed
    assert partner.getAgentPact(agent).fixedTerms == True

    # Test that fixed terms cannot be updated
    with must_revert(IPartner.AgentTermsFixed):
        partner.setAgentTerms(agent, get_valid_fees(), from_=partner_owner)

@chain.connect(fork=CHAIN_URL)
def test_compliant_whitelist():
    """Test whitelist functionality for compliant partners"""
    init()
    partner_owner = default_chain.accounts[1]
    user = default_chain.accounts[2]
    protocol_token = default_chain.accounts[3]
    io_token = default_chain.accounts[4]

    # Deploy compliant partner (uses whitelist - default deny)
    partner = deploy_compliant_partner(partner_owner)

    # Verify default state - all entities are denied by default
    assert partner.isUserAllowed(user) == False
    assert partner.isProtocolTokenAllowed(protocol_token) == False
    assert partner.isIOTokenAllowed(io_token) == False

    # Test that non-owner cannot modify whitelist
    with must_revert(IPartner.SenderNotOwner):
        partner.allowUser(user, True, from_=user)
    with must_revert(IPartner.SenderNotOwner):
        partner.allowProtocolToken(protocol_token, True, from_=user)
    with must_revert(IPartner.SenderNotOwner):
        partner.allowIOToken(io_token, True, from_=user)

    # Partner owner can add entities to whitelist
    partner.allowUser(user, True, from_=partner_owner)
    partner.allowProtocolToken(protocol_token, True, from_=partner_owner)
    partner.allowIOToken(io_token, True, from_=partner_owner)


    # Verify entities are now whitelisted
    assert partner.isUserAllowed(user) == True
    assert partner.isProtocolTokenAllowed(protocol_token) == True
    assert partner.isIOTokenAllowed(io_token) == True

@chain.connect(fork=CHAIN_URL)
def test_non_compliant_blacklist():
    """Test blacklist functionality for non-compliant partners"""
    init()
    partner_owner = default_chain.accounts[1]
    user = default_chain.accounts[2]
    protocol_token = default_chain.accounts[3]
    io_token = default_chain.accounts[4]

    # Deploy non-compliant partner (uses blacklist - default allow)
    partner = deploy_non_compliant_partner(partner_owner)

    # Verify default state - all entities are allowed by default
    assert partner.isUserAllowed(user) == True
    assert partner.isProtocolTokenAllowed(protocol_token) == True
    assert partner.isIOTokenAllowed(io_token) == True

    # Test that non-owner cannot modify blacklist
    with must_revert(IPartner.SenderNotOwner):
        partner.allowUser(user, False, from_=user)
    with must_revert(IPartner.SenderNotOwner):
        partner.allowProtocolToken(protocol_token, False, from_=user)
    with must_revert(IPartner.SenderNotOwner):
        partner.allowIOToken(io_token, False, from_=user)

    # Partner owner can add entities to blacklist (set to false)
    partner.allowUser(user, False, from_=partner_owner)
    partner.allowProtocolToken(protocol_token, False, from_=partner_owner)
    partner.allowIOToken(io_token, False, from_=partner_owner)

    # Verify entities are now blacklisted
    assert partner.isUserAllowed(user) == False
    assert partner.isProtocolTokenAllowed(protocol_token) == False
    assert partner.isIOTokenAllowed(io_token) == False
