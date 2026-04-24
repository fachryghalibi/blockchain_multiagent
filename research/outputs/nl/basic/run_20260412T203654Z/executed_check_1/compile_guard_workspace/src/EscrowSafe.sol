// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
contract EscrowSafe is ReentrancyGuard {
    enum EscrowState {
        AWAITING_PAYMENT,
        AWAITING_DELIVERY,
        COMPLETE,
        REFUNDED
    }

    address public buyer = address(0);
    address public seller = address(0);
    uint256 public deadline = 0;
    EscrowState public state;

    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed buyer, address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor() {
        // Initialize state variables to default values
        buyer = address(0);
        seller = address(0);
        deadline = 0;
        state = EscrowState.AWAITING_PAYMENT;
    }

    function deposit() external payable nonReentrant {
        require(buyer != address(0), "Buyer not set");
        require(seller != address(0), "Seller not set");
        require(state == EscrowState.AWAITING_PAYMENT, "Not awaiting payment");
        require(msg.sender == buyer, "Only buyer can deposit");
        require(block.timestamp < deadline, "Deadline passed");
        require(msg.value > 0, "Must send ETH");

        // Effects
        state = EscrowState.AWAITING_DELIVERY;

        emit Deposited(msg.sender, msg.value);
    }

    function release() external nonReentrant {
        require(buyer != address(0), "Buyer not set");
        require(seller != address(0), "Seller not set");
        require(state == EscrowState.AWAITING_DELIVERY, "Not awaiting delivery");
        require(msg.sender == buyer, "Only buyer can release");

        uint256 amount = address(this).balance;
        require(amount > 0, "No funds to release");
        require(seller != address(0), "Zero address not allowed");

        // Effects
        state = EscrowState.COMPLETE;

        // Interactions
        (bool success, ) = payable(seller).call{value: amount}("");
        require(success, "Transfer failed");

        emit Released(msg.sender, seller, amount);
    }

    function refund() external nonReentrant {
        require(buyer != address(0), "Buyer not set");
        require(seller != address(0), "Seller not set");
        require(state == EscrowState.AWAITING_DELIVERY, "Not awaiting delivery");
        require(msg.sender == buyer, "Only buyer can refund");
        require(block.timestamp >= deadline, "Deadline not reached");

        uint256 amount = address(this).balance;
        require(amount > 0, "No funds to refund");
        require(buyer != address(0), "Zero address not allowed");

        // Effects
        state = EscrowState.REFUNDED;

        // Interactions
        (bool success, ) = payable(buyer).call{value: amount}("");
        require(success, "Transfer failed");

        emit Refunded(msg.sender, amount);
    }

    // Additional setters for buyer, seller, and deadline to enable contract usage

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
        require(_deadline > block.timestamp, "Deadline must be in future");
        deadline = _deadline;
    }
}