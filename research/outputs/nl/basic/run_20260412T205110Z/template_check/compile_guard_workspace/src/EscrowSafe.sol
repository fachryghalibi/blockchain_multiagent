// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
contract EscrowSafe is ReentrancyGuard {
    enum State {
        AWAITING_PAYMENT,
        AWAITING_DELIVERY,
        COMPLETE,
        REFUNDED
    }

    address public buyer;
    address public seller;
    uint256 public deadline;
    State public state;

    event BuyerSet(address indexed buyer);
    event SellerSet(address indexed seller);
    event DeadlineSet(uint256 deadline);
    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);
    event StateChanged(State oldState, State newState);

    constructor() {
        // Initialize with zero addresses and AWAITING_PAYMENT state
        buyer = address(0);
        seller = address(0);
        deadline = 0;
        state = State.AWAITING_PAYMENT;
        emit StateChanged(State.AWAITING_PAYMENT, State.AWAITING_PAYMENT);
    }

    /// @notice Set buyer address, only once when buyer is zero address
    /// @param _buyer The buyer address
    function setBuyer(address _buyer) external {
        require(buyer == address(0), "Buyer already set");
        require(_buyer != address(0), "Buyer cannot be zero address");
        buyer = _buyer;
        emit BuyerSet(_buyer);
    }

    /// @notice Set seller address, only once when seller is zero address
    /// @param _seller The seller address
    function setSeller(address _seller) external {
        require(seller == address(0), "Seller already set");
        require(_seller != address(0), "Seller cannot be zero address");
        seller = _seller;
        emit SellerSet(_seller);
    }

    /// @notice Set deadline timestamp, only once when deadline is zero
    /// @param _deadline The deadline timestamp
    function setDeadline(uint256 _deadline) external {
        require(deadline == 0, "Deadline already set");
        require(_deadline > block.timestamp, "Deadline must be future");
        deadline = _deadline;
        emit DeadlineSet(_deadline);
    }

    /// @notice Deposit ETH by buyer before deadline and when state is AWAITING_PAYMENT
    function deposit() external payable nonReentrant {
        require(buyer != address(0), "Buyer not set");
        require(seller != address(0), "Seller not set");
        require(state == State.AWAITING_PAYMENT, "Not awaiting payment");
        require(block.timestamp <= deadline, "Deadline passed");
        require(msg.sender == buyer, "Only buyer can deposit");
        require(msg.value > 0, "Deposit must be > 0");

        State oldState = state;
        state = State.AWAITING_DELIVERY;
        emit StateChanged(oldState, state);
        emit Deposited(msg.sender, msg.value);
    }

    /// @notice Release ETH to seller, only by buyer when state is AWAITING_DELIVERY
    function release() external nonReentrant {
        require(buyer != address(0), "Buyer not set");
        require(seller != address(0), "Seller not set");
        require(state == State.AWAITING_DELIVERY, "Not awaiting delivery");
        require(msg.sender == buyer, "Only buyer can release");

        uint256 balance = address(this).balance;
        require(balance > 0, "No funds to release");

        State oldState = state;
        state = State.COMPLETE;
        emit StateChanged(oldState, state);

        (bool success, ) = seller.call{value: balance}("");
        require(success, "ETH transfer to seller failed");

        emit Released(seller, balance);
    }

    /// @notice Refund ETH to buyer, only by buyer after deadline when state is AWAITING_DELIVERY
    function refund() external nonReentrant {
        require(buyer != address(0), "Buyer not set");
        require(seller != address(0), "Seller not set");
        require(state == State.AWAITING_DELIVERY, "Not awaiting delivery");
        require(msg.sender == buyer, "Only buyer can refund");
        require(block.timestamp > deadline, "Deadline not passed");

        uint256 balance = address(this).balance;
        require(balance > 0, "No funds to refund");

        State oldState = state;
        state = State.REFUNDED;
        emit StateChanged(oldState, state);

        (bool success, ) = buyer.call{value: balance}("");
        require(success, "ETH refund to buyer failed");

        emit Refunded(buyer, balance);
    }
}
