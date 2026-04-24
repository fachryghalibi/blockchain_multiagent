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

    address public buyer;
    address public seller;
    uint256 public deadline;
    Status public status;
    uint256 public balance;

    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed buyer, address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor() {
        status = Status.PendingDeposit;
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer");
        _;
    }

    function setParticipants(address _buyer, address _seller, uint256 _deadline) external {
        require(buyer == address(0) && seller == address(0), "Participants already set");
        require(_buyer != address(0) && _seller != address(0), "Invalid address");
        require(_deadline > block.timestamp, "Deadline must be in future");
        buyer = _buyer;
        seller = _seller;
        deadline = _deadline;
    }

    function deposit() external payable onlyBuyer {
        require(status == Status.PendingDeposit, "Deposit not allowed");
        require(block.timestamp <= deadline, "Deposit after deadline");
        require(msg.value > 0, "Must deposit > 0");
        balance += msg.value;
        status = Status.Deposited;
        emit Deposited(msg.sender, msg.value);
    }

    function release() external onlyBuyer nonReentrant {
        require(status == Status.Deposited, "Release only after deposit");
        uint256 amount = balance;
        balance = 0;
        status = Status.Released;
        emit Released(buyer, seller, amount);
        (bool success, ) = payable(seller).call{value: amount}("");
        require(success, "ETH transfer to seller failed");
    }

    function refund() external onlyBuyer nonReentrant {
        require(block.timestamp > deadline, "Refund only after deadline");
        require(status == Status.Deposited, "Refund only if not released");
        uint256 amount = balance;
        balance = 0;
        status = Status.Refunded;
        emit Refunded(buyer, amount);
        (bool success, ) = payable(buyer).call{value: amount}("");
        require(success, "ETH refund to buyer failed");
    }
}