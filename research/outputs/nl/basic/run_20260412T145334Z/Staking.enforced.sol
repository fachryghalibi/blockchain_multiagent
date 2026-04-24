// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
contract Staking is Ownable, ReentrancyGuard {
    enum StakingStatus {
        Inactive,
        Active,
        Unstaked
    }

    mapping(address => uint256) public stakes;
    mapping(address => uint256) public startTimes;
    uint256 public rewardRate;
    uint256 public minLockDuration;
    mapping(address => StakingStatus) public statuses;

    event Staked(address indexed staker, uint256 amount);
    event RewardClaimed(address indexed staker, uint256 reward);
    event Unstaked(address indexed staker, uint256 amount);
    event RewardRateSet(uint256 newRewardRate);
    event MinLockDurationSet(uint256 newMinLockDuration);
    event StatusChanged(address indexed staker, StakingStatus newStatus);

    constructor() Ownable(msg.sender) {
        // Ownable initialized with msg.sender by default
    }

    modifier onlyStaker() {
        require(msg.sender != address(0), "Invalid staker");
        _;
    }

    function stake() external payable onlyStaker nonReentrant {
        require(msg.value > 0, "Must stake positive amount");

        if (statuses[msg.sender] == StakingStatus.Inactive || statuses[msg.sender] == StakingStatus.Unstaked) {
            startTimes[msg.sender] = block.timestamp;
            statuses[msg.sender] = StakingStatus.Active;
            emit StatusChanged(msg.sender, StakingStatus.Active);
        }

        stakes[msg.sender] += msg.value;

        emit Staked(msg.sender, msg.value);
    }

    function claimReward() external onlyStaker nonReentrant {
        require(statuses[msg.sender] == StakingStatus.Active, "No active stake");

        uint256 stakedAmount = stakes[msg.sender];
        require(stakedAmount > 0, "No stake to claim reward from");

        uint256 stakingDuration = block.timestamp - startTimes[msg.sender];
        uint256 reward = (stakedAmount * rewardRate * stakingDuration) / (10000 * 365 days);
        // rewardRate is assumed to be in basis points per year (e.g. 500 = 5%)

        require(reward > 0, "No reward available");

        // Reset start time to now after claiming reward
        startTimes[msg.sender] = block.timestamp;

        (bool sent, ) = msg.sender.call{value: reward}("");
        require(sent, "Reward transfer failed");

        emit RewardClaimed(msg.sender, reward);
    }

    function unstake(uint256 amount) external onlyStaker nonReentrant {
        require(statuses[msg.sender] == StakingStatus.Active, "No active stake");
        require(amount > 0, "Unstake amount must be positive");
        uint256 stakedAmount = stakes[msg.sender];
        require(stakedAmount >= amount, "Insufficient staked amount");
        require(block.timestamp >= startTimes[msg.sender] + minLockDuration, "Lock duration not met");

        stakes[msg.sender] = stakedAmount - amount;

        if (stakes[msg.sender] == 0) {
            statuses[msg.sender] = StakingStatus.Unstaked;
            emit StatusChanged(msg.sender, StakingStatus.Unstaked);
        }

        (bool sent, ) = msg.sender.call{value: amount}("");
        require(sent, "Unstake transfer failed");

        emit Unstaked(msg.sender, amount);
    }

    function setRewardRate(uint256 newRewardRate) external onlyOwner {
        rewardRate = newRewardRate;
        emit RewardRateSet(newRewardRate);
    }

    function setMinLockDuration(uint256 newMinLockDuration) external onlyOwner {
        minLockDuration = newMinLockDuration;
        emit MinLockDurationSet(newMinLockDuration);
    }

    // Fallback and receive to accept ETH sent directly
    receive() external payable {
        revert("Use stake function to deposit ETH");
    }

    fallback() external payable {
        revert("Use stake function to deposit ETH");
    }
}
