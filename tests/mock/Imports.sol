pragma solidity ^0.8.20;

import {UniversalRouter} from "@uniswap/universal-router/contracts/UniversalRouter.sol";
import {PoolManager} from "@uniswap/v4-core/src/PoolManager.sol";
import {Permit2} from "@uniswap/permit2/src/Permit2.sol";

contract Imports {
    Permit2 public permit2;
    UniversalRouter public router;
    PoolManager public poolManager;
}