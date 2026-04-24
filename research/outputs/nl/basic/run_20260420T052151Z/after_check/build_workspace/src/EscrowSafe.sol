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

    address payable public buyer;
    address payable public seller;
    uint256 public amount;
    uint256 public deadline;
    State public state;

    event Deposited(address indexed buyer, uint256 amount, uint256 deadline);
    event FundsReleased(address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor() {
        state = State.AWAITING_PAYMENT;
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer can call");
        _;
    }

    function deposit(address payable _seller, uint256 _deadline) external payable {
        require(state == State.AWAITING_PAYMENT, "Already deposited");
        require(msg.value > 0, "Must deposit positive amount");
        require(_seller != address(0), "Invalid seller address");
        require(_deadline > block.timestamp, "Deadline must be in future");

        buyer = payable(msg.sender);
        seller = _seller;
        amount = msg.value;
        deadline = _deadline;
        state = State.AWAITING_DELIVERY;

        emit Deposited(buyer, amount, deadline);
    }

    function releaseFunds() external nonReentrant onlyBuyer {
        require(state == State.AWAITING_DELIVERY, "Funds not locked or already released");
        require(block.timestamp <= deadline, "Deadline passed");
        require(seller != address(0), "Zero address not allowed");

        uint256 payment = amount;
        amount = 0;
        state = State.COMPLETE;

        (bool success, ) = payable(seller).call{value: payment}("");
        require(success, "Transfer failed");

        emit FundsReleased(seller, payment);
    }

    function refund() external nonReentrant onlyBuyer {
        require(state == State.AWAITING_DELIVERY, "No funds to refund");
        require(block.timestamp > deadline, "Deadline not passed");
        require(buyer != address(0), "Zero address not allowed");

        uint256 refundAmount = amount;
        amount = 0;
        state = State.REFUNDED;

        (bool success, ) = payable(buyer).call{value: refundAmount}("");
        require(success, "Transfer failed");

        emit Refunded(buyer, refundAmount);
    }
}