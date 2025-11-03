// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import {Test} from "../../lib/forge-std/src/Test.sol";
import {HelperConfig, CodeConstants} from "../../script/HelperConfig.s.sol";

contract InteractionTest is Test, CodeConstants {
    HelperConfig public helperConfig;

    function setUp() public {
        helperConfig = new HelperConfig();
    }
}
