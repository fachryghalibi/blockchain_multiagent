// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
contract Staking is ReentrancyGuard {
    mapping(address => uint256) public balances;
    mapping(address => uint256) public stakeTimestamps;

    uint256 public constant MIN_STAKE_TIME = 1 days;

    event Staked(address indexed user, uint256 amount);
    event Withdrawn(address indexed user, uint256 amount);

    constructor() ReentrancyGuard() {}

    function stake() external payable {
        require(msg.value > 0, "Must stake positive amount");
        balances[msg.sender] += msg.value;
        stakeTimestamps[msg.sender] = block.timestamp;
        emit Staked(msg.sender, msg.value);
    }

    function withdraw() external nonReentrant {
        uint256 balance = balances[msg.sender];
        require(balance > 0, "No balance to withdraw");
        require(block.timestamp >= stakeTimestamps[msg.sender] + MIN_STAKE_TIME, "Stake time not passed");

        // Checks-effects-interactions pattern
        balances[msg.sender] = 0;
        stakeTimestamps[msg.sender] = 0;

        emit Withdrawn(msg.sender, balance);

        (bool success, ) = payable(msg.sender).call{value: balance}("");
        require(success, "Transfer failed");
    }
}