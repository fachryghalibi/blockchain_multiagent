// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

contract Escrow is ReentrancyGuard {
    enum Status {
        PendingDeposit,
        Deposited,
        Released,
        Refunded
    }

    address public buyer = address(0);
    address public seller = address(0);
    uint256 public deadline = 0;
    Status public status;
    uint256 public balance = 0;

    event StatusChanged(Status indexed newStatus);
    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed buyer, address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor() {
        status = Status.PendingDeposit;
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer can call");
        _;
    }

    function setParticipants(address _buyer, address _seller, uint256 _deadline) external {
        require(buyer == address(0) && seller == address(0), "Participants already set");
        require(_buyer != address(0) && _seller != address(0), "Invalid addresses");
        require(_deadline > block.timestamp, "Deadline must be in the future");
        buyer = _buyer;
        seller = _seller;
        deadline = _deadline;
    }

    function deposit() external payable onlyBuyer {
        require(block.timestamp <= deadline, "Deposit must be done before deadline");
        require(status == Status.PendingDeposit, "Deposit already done");
        require(msg.value > 0, "Deposit must be > 0");

        balance += msg.value;
        status = Status.Deposited;

        emit Deposited(msg.sender, msg.value);
        emit StatusChanged(status);
    }

    function release() external onlyBuyer nonReentrant {
        require(status == Status.Deposited, "Release only after deposit");
        require(seller != address(0), "Zero address not allowed");

        uint256 amount = balance;

        // Checks-effects-interactions pattern
        balance = 0;
        status = Status.Released;

        (bool success, ) = payable(seller).call{value: amount}("");
        require(success, "ETH transfer failed");

        emit Released(buyer, seller, amount);
        emit StatusChanged(status);
    }

    function refund() external onlyBuyer nonReentrant {
        require(block.timestamp > deadline, "Refund only after deadline");
        require(status == Status.Deposited, "Refund only if not released");
        require(buyer != address(0), "Zero address not allowed");

        uint256 amount = balance;

        // Checks-effects-interactions pattern
        balance = 0;
        status = Status.Refunded;

        (bool success, ) = payable(buyer).call{value: amount}("");
        require(success, "ETH transfer failed");

        emit Refunded(buyer, amount);
        emit StatusChanged(status);
    }
}