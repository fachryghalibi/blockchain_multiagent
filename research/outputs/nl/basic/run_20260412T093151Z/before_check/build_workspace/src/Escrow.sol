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
        require(block.timestamp <= deadline, "Deposit after deadline not allowed");
        require(msg.value > 0, "Deposit amount must be > 0");

        balance += msg.value;
        status = Status.Deposited;

        emit Deposited(msg.sender, msg.value);
    }

    function release() external onlyBuyer nonReentrant {
        require(status == Status.Deposited, "Release only after deposit");
        uint256 amount = balance;
        require(amount > 0, "No balance to release");

        balance = 0;
        status = Status.Released;

        (bool sent, ) = seller.call{value: amount}("");
        require(sent, "ETH transfer to seller failed");

        emit Released(msg.sender, seller, amount);
    }

    function refund() external onlyBuyer nonReentrant {
        require(block.timestamp > deadline, "Refund only after deadline");
        require(status == Status.Deposited, "Refund only if not released");
        uint256 amount = balance;
        require(amount > 0, "No balance to refund");

        balance = 0;
        status = Status.Refunded;

        (bool sent, ) = buyer.call{value: amount}("");
        require(sent, "ETH refund to buyer failed");

        emit Refunded(msg.sender, amount);
    }
}
