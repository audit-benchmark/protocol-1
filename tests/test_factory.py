from wake.testing import *
from pytypes.src.contracts.factory.Factory import Factory

#from pytypes.node_modules.uniswap.v4core.src import PoolManager
#from pytypes.node_modules.uniswap.universalrouter.contracts import UniversalRouter
from pytypes.tests.mock.ERC20Mock import ERC20Mock
from pytypes.node_modules.openzeppelin.contracts.access.IAccessControl import IAccessControl
from pytypes.src.interfaces.factory.IRolesFactory import IRolesFactory
from pytypes.src.interfaces.factory.IFactory import IFactory
from pytypes.src.interfaces.partner.IPartner import IPartner
from pytypes.src.interfaces.common.structs import *

from tests.config import *
from tests.helpers import *

OWNER : Address

def init():
    global OWNER
    OWNER = default_chain.accounts[0]

@chain.connect(fork=CHAIN_URL)
# @on_revert(revert_handler)
def test_constructor():
    """Test factory deployment and initialization"""
    init()
    USER = default_chain.accounts[1]

    # Deploy dependencies
    fee_router = deploy_fee_router(OWNER)

    # Test zero address validation for each parameter
    with must_revert(Factory.ConstructorZeroAddress):
        Factory.deploy(OWNER, Address.ZERO, get_integration_addresses(), from_=OWNER)

    with must_revert(Factory.ConstructorZeroAddress):
        addresses = get_integration_addresses()
        addresses.poolMan = Address.ZERO
        Factory.deploy(OWNER, fee_router.address, addresses, from_=OWNER)

    with must_revert(Factory.ConstructorZeroAddress):
        addresses = get_integration_addresses()
        addresses.posMan = Address.ZERO
        Factory.deploy(OWNER, fee_router.address, addresses, from_=OWNER)

    with must_revert(Factory.ConstructorZeroAddress):
        addresses = get_integration_addresses()
        addresses.router = Address.ZERO
        Factory.deploy(OWNER, fee_router.address, addresses, from_=OWNER)

    with must_revert(Factory.ConstructorZeroAddress):
        addresses = get_integration_addresses()
        addresses.permit2 = Address.ZERO
        Factory.deploy(OWNER, fee_router.address, addresses, from_=OWNER)

    factory: Factory = Factory.deploy(OWNER, fee_router.address, get_integration_addresses(), from_=OWNER)

    assert factory.feeRouter() == fee_router.address
    assert factory.uniswapV4PositionManager() == UNI_V4_POSITION_MANAGER
    assert factory.uniswapRouter() == UNI_V4_UNIVERSAL_ROUTER
    assert factory.uniswapPermit2() == UNI_PERMIT_2
    assert factory.isFactoryOwner(OWNER)
    assert factory.hasRole(factory.ISSUER_CREATOR_ROLE(), OWNER)
    assert factory.hasRole(factory.PARTNER_CREATOR_ROLE(), OWNER)
    assert factory.hasRole(factory.PROTOCOL_ISSUER_ROLE(), OWNER)

@chain.connect(fork=CHAIN_URL)
def test_add_licensor():
    """Test adding licensor with proper role management"""
    init()
    factory = deploy_factory(OWNER)

    # Test that non-factory owner cannot add licensor
    with must_revert(IRolesFactory.OnlyFactoryOwner):
        add_licensor(factory, default_chain.accounts[1], from_ = default_chain.accounts[1])

    # Successfully add licensor with factory owner role
    licensor = add_licensor(factory, default_chain.accounts[1], from_ = OWNER)

    # Verify licensor has correct roles
    assert factory.hasRole(factory.ISSUER_CREATOR_ROLE(), licensor)
    assert factory.hasRole(factory.PARTNER_CREATOR_ROLE(), licensor)

    # Test revoking issuer creator role
    factory.revokeRole(factory.ISSUER_CREATOR_ROLE(), licensor, from_ = OWNER)
    assert factory.hasRole(factory.ISSUER_CREATOR_ROLE(), licensor) == False

@chain.connect(fork=CHAIN_URL)
def test_revoke_licensor():
    """Test revoking licensor roles individually"""
    init()
    factory = deploy_factory(OWNER)

    # Add a licensor to test revocation
    licensor = add_licensor(factory, default_chain.accounts[1], from_ = OWNER)

    # Revoke issuer creator role first
    factory.revokeRole(factory.ISSUER_CREATOR_ROLE(), licensor, from_ = OWNER)

    # Verify only issuer creator role was revoked
    assert factory.hasRole(factory.ISSUER_CREATOR_ROLE(), licensor) == False
    assert factory.hasRole(factory.PARTNER_CREATOR_ROLE(), licensor)

    # Revoke partner creator role
    factory.revokeRole(factory.PARTNER_CREATOR_ROLE(), licensor, from_ = OWNER)

    # Verify both roles are now revoked
    assert factory.hasRole(factory.ISSUER_CREATOR_ROLE(), licensor) == False
    assert factory.hasRole(factory.PARTNER_CREATOR_ROLE(), licensor) == False

@chain.connect(fork=CHAIN_URL)
def test_add_issuer():
    """Test adding issuers with different authorization levels"""
    init()
    factory = deploy_factory(OWNER)

    # Test that unauthorized account cannot add issuer
    with must_revert(IAccessControl.AccessControlUnauthorizedAccount):
        add_issuer(factory, default_chain.accounts[1], from_ = default_chain.accounts[2])

    # Factory owner can add issuer directly
    add_issuer(factory, default_chain.accounts[2], from_ = OWNER)
    assert factory.hasRole(factory.PROTOCOL_ISSUER_ROLE(), default_chain.accounts[2])

    # Licensor can also add issuers
    licensor = add_licensor(factory, default_chain.accounts[1], from_ = OWNER)
    add_issuer(factory, default_chain.accounts[3], from_ = licensor)
    assert factory.hasRole(factory.PROTOCOL_ISSUER_ROLE(), default_chain.accounts[3])

@chain.connect(fork=CHAIN_URL)
def test_revoke_issuer():
    """Test revoking issuer roles with proper authorization"""
    init()
    factory = deploy_factory(OWNER)

    # Set up test environment with licensors and issuers
    licensor1 = add_licensor(factory, default_chain.accounts[1], from_ = OWNER)
    licensor2 = add_licensor(factory, default_chain.accounts[2], from_ = OWNER)
    issuer1 = add_issuer(factory, default_chain.accounts[3], from_ = licensor1)
    issuer2 = add_issuer(factory, default_chain.accounts[3], from_ = licensor2)
    user = default_chain.accounts[4]

    # Test that regular user cannot revoke issuer
    with must_revert(IAccessControl.AccessControlUnauthorizedAccount):
        factory.revokeRole(factory.ISSUER_CREATOR_ROLE(), issuer1, from_ = user)

    # Test that licensor cannot revoke issuer added by different licensor
    with must_revert(IAccessControl.AccessControlUnauthorizedAccount):
        factory.revokeRole(factory.ISSUER_CREATOR_ROLE(), issuer1, from_ = licensor2)

    # Licensor can revoke issuer they added
    assert factory.hasRole(factory.PROTOCOL_ISSUER_ROLE(), issuer1)
    factory.removeProtocolIssuer(issuer1, from_ = licensor1)
    assert factory.hasRole(factory.PROTOCOL_ISSUER_ROLE(), issuer1) == False

    # Factory owner can revoke any issuer
    add_issuer(factory, issuer2, from_ = licensor2)
    assert factory.hasRole(factory.PROTOCOL_ISSUER_ROLE(), issuer2)
    factory.removeProtocolIssuer(issuer2, from_ = OWNER)
    assert factory.hasRole(factory.PROTOCOL_ISSUER_ROLE(), issuer2) == False

@chain.connect(fork=CHAIN_URL)
def test_add_partner():
    """Test partner proposal and acceptance workflow"""
    init()
    factory = deploy_factory(OWNER)
    licensor1 = add_licensor(factory, defau lt_chain.accounts[1], from_ = OWNER)
    licensor2 = add_licensor(factory, default_chain.accounts[2], from_ = OWNER)
    partner_compliant_owner = default_chain.accounts[5]
    partner_non_compliant_owner = default_chain.accounts[6]
    user = default_chain.accounts[3]

    # Test that non-licensor cannot propose partner
    with must_revert(IAccessControl.AccessControlUnauthorizedAccount):
        factory.proposePartner(partner_compliant_owner, get_valid_subject_metadata_jur(), get_valid_fees(), from_ = user)

    # Test input validation - invalid name
    with must_revert(IFactory.PartnerInvalidData):
        factory.proposePartner(partner_compliant_owner, SubjectMetadataJur(name = "", id = "TP", addr = "Test Partner Address", jurisdiction = "XX"), get_valid_fees(), from_ = licensor1)

    # Test input validation - invalid jurisdiction
    with must_revert(IFactory.PartnerInvalidData):
        factory.proposePartner(partner_compliant_owner, SubjectMetadataJur(name = "Test Partner", id = "TP", addr = "Test Partner Address", jurisdiction = "XXX"), get_valid_fees(), from_ = licensor1)

    # Successfully propose partners with valid data
    metadata = get_valid_subject_metadata_jur()
    fees = get_valid_fees()
    factory.proposePartner(partner_compliant_owner, metadata, fees, from_ = licensor1)
    factory.proposePartner(partner_non_compliant_owner, metadata, fees, from_ = licensor1)

    # Verify partner proposals are stored correctly
    proposal = factory.getPartnerProposal(partner_compliant_owner)
    assert factory.getPartnerProposal(partner_compliant_owner).licensor == licensor1._address
    assert factory.getPartnerProposal(partner_compliant_owner).metadata == metadata
    assert factory.getPartnerProposal(partner_compliant_owner).fees == fees

    assert proposal.fees == fees
    assert proposal.metadata == metadata
    assert proposal.licensor == licensor1._address
    assert proposal.owner == partner_compliant_owner._address

    # Partners accept their proposals (one compliant, one non-compliant)
    partner_compliant = IPartner(factory.acceptPartnership(True, factory.getPartnerProposal(partner_compliant_owner).lastModified, 1, from_ = partner_compliant_owner).return_value)
    partner_non_compliant = IPartner(factory.acceptPartnership(False, factory.getPartnerProposal(partner_non_compliant_owner).lastModified, 1, from_ = partner_non_compliant_owner).return_value)

    # Verify compliance flags are set correctly
    assert partner_compliant.compliance() == True
    assert partner_non_compliant.compliance() == False

    # Verify partner pact is created correctly
    assert factory.getPartnerPact(partner_compliant).licensor == licensor1._address
    assert partner_compliant.getMetadata() == metadata

    # Verify PartnerPact details
    pact = factory.getPartnerPact(partner_compliant)
    assert pact.metadata == metadata
    assert pact.terms.lastModified > 0
    assert pact.terms.accepted == True
    assert pact.terms.feeShare == fees
    assert pact.active == True
    assert pact.licensor == licensor1._address
    assert pact.owner == partner_compliant_owner._address

    # Test that partnership cannot be accepted again if not new proposal were made
    with must_revert(IFactory.PartnerNotProposed):
        factory.acceptPartnership(True, 0, 1, from_ = partner_compliant_owner)

    # Test that partner owner can be proposed again for a new contract
    factory.proposePartner(partner_compliant_owner, get_valid_subject_metadata_jur(), get_valid_fees(), from_ = licensor1)
    time_before = factory.getPartnerProposal(partner_compliant_owner).lastModified

    # Move timestamp and change the terms
    chain.mine(lambda x: x + 10)
    fees = Fees(0, 0, 0, 0)
    factory.proposePartner(partner_compliant_owner, get_valid_subject_metadata_jur(), fees, from_ = licensor1)

    # Test that if the partner accepted the terms before, it will fail because the terms were already modified
    with must_revert(IFactory.PartnerProposalModified):
        factory.acceptPartnership(False, time_before, 1, from_ = partner_compliant_owner)

    # Test that partner owner can be accepted again for a new contract (with new terms)
    factory.acceptPartnership(False, factory.getPartnerProposal(partner_compliant_owner).lastModified, 1, from_ = partner_compliant_owner)


@chain.connect(fork=CHAIN_URL)
def test_set_partner_active():
    """Test setting partner active/inactive status"""
    init()
    factory = deploy_factory(OWNER)
    licensor = add_licensor(factory, default_chain.accounts[1], from_ = OWNER)
    partner_owner = default_chain.accounts[2]
    user = default_chain.accounts[3]

    # Create a partner for testing
    factory.proposePartner(partner_owner, get_valid_subject_metadata_jur(), get_valid_fees(), from_ = licensor)
    partner = IPartner(factory.acceptPartnership(True, factory.getPartnerProposal(partner_owner).lastModified, 1, from_ = partner_owner).return_value)

    # Test that unauthorized user cannot change partner status
    with must_revert(IAccessControl.AccessControlUnauthorizedAccount):
        factory.setPartnerActive(partner, False, from_ = user)

    # Licensor can deactivate partner
    factory.setPartnerActive(partner, False, from_ = licensor)
    assert factory.getPartnerPact(partner).active == False

    # Licensor can reactivate partner
    factory.setPartnerActive(partner, True, from_ = licensor)
    assert factory.getPartnerPact(partner).active == True

@chain.connect(fork=CHAIN_URL)
def test_set_partner_terms():
    """Test updating partner fee terms"""
    init()
    factory = deploy_factory(OWNER)
    licensor = add_licensor(factory, default_chain.accounts[1], from_ = OWNER)
    partner_owner = default_chain.accounts[2]
    user = default_chain.accounts[3]

    # Create a partner for testing
    factory.proposePartner(partner_owner, get_valid_subject_metadata_jur(), get_valid_fees(), from_ = licensor)
    partner = IPartner(factory.acceptPartnership(True, factory.getPartnerProposal(partner_owner).lastModified, 1, from_ = partner_owner).return_value)

    # Test that unauthorized user cannot update terms
    with must_revert(IRolesFactory.OnlyFactoryOwner):
        factory.setPartnerTerms(partner, feeShare_= get_valid_fees(), from_ = user)

    # Factory owner can update partner terms
    fees = Fees(50, 50, 50, 50)
    factory.setPartnerTerms(partner, feeShare_= fees, from_ = OWNER)
    assert factory.getPartnerPact(partner).terms.feeShare == fees

@chain.connect(fork=CHAIN_URL)
def test_fix_partner_terms():
    """Test fixing partner terms to prevent future changes"""
    init()
    factory = deploy_factory(OWNER)
    licensor = add_licensor(factory, default_chain.accounts[1], from_ = OWNER)
    partner_owner = default_chain.accounts[2]
    user = default_chain.accounts[3]

    # Create a partner for testing
    factory.proposePartner(partner_owner, get_valid_subject_metadata_jur(), get_valid_fees(), from_ = licensor)
    partner = IPartner(factory.acceptPartnership(True, factory.getPartnerProposal(partner_owner).lastModified, 1, from_ = partner_owner).return_value)

    # Test that unauthorized user cannot fix terms
    with must_revert(IRolesFactory.OnlyFactoryOwner):
        factory.fixPartnerTerms(partner, from_ = user)

    # Update terms before fixing them
    factory.setPartnerTerms(partner, feeShare_= get_valid_fees(), from_ = OWNER)

    # Fix the terms (make them immutable)
    factory.fixPartnerTerms(partner, from_ = OWNER)
    assert factory.getPartnerPact(partner).fixedTerms == True

    # Test that terms cannot be fixed again
    with must_revert(IFactory.PartnerTermsFixed):
        factory.fixPartnerTerms(partner, from_ = OWNER)

    # Test that fixed terms cannot be updated
    with must_revert(IFactory.PartnerTermsFixed):
        factory.setPartnerTerms(partner, feeShare_= get_valid_fees(), from_ = OWNER)

@chain.connect(fork=CHAIN_URL)
def test_validate_partner():
    """Test partner validation functionality"""
    init()
    factory = deploy_factory(OWNER)
    licensor = add_licensor(factory, default_chain.accounts[1], from_ = OWNER)
    partner_owner = default_chain.accounts[2]
    user = default_chain.accounts[3]

    # Create partner proposal
    fees = Fees(1,2,3,4)
    factory.proposePartner(partner_owner, get_valid_subject_metadata_jur(), fees, from_ = licensor)

    # Test that non-accepted partner cannot be validated
    with must_revert(IFactory.PartnerNotAccepted):
        factory.validatePartner(partner_owner, from_ = user)

    # Accept partnership
    partner = IPartner(factory.acceptPartnership(True, factory.getPartnerProposal(partner_owner).lastModified, 1, from_ = partner_owner).return_value)

    # Validate active partner successfully
    fees_contract = factory.validatePartner(partner, from_ = user)
    assert fees_contract[0] == fees
    assert fees_contract[1] == partner_owner._address

    # Deactivate partner
    factory.setPartnerActive(partner, False, from_ = licensor)

    # Test that inactive partner cannot be validated
    with must_revert(IFactory.PartnerIsInactive):
        factory.validatePartner(partner, from_ = user)