// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
contract Escrow is ReentrancyGuard {
    enum Status {
        Created,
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
        status = Status.Created;
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer can call");
        _;
    }

    function deposit() external payable onlyBuyer {
        require(status == Status.Created, "Invalid status");
        require(block.timestamp <= deadline, "Deposit must be done before deadline");
        require(status == Status.Created, "Deposit already done or escrow closed");
        require(msg.value > 0, "Deposit amount must be > 0");

        balance = msg.value;
        status = Status.Deposited;
        emit Deposited(msg.sender, msg.value);
    }

    function release() external nonReentrant onlyBuyer {
        require(status == Status.Deposited, "Release can only be done after deposit and before refund");
        require(balance > 0, "No balance to release");

        uint256 amount = balance;
        balance = 0;
        status = Status.Released;
        emit Released(buyer, seller, amount);

        (bool success, ) = seller.call{value: amount}("");
        require(success, "ETH transfer to seller failed");
    }

    function refund() external nonReentrant onlyBuyer {
        require(block.timestamp > deadline, "Refund can only be done after deadline");
        require(status == Status.Deposited, "Refund can only be done if funds not released");
        require(balance > 0, "No balance to refund");

        uint256 amount = balance;
        balance = 0;
        status = Status.Refunded;
        emit Refunded(buyer, amount);

        // Use a minimal safe call pattern with gas stipend to avoid reentrancy risks
        (bool success, ) = payable(buyer).call{value: amount, gas: 2300}("");
        require(success, "ETH refund to buyer failed");
    }

    // Additional functions to set buyer, seller, and deadline for completeness
    // These can be set only once, before deposit

    function setBuyer(address _buyer) external {
        require(buyer == address(0), "Buyer already set");
        require(_buyer != address(0), "Invalid buyer address");
        buyer = _buyer;
    }

    function setSeller(address _seller) external {
        require(seller == address(0), "Seller already set");
        require(_seller != address(0), "Invalid seller address");
        seller = _seller;
    }

    function setDeadline(uint256 _deadline) external {
        require(deadline == 0, "Deadline already set");
        require(_deadline > block.timestamp, "Deadline must be in the future");
        deadline = _deadline;
    }
}
