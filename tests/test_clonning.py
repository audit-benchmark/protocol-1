from wake.testing import *
from pytypes.tests.mock.SimpleClonner import SimpleClonner, SimpleImplementation

def revert_handler(e: TransactionRevertedError):
    if e.tx is not None:
        print(e.tx.call_trace)

# Initializable constants
_NOT_INITIALIZED = Address(0)
_INITIALIZED_BY_CONSTRUCTOR = Address(1)
_INITIALIZED_BY_INITIALIZER = Address(2)

@chain.connect()
@on_revert(revert_handler)
def test_initializable():

    simple_impl = SimpleImplementation.deploy()
    simple_clonner = SimpleClonner.deploy()
    simple_clone = SimpleImplementation(simple_clonner.clone(simple_impl.address).return_value, chain)

    assert simple_impl.getSelf() == _INITIALIZED_BY_CONSTRUCTOR
    assert simple_clone.getSelf() == _NOT_INITIALIZED

    with must_revert(SimpleImplementation.NotProxy):
        simple_impl.getOne()

    with must_revert(SimpleImplementation.NotInitialized):
        simple_clone.getOne()

    simple_clone.initialize()

    with must_revert(SimpleImplementation.AlreadyInitialized):
        simple_clone.initialize()

    assert simple_clone.getOne() == 1
    assert simple_clone.getSelf() == _INITIALIZED_BY_INITIALIZER
