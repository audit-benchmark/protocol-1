// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {HookMiner} from "@uniswap/v4-periphery/src/utils/HookMiner.sol";

/// @notice Contract for minting hook addresses
contract HookMinterContract {

    // mask to slice out the bottom 14 bit of the address
    uint160 constant FLAG_MASK = Hooks.ALL_HOOK_MASK; // 0000 ... 0000 0011 1111 1111 1111

    function find(address deployer, uint160 flags, bytes memory creationCode, bytes memory constructorArgs)
        public
        view
        returns (address, bytes32)
    {
        return HookMiner.find(deployer, flags, creationCode, constructorArgs);
    }

    function testAddress(address hookAddress, uint160 flags) public view returns (bool) {
        // if the hook's bottom 14 bits match the desired flags AND the address does not have bytecode, we found a match
        if (uint160(hookAddress) & FLAG_MASK == flags && hookAddress.code.length == 0) {
            return true;
        }
        return false;
    }

    function computeAddressHash(address deployer, uint256 salt, bytes32 keccak256creationCodeWithArgs)
        public
        pure
        returns (address hookAddress)
    {
        return address(
            uint160(uint256(keccak256(abi.encodePacked(bytes1(0xFF), deployer, salt, keccak256creationCodeWithArgs))))
        );
    }

    function ALL_HOOK_MASK() public pure
        returns (uint160) { return Hooks.ALL_HOOK_MASK; }

    function BEFORE_INITIALIZE_FLAG() public pure
        returns (uint160) { return Hooks.BEFORE_INITIALIZE_FLAG; }

    function AFTER_INITIALIZE_FLAG() public pure
        returns (uint160) { return Hooks.AFTER_INITIALIZE_FLAG; }

    function BEFORE_ADD_LIQUIDITY_FLAG() public pure
        returns (uint160) { return Hooks.BEFORE_ADD_LIQUIDITY_FLAG; }

    function AFTER_ADD_LIQUIDITY_FLAG() public pure
        returns (uint160) { return Hooks.AFTER_ADD_LIQUIDITY_FLAG; }

    function BEFORE_REMOVE_LIQUIDITY_FLAG() public pure
        returns (uint160) { return Hooks.BEFORE_REMOVE_LIQUIDITY_FLAG; }

    function AFTER_REMOVE_LIQUIDITY_FLAG() public pure
        returns (uint160) { return Hooks.AFTER_REMOVE_LIQUIDITY_FLAG; }

    function BEFORE_SWAP_FLAG() public pure
        returns (uint160) { return Hooks.BEFORE_SWAP_FLAG; }

    function AFTER_SWAP_FLAG() public pure
        returns (uint160) { return Hooks.AFTER_SWAP_FLAG; }

    function BEFORE_DONATE_FLAG() public pure
        returns (uint160) { return Hooks.BEFORE_DONATE_FLAG; }

    function AFTER_DONATE_FLAG() public pure
        returns (uint160) { return Hooks.AFTER_DONATE_FLAG; }

    function BEFORE_SWAP_RETURNS_DELTA_FLAG() public pure
        returns (uint160) { return Hooks.BEFORE_SWAP_RETURNS_DELTA_FLAG; }

    function AFTER_SWAP_RETURNS_DELTA_FLAG() public pure
        returns (uint160) { return Hooks.AFTER_SWAP_RETURNS_DELTA_FLAG; }

    function AFTER_ADD_LIQUIDITY_RETURNS_DELTA_FLAG() public pure
        returns (uint160) { return Hooks.AFTER_ADD_LIQUIDITY_RETURNS_DELTA_FLAG; }

    function AFTER_REMOVE_LIQUIDITY_RETURNS_DELTA_FLAG() public pure
        returns (uint160) { return Hooks.AFTER_REMOVE_LIQUIDITY_RETURNS_DELTA_FLAG; }
}
