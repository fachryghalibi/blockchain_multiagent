// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
contract TimelockWallet is Ownable, ReentrancyGuard {
    enum Status {
        Locked,
        Unlocked,
        Withdrawn,
        Cancelled
    }

    address public owner;
    address public beneficiary;
    uint256 public amount;
    uint256 public unlockTime;
    bool public revocable;
    Status public status;

    event TimelockCreated(address indexed owner, address indexed beneficiary, uint256 amount, uint256 unlockTime, bool revocable);
    event Withdrawn(address indexed beneficiary, uint256 amount);
    event Cancelled(address indexed owner, uint256 amount);

    constructor() Ownable(msg.sender) {
        owner = msg.sender;
        _transferOwnership(msg.sender);
        status = Status.Cancelled;
    }

    modifier onlyOwner() {
        require(msg.sender == owner, "TimelockWallet: caller is not the owner");
        _;
    }

    modifier onlyBeneficiary() {
        require(msg.sender == beneficiary, "TimelockWallet: caller is not the beneficiary");
        _;
    }

    function createTimelock() external payable onlyOwner {
        require(msg.value > 0, "TimelockWallet: amount must be > 0");
        require(status == Status.Cancelled || status == Status.Withdrawn, "TimelockWallet: existing timelock active");

        owner = msg.sender;
        beneficiary = msg.sender;
        amount = msg.value;
        unlockTime = block.timestamp + 1 days; // default unlockTime, can be set externally if needed
        revocable = true;
        status = Status.Locked;

        emit TimelockCreated(owner, beneficiary, amount, unlockTime, revocable);
    }

    function withdraw() external nonReentrant onlyBeneficiary {
        require(status == Status.Unlocked, "TimelockWallet: withdraw allowed only if status is Unlocked");
        require(block.timestamp >= unlockTime, "TimelockWallet: current time is before unlockTime");
        uint256 value = amount;
        amount = 0;
        status = Status.Withdrawn;
        emit Withdrawn(beneficiary, value);
        (bool sent, ) = beneficiary.call{value: value}("");
        require(sent, "TimelockWallet: failed to send Ether");
    }

    function cancel() external nonReentrant onlyOwner {
        require(revocable, "TimelockWallet: timelock is not revocable");
        require(status == Status.Locked, "TimelockWallet: cancel allowed only if status is Locked");
        uint256 value = amount;
        amount = 0;
        status = Status.Cancelled;
        emit Cancelled(owner, value);
        (bool sent, ) = owner.call{value: value}("");
        require(sent, "TimelockWallet: failed to send Ether");
    }

    function checkUnlock() external {
        if (status == Status.Locked && block.timestamp >= unlockTime) {
            status = Status.Unlocked;
        }
    }
}
