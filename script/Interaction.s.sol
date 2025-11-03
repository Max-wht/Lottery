// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import {Script, console} from "../lib/forge-std/src/Script.sol";
import {HelperConfig, CodeConstants} from "./HelperConfig.s.sol";
import {VRFCoordinatorV2_5Mock} from "lib/chainlink-brownie-contracts/contracts/src/v0.8/vrf/mocks/VRFCoordinatorV2_5Mock.sol";
import {LinkToken} from "../test/mocks/LinkToken.sol";
import {DevOpsTools} from "../lib/foundry-devops/src/DevOpsTools.sol";

/*//////////////////////////////////////////////////////////////
                        CREATE VRF SUBSCRIPTION
    //////////////////////////////////////////////////////////////*/
contract CreateSubscription is Script {
    function create() public returns (uint256, address) {
        HelperConfig helperConfig = new HelperConfig();
        address vrfCoordinator = helperConfig.getConfig().vrfCoordinator;
        address account = helperConfig.getConfig().account;
        // create subscription
        (uint256 subId, ) = createSubscriptionLocal(vrfCoordinator, account);
        return (subId, vrfCoordinator);
    }

    //@dev:create subscription using vrfCoordinator address
    function createSubscriptionLocal(
        address vrfCoordinator,
        address account
    ) public returns (uint256, address) {
        console.log(
            "Creating subscription using vrfCoordinator:",
            vrfCoordinator
        );
        vm.startBroadcast(account);
        uint256 subId = VRFCoordinatorV2_5Mock(vrfCoordinator)
            .createSubscription();
        vm.stopBroadcast();
        console.log("Subscription created with ID:", subId);
        return (subId, vrfCoordinator);
    }

    function run() public {
        create();
    }
}

/*//////////////////////////////////////////////////////////////
                         FUND VRF SUBSCRIPTION
    //////////////////////////////////////////////////////////////*/
contract FundSubscription is Script, CodeConstants {
    uint256 public constant FUND_AMOUNT = 10 ether;
    function fund() public {
        HelperConfig helperConfig = new HelperConfig();
        address vrfCoordinator = helperConfig.getConfig().vrfCoordinator;
        uint256 subId = helperConfig.getConfig().subscriptionId;
        address linkToken = helperConfig.getConfig().linkToken;
        address account = helperConfig.getConfig().account;
        fundSubscriptionLocal(vrfCoordinator, subId, linkToken, account);
    }

    //@dev:fund subscription using vrfCoordinator address, subId and linkToken address
    function fundSubscriptionLocal(
        address vrfCoordinator,
        uint256 subId,
        address linkToken,
        address account
    ) public {
        console.log("Funding subscription:", vrfCoordinator);
        console.log("SubId:", subId);
        console.log("LinkToken:", linkToken);

        if (block.chainid == LOCAL_CHAIN_ID) {
            vm.broadcast(account);
            VRFCoordinatorV2_5Mock(vrfCoordinator).fundSubscription(
                subId,
                FUND_AMOUNT
            );
        } else {
            vm.broadcast(account);
            LinkToken(linkToken).transferAndCall(
                vrfCoordinator,
                FUND_AMOUNT,
                abi.encode(subId)
            );
        }
    }
    function run() public {
        fund();
    }
}

/*//////////////////////////////////////////////////////////////
                      ADD CONSUMER TO SUBSCRIPTION
    //////////////////////////////////////////////////////////////*/
contract AddConsumer is Script {
    function add(address contractToAddVrf) public {
        HelperConfig helperConfig = new HelperConfig();
        uint256 subId = helperConfig.getConfig().subscriptionId;
        address vrfCoordinator = helperConfig.getConfig().vrfCoordinator;
        address account = helperConfig.getConfig().account;
        addConsumerLocal(contractToAddVrf, vrfCoordinator, subId, account);
    }
    function addConsumerLocal(
        address contractToAddVrf,
        address vrfCoordinator,
        uint256 subId,
        address account
    ) public {
        console.log("Adding consumer to:", contractToAddVrf);
        console.log("VRF Coordinator:", vrfCoordinator);
        console.log("SubId:", subId);
        vm.startBroadcast(account);
        VRFCoordinatorV2_5Mock(vrfCoordinator).addConsumer(
            subId,
            contractToAddVrf
        );
        vm.stopBroadcast();
    }

    function run() external {
        address mostRecentRaffle = DevOpsTools.get_most_recent_deployment(
            "Raffle",
            block.chainid
        );
        add(mostRecentRaffle);
    }
}
