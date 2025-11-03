// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {VRFConsumerBaseV2Plus} from "lib/chainlink-brownie-contracts/contracts/src/v0.8/vrf/dev/VRFConsumerBaseV2Plus.sol";
import {VRFV2PlusClient} from "lib/chainlink-brownie-contracts/contracts/src/v0.8/vrf/dev/libraries/VRFV2PlusClient.sol";
import {AutomationCompatibleInterface} from "lib/chainlink-brownie-contracts/contracts/src/v0.8/automation/interfaces/AutomationCompatibleInterface.sol";
/**
 * @title Raffle
 * @author Max
 * @notice simple raffle demo
 * @dev impl ChainLink vrf
 */

contract Raffle is VRFConsumerBaseV2Plus, AutomationCompatibleInterface {
    error Raffle__NotEnoughEntryFee();
    error Raffle__RaffleNotReady();
    error Raffle__RaffleNotOpen();
    error Raffle__TransferFailed();
    enum RaffleState {
        OPEN,
        CALCULATING
    }

    uint16 private constant REQUEST_CONFIRMATIONS = 3;
    uint32 private constant NUM_WORDS = 1;
    uint256 private immutable I_ENTRYFEE;
    // @dev : The duration of the lottery in seconds
    uint256 private immutable I_INTERVAL;
    bytes32 private immutable I_KEYHASH;
    uint256 private immutable I_SUBSCRIPTION_ID;
    uint32 private immutable I_GASLIMIT;
    uint256 private lastTime;
    address payable[] private players;
    address private recentWinner;
    RaffleState private raffleState;

    event RaffleEnter(address indexed player);
    event WinnerPick(address indexed winner);
    event RequestedRaffleWinner(uint256 indexed requestId);

    constructor(
        uint256 _entryFee,
        uint256 _interval,
        address _vrfCoordinator,
        bytes32 _gasLane, //keyhash
        uint256 _subscriptionId,
        uint32 _gaslimit
    ) VRFConsumerBaseV2Plus(_vrfCoordinator) {
        I_ENTRYFEE = _entryFee;
        I_INTERVAL = _interval;
        lastTime = block.timestamp;
        I_KEYHASH = _gasLane;
        I_SUBSCRIPTION_ID = _subscriptionId;
        I_GASLIMIT = _gaslimit;
        raffleState = RaffleState.OPEN;
    }

    function enterRaffle() external payable {
        if (msg.value < I_ENTRYFEE) {
            revert Raffle__NotEnoughEntryFee();
        }
        if (raffleState != RaffleState.OPEN) {
            revert Raffle__RaffleNotOpen();
        }
        players.push(payable(msg.sender));
        emit RaffleEnter(msg.sender);
    }

    // When should the winner be picked?
    /**
     * @dev : check if the raffle is ready to be picked
     * @return upkeepNeeded : true if the raffle is ready to be picked, false otherwise
     */
    function checkUpkeep(
        bytes memory /* checkData */
    )
        public
        view
        override
        returns (bool upkeepNeeded, bytes memory /* performData */)
    {
        bool timeHasPass = block.timestamp > (lastTime + I_INTERVAL);
        bool isOpen = raffleState == RaffleState.OPEN;
        bool hasBalance = address(this).balance > 0;
        bool hasPlayers = players.length > 0;
        upkeepNeeded = timeHasPass && isOpen && hasBalance && hasPlayers;
        return (upkeepNeeded, "");
    }

    // @dev : Pick a winner from the players array
    // 1. Get a random number
    // 2. Use random number to pick a player
    // 3. Be automatically called
    function performUpkeep(bytes memory /* performData */) external override {
        (bool upkeepNeeded, ) = checkUpkeep(bytes(""));
        if (!upkeepNeeded) {
            revert Raffle__RaffleNotReady();
        }

        raffleState = RaffleState.CALCULATING;
        // Get our random number 2.5
        // 1. Request RNG
        // 2. Get RNG
        VRFV2PlusClient.RandomWordsRequest memory request = VRFV2PlusClient
            .RandomWordsRequest({
                keyHash: I_KEYHASH,
                subId: I_SUBSCRIPTION_ID,
                requestConfirmations: REQUEST_CONFIRMATIONS,
                callbackGasLimit: I_GASLIMIT,
                numWords: NUM_WORDS,
                extraArgs: VRFV2PlusClient._argsToBytes(
                    VRFV2PlusClient.ExtraArgsV1({nativePayment: false})
                )
            });
        uint256 requestId = s_vrfCoordinator.requestRandomWords(request);
        emit RequestedRaffleWinner(requestId);
    }

    function fulfillRandomWords(
        uint256 /* requestId */,
        uint256[] calldata randomWords
    ) internal override {
        uint256 indexOfWinner = randomWords[0] % players.length;
        address payable winner = players[indexOfWinner];
        recentWinner = winner;
        players = new address payable[](0);
        lastTime = block.timestamp;
        raffleState = RaffleState.OPEN;
        (bool success, ) = winner.call{value: address(this).balance}("");
        emit WinnerPick(winner);
        if (!success) {
            revert Raffle__TransferFailed();
        }
    }

    /* Getter Functions */
    function getEntryFee() public view returns (uint256) {
        return I_ENTRYFEE;
    }

    function getRaffleState() public view returns (RaffleState) {
        return raffleState;
    }

    function getPlayers() public view returns (address payable[] memory) {
        return players;
    }

    function getOnePlayer(uint256 index) public view returns (address payable) {
        return players[index];
    }

    function getLastTime() public view returns (uint256) {
        return lastTime;
    }

    function getRecentWinner() public view returns (address) {
        return recentWinner;
    }
}
