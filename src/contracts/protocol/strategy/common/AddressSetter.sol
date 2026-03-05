// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {DynamicSlot}   from "../../../common/DynamicSlot.sol";
import {Initializable} from "../../../common/Initializable.sol";
import "../../../../interfaces/common/structs.sol";

/// @notice Ancestor for contracts that need to set dynamic addresses for the integration contracts
abstract contract AddressSetter is Initializable {

    using DynamicSlot for AddressOf;

    // ------------------------------ Initializer -----------------------------

    /// @notice Sets the dynamic addresses for the integration contracts
    /// @param addresses_  The addresses of the integration contracts
    function _initAddressSetter(IntegrationAddresses memory addresses_) internal {
        // Check all the addresses are not zero
        require(
            address(0) != addresses_.poolMan &&
            address(0) != addresses_.posMan &&
            address(0) != addresses_.router &&
            address(0) != addresses_.permit2,
            InitializeZeroAddress()
        );

        // Set the dynamic addresses
        AddressOf.IPoolManager.setDynamic(addresses_.poolMan);
        AddressOf.IPositionManager.setDynamic(addresses_.posMan);
        AddressOf.IUniversalRouter.setDynamic(addresses_.router);
        AddressOf.IPermit2.setDynamic(addresses_.permit2);
    }
}
