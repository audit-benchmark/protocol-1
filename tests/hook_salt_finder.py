import json
from pathlib import Path
from typing import Callable

from wake.testing import *
from wake.development.core import Contract
from pytypes.tests.mock.HookMinterContract import HookMinterContract

# Cache file path
CACHE_FILE = Path(__file__).parent / "__pycache__" / ".hook_salt_cache.json"

def _get_cache_key(deployer: Address, creation_code: str, flags_value: int, deployment_args: bytes) -> str:
    """Create a unique cache key from the input parameters using SHA256 hash"""
    return keccak256(abi.encode_packed(deployer, creation_code, flags_value, deployment_args)).hex()

def get_hook_salt(deployer: Address, hook_contract: Contract, flags: Callable[[HookMinterContract], uint160], deployment_args: bytes) -> tuple[Address, bytes]:
    # Initialize hook miner to get flags value
    hook_miner = HookMinterContract.deploy()
    flags_value = flags(hook_miner)
    creation_code = hook_contract._creation_code

    # Create cache key from parameters
    cache_key = _get_cache_key(deployer, creation_code, flags_value, deployment_args)

    # Try to load from cache
    if CACHE_FILE.exists():
        try:
            with open(CACHE_FILE, 'r') as f:
                cache = json.load(f)
                if cache_key in cache:
                    cached_result = cache[cache_key]
                    address = Address(cached_result["address"])
                    salt = bytes.fromhex(cached_result["salt"])
                    return address, salt
        except (json.JSONDecodeError, KeyError, TypeError):
            # If cache is corrupted, remove it
            if CACHE_FILE.exists():
                CACHE_FILE.unlink()

    # If not in cache or cache failed, compute the result
    address, salt = hook_miner.find(deployer, flags_value, bytes.fromhex(creation_code), deployment_args, gas_limit=10_000_000_000)

    # Save to cache
    cache_data = {
        cache_key: {
            "address": str(address),
            "salt": salt.hex()
        }
    }

    # Create or update cache file
    try:
        if CACHE_FILE.exists():
            with open(CACHE_FILE, 'r') as f:
                existing_cache = json.load(f)
                cache_data.update(existing_cache)

        with open(CACHE_FILE, 'w') as f:
            json.dump(cache_data, f, indent=2)
    except (IOError, json.JSONDecodeError):
        # If saving cache fails, just continue without caching
        print(f"Failed to save cache: {IOError}")

    return address, salt
