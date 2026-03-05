// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Clones} from "@openzeppelin/contracts/proxy/Clones.sol";

import {DynamicSlot} from "../../src/contracts/common/DynamicSlot.sol";
import {Initializable} from "../../src/contracts/common/Initializable.sol";
import "../../src/interfaces/common/structs.sol";

contract SimpleImplementation is Initializable {

    function initialize() external proxyInitializer {}

    function getSelf() external view returns (address) {
        return DynamicSlot.getDynamic(AddressOf.Self);
    }

    function getOne() external view
        onlyProxy
        returns (uint256)
    {
        return 1;
    }
}


contract SimpleClonner {

    function clone(address implementation) external returns (address) {
        return Clones.clone(implementation);
    }
}
