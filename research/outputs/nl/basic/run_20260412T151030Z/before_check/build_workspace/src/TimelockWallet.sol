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
        require(status == Status.Cancelled || status == Status.Withdrawn, "TimelockWallet: active timelock exists");
        require(msg.value > 0, "TimelockWallet: amount must be > 0");

        beneficiary = address(0);
        amount = 0;
        unlockTime = 0;
        revocable = false;

        // Set state
        owner = msg.sender;
        beneficiary = msg.sender; // default beneficiary to owner, can be changed by owner externally if needed
        amount = msg.value;
        unlockTime = block.timestamp + 1 days; // default 1 day lock, can be changed by owner externally if needed
        revocable = true;
        status = Status.Locked;

        emit TimelockCreated(owner, beneficiary, amount, unlockTime, revocable);
    }

    function withdraw() external nonReentrant onlyBeneficiary {
        require(status == Status.Locked, "TimelockWallet: not locked");
        require(block.timestamp >= unlockTime, "TimelockWallet: unlock time not reached");
        require(amount > 0, "TimelockWallet: no amount to withdraw");

        uint256 value = amount;
        amount = 0;
        status = Status.Withdrawn;

        (bool sent, ) = beneficiary.call{value: value}("");
        require(sent, "TimelockWallet: failed to send Ether");

        emit Withdrawn(beneficiary, value);
    }

    function cancel() external nonReentrant onlyOwner {
        require(status == Status.Locked, "TimelockWallet: not locked");
        require(revocable, "TimelockWallet: not revocable");
        require(block.timestamp < unlockTime, "TimelockWallet: unlock time passed");
        require(amount > 0, "TimelockWallet: no amount to cancel");

        uint256 value = amount;
        amount = 0;
        status = Status.Cancelled;

        (bool sent, ) = owner.call{value: value}("");
        require(sent, "TimelockWallet: failed to send Ether");

        emit Cancelled(owner, value);
    }
}
