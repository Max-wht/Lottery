// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import {Test} from "../../lib/forge-std/src/Test.sol";
import {Raffle} from "../../src/Raffle.sol";
import {DeployRaffle} from "../../script/DeployRaffle.s.sol";
import {HelperConfig, CodeConstants} from "../../script/HelperConfig.s.sol";
import {console} from "../../lib/forge-std/src/console.sol";
import {Vm} from "../../lib/forge-std/src/Vm.sol";
import {VRFCoordinatorV2_5Mock} from "../../lib/chainlink-brownie-contracts/contracts/src/v0.8/vrf/mocks/VRFCoordinatorV2_5Mock.sol";

contract RaffleTest is Test, CodeConstants {
    event RaffleEnter(address indexed player);
    event WinnerPick(address indexed winner);

    Raffle public raffle;
    HelperConfig public helperConfig;

    uint256 entryFee;
    uint256 interval;
    address vrfCoordinator;
    bytes32 gasLane; //keyhash
    uint256 subscriptionId;
    uint32 gaslimit;

    address payable public PLAYER = payable(makeAddr("player"));
    uint256 public constant STARTING_PLAYER_BALANCE = 10 ether;

    modifier raffleEnter() {
        vm.prank(PLAYER);
        raffle.enterRaffle{value: entryFee}();
        vm.warp(block.timestamp + interval + 1);
        vm.roll(block.number + 1);
        _;
    }

    modifier skipFork() {
        if (block.chainid != LOCAL_CHAIN_ID) {
            return;
        } else {
            _;
        }
    }

    function setUp() public {
        DeployRaffle deployRaffle = new DeployRaffle();
        (raffle, helperConfig) = deployRaffle.deployRaffle();
        HelperConfig.NetworkConfig memory cfg = helperConfig.getConfig();
        entryFee = cfg.entryFee;
        interval = cfg.interval;
        vrfCoordinator = cfg.vrfCoordinator;
        gasLane = cfg.gasLane;
        subscriptionId = cfg.subscriptionId;
        gaslimit = cfg.gaslimit;
        // fund player for sending value in tests
        vm.deal(PLAYER, STARTING_PLAYER_BALANCE);
    }

    function testRaffleInitializesInOpenState() public view {
        assertEq(
            uint256(raffle.getRaffleState()),
            uint256(Raffle.RaffleState.OPEN)
        );
    }

    /*//////////////////////////////////////////////////////////////
                              ENTER RAFFLE
    //////////////////////////////////////////////////////////////*/
    function testRaffleRevertsWhenYouDontPayEnough() public {
        // Arrange
        vm.prank(PLAYER);
        // Act
        vm.expectRevert(Raffle.Raffle__NotEnoughEntryFee.selector);
        console.log("entryFee (gwei): %s", entryFee);
        raffle.enterRaffle{value: entryFee - 0.0001 ether}();
    }

    function testRaffleRecordsPlayerWhenTheyEnter() public {
        // Arrange
        vm.prank(PLAYER);
        // Act
        raffle.enterRaffle{value: entryFee}();
        address payable[] memory players = raffle.getPlayers();
        // Assert
        assertEq(players.length, 1);
        assertEq(players[0], address(PLAYER));
    }

    function testEnteringRaffleEmitsEvent() public {
        // Arrange
        vm.prank(PLAYER);
        // Act
        vm.expectEmit(true, false, false, false, address(raffle));
        emit RaffleEnter(PLAYER);
        // Act
        raffle.enterRaffle{value: entryFee}();
    }

    function testDoesNotAllowEnteringWhileRaffleIsCalculating() public {
        // Arrange
        vm.prank(PLAYER);
        raffle.enterRaffle{value: entryFee}();
        vm.warp(block.timestamp + interval + 1);
        vm.roll(block.number + 1);
        raffle.performUpkeep("");
        // Act
        vm.expectRevert(Raffle.Raffle__RaffleNotOpen.selector);
        vm.prank(PLAYER);
        raffle.enterRaffle{value: entryFee}();
        // Assert
    }

    /*//////////////////////////////////////////////////////////////
                              CHECKUP KEEP
    //////////////////////////////////////////////////////////////*/
    function testCheckupKeepReturnsFalseIfItHasNoBalance() public {
        // Arrange
        vm.warp(block.timestamp + interval + 1);
        vm.roll(block.number + 1);
        // Act
        (bool upkeepNeeded, ) = raffle.checkUpkeep("");
        //Assert
        assertEq(upkeepNeeded, false);
    }

    function testCheckupKeepReturnsFalseIfRaffleIsNotOpen() public {
        // Arrange
        vm.prank(PLAYER);
        raffle.enterRaffle{value: entryFee}();
        vm.warp(block.timestamp + interval + 1);
        vm.roll(block.number + 1);
        raffle.performUpkeep("");
        // Act
        (bool upkeepNeeded, ) = raffle.checkUpkeep("");
        // Assert
        assertEq(upkeepNeeded, false);
    }

    /*//////////////////////////////////////////////////////////////
                             PICKUP WINNER
    //////////////////////////////////////////////////////////////*/
    function testPickWinnerCanOnlyRunWhenCheckUpKeepIsTrue() public {
        // Arrange
        vm.prank(PLAYER);
        raffle.enterRaffle{value: entryFee}();
        vm.warp(block.timestamp + interval + 1);
        vm.roll(block.number + 1);
        // Act & Assert
        raffle.performUpkeep("");
    }

    function testPickWinnerRevertIfCheckUpKeepIsFalse() public {
        // Arrange
        uint256 currentBalance = 0;
        uint256 numPlayers = 0;
        Raffle.RaffleState rState = raffle.getRaffleState();
        vm.prank(PLAYER);
        raffle.enterRaffle{value: entryFee}();
        currentBalance = currentBalance + entryFee;
        numPlayers = 1;
        // Act & Assert
        vm.expectRevert(
            abi.encodeWithSelector(
                Raffle.Raffle__RaffleNotReady.selector,
                currentBalance,
                numPlayers,
                rState
            )
        );
        raffle.performUpkeep("");
    }

    function testPickWinnerEmitsRequestRaffleWinnerEvent() public raffleEnter {
        // Arrange

        // Act
        vm.recordLogs();
        raffle.performUpkeep("");
        Vm.Log[] memory entries = vm.getRecordedLogs();
        console.logBytes32(entries[1].topics[1]);
        bytes32 requestId = entries[1].topics[1];

        // Assert
        Raffle.RaffleState rState = raffle.getRaffleState();
        assert(uint256(requestId) > 0);
        assert(uint256(rState) == 1);
    }

    /*//////////////////////////////////////////////////////////////
                          FULLFILLRANDOMWORDS
    //////////////////////////////////////////////////////////////*/
    function testFullfillRandomWordOnlyBeCalledBeforPickWinner(
        uint256 randomRequestId // fuzz test
    ) public raffleEnter skipFork {
        // Arrage / Act
        vm.expectRevert(VRFCoordinatorV2_5Mock.InvalidRequest.selector);
        VRFCoordinatorV2_5Mock(vrfCoordinator).fulfillRandomWords(
            randomRequestId,
            address(raffle)
        );
    }

    function testFullfillRandomWordPickWinnerResetAndSendMoney()
        public
        raffleEnter
        skipFork
    {
        // Arrange
        uint256 additionalEntrans = 3; // 4 total
        uint256 startingIndex = 1;
        for (
            uint256 i = startingIndex;
            i < startingIndex + additionalEntrans;
            i++
        ) {
            address newPlayer = address(
                makeAddr(string(abi.encodePacked("player", i)))
            );
            vm.prank(newPlayer);
            vm.deal(newPlayer, 1 ether);
            raffle.enterRaffle{value: entryFee}();
        }

        uint256 startingTime = raffle.getLastTime();

        // Act
        vm.recordLogs();
        raffle.performUpkeep("");
        Vm.Log[] memory entries = vm.getRecordedLogs();
        bytes32 requestId = entries[1].topics[1];
        VRFCoordinatorV2_5Mock(vrfCoordinator).fulfillRandomWords(
            uint256(requestId),
            address(raffle)
        );

        // Assert
        address winner = raffle.getRecentWinner();
        Raffle.RaffleState rState = raffle.getRaffleState();
        uint256 winnerBalance = winner.balance;
        uint256 endingTime = raffle.getLastTime();
        uint256 prize = (entryFee * additionalEntrans) + entryFee;

        assert(winner != address(0)); // 获胜者应该被选出
        assert((uint256)(rState) == 0); // 状态应该重置为 OPEN
        assert(winnerBalance > 0); // 获胜者应该收到奖金
        assert(endingTime > startingTime);
        assert(raffle.getPlayers().length == 0); // 玩家数组应该被重置
    }
}
