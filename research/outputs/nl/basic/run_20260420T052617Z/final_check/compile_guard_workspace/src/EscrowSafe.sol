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
    uint256 public amount;
    uint256 public deadline;
    State public state;
    bool public locked;

    event Deposited(address indexed buyer, uint256 amount);
    event FundsReleased(address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor() {
        // Initialize state variables
        state = State.AWAITING_PAYMENT;
        locked = false;
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer can call");
        _;
    }

    modifier notLocked() {
        require(!locked, "Reentrant call");
        _;
    }

    function deposit() external payable {
        require(state == State.AWAITING_PAYMENT, "Not awaiting payment");
        require(msg.value > 0, "Must send ETH");
        require(buyer == address(0) || msg.sender == buyer, "Invalid buyer");

        if (buyer == address(0)) {
            buyer = msg.sender;
        }
        require(!locked, "Reentrant call");
        locked = true;

        amount = msg.value;
        deadline = block.timestamp + 7 days; // example deadline, can be adjusted
        state = State.AWAITING_DELIVERY;

        emit Deposited(buyer, amount);

        locked = false;
    }

    function releaseFunds() external nonReentrant onlyBuyer {
        require(state == State.AWAITING_DELIVERY, "Funds not locked");
        require(block.timestamp <= deadline, "Deadline passed");
        require(amount > 0, "No funds to release");
        require(seller != address(0), "Seller not set");

        uint256 payment = amount;
        amount = 0;
        state = State.COMPLETE;

        emit FundsReleased(seller, payment);

        (bool success, ) = payable(seller).call{value: payment}("");
        require(success, "Transfer failed");
    }

    function refund() external nonReentrant onlyBuyer {
        require(state == State.AWAITING_DELIVERY, "Cannot refund now");
        require(block.timestamp > deadline, "Deadline not passed");
        require(amount > 0, "No funds to refund");

        uint256 refundAmount = amount;
        amount = 0;
        state = State.REFUNDED;

        emit Refunded(buyer, refundAmount);

        (bool success, ) = payable(buyer).call{value: refundAmount}("");
        require(success, "Transfer failed");
    }

    // Setter for seller, only callable once before deposit
    function setSeller(address _seller) external {
        require(seller == address(0), "Seller already set");
        require(_seller != address(0), "Invalid seller");
        seller = _seller;
    }
}