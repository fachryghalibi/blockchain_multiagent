// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
contract EscrowSafe is ReentrancyGuard {
    enum EscrowState {
        AWAITING_PAYMENT,
        AWAITING_RELEASE,
        COMPLETE,
        REFUNDED
    }

    address public buyer;
    address public seller;
    uint256 public deadline;
    EscrowState public state;

    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed buyer, address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, address indexed seller, uint256 amount);
    event BuyerSet(address indexed buyer);
    event SellerSet(address indexed seller);
    event DeadlineSet(uint256 deadline);
    event StateChanged(EscrowState oldState, EscrowState newState);

    constructor() {
        // Initialize state variables to default values
        buyer = address(0);
        seller = address(0);
        deadline = 0;
        state = EscrowState.AWAITING_PAYMENT;
    }

    /// @notice Set buyer address, only once before deposit
    function setBuyer(address _buyer) external {
        require(buyer == address(0), "Buyer already set");
        require(_buyer != address(0), "Buyer cannot be zero address");
        buyer = _buyer;
        emit BuyerSet(_buyer);
    }

    /// @notice Set seller address, only once before deposit
    function setSeller(address _seller) external {
        require(seller == address(0), "Seller already set");
        require(_seller != address(0), "Seller cannot be zero address");
        seller = _seller;
        emit SellerSet(_seller);
    }

    /// @notice Set deadline timestamp, only once before deposit
    function setDeadline(uint256 _deadline) external {
        require(deadline == 0, "Deadline already set");
        require(_deadline > block.timestamp, "Deadline must be in the future");
        deadline = _deadline;
        emit DeadlineSet(_deadline);
    }

    /// @notice Deposit ETH into escrow, only buyer can deposit before deadline and when state is AWAITING_PAYMENT
    function deposit() external payable {
        require(buyer != address(0), "Buyer not set");
        require(seller != address(0), "Seller not set");
        require(deadline != 0, "Deadline not set");
        require(msg.sender == buyer, "Only buyer can deposit");
        require(state == EscrowState.AWAITING_PAYMENT, "Not awaiting payment");
        require(block.timestamp <= deadline, "Deadline passed");
        require(msg.value > 0, "Must deposit positive amount");

        EscrowState oldState = state;
        state = EscrowState.AWAITING_RELEASE;
        emit StateChanged(oldState, state);
        emit Deposited(msg.sender, msg.value);
    }

    /// @notice Release funds to seller, only buyer can call when state is AWAITING_RELEASE
    function release() external nonReentrant {
        require(msg.sender == buyer, "Only buyer can release");
        require(state == EscrowState.AWAITING_RELEASE, "Not awaiting release");
        uint256 amount = address(this).balance;
        require(amount > 0, "No funds to release");

        EscrowState oldState = state;
        state = EscrowState.COMPLETE;
        emit StateChanged(oldState, state);

        (bool success, ) = payable(seller).call{value: amount}("");
        require(success, "ETH transfer to seller failed");

        emit Released(buyer, seller, amount);
    }

    /// @notice Refund funds to buyer, only buyer can call after deadline when state is AWAITING_RELEASE
    function refund() external nonReentrant {
        require(msg.sender == buyer, "Only buyer can refund");
        require(state == EscrowState.AWAITING_RELEASE, "Not awaiting release");
        require(block.timestamp > deadline, "Deadline not passed");
        uint256 amount = address(this).balance;
        require(amount > 0, "No funds to refund");

        EscrowState oldState = state;
        state = EscrowState.REFUNDED;
        emit StateChanged(oldState, state);

        (bool success, ) = payable(buyer).call{value: amount}("");
        require(success, "ETH transfer to buyer failed");

        emit Refunded(buyer, seller, amount);
    }
}
