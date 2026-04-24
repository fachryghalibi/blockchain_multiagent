// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
contract EscrowSafe is Ownable, ReentrancyGuard {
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

    event Deposited(address indexed buyer, uint256 amount);
    event FundsReleased(address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor() Ownable(msg.sender) ReentrancyGuard() {
        state = State.AWAITING_PAYMENT;
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer can call");
        _;
    }

    function deposit() external payable onlyBuyer {
        require(state == State.AWAITING_PAYMENT, "Not awaiting payment");
        require(msg.value > 0, "Deposit must be > 0");
        amount = msg.value;
        state = State.AWAITING_DELIVERY;
        emit Deposited(msg.sender, msg.value);
    }

    function releaseFunds() external onlyBuyer nonReentrant {
        require(state == State.AWAITING_DELIVERY, "Funds not locked or already released");
        require(amount > 0, "No funds to release");
        require(seller != address(0), "Zero address not allowed");
        uint256 payment = amount;
        amount = 0;
        state = State.COMPLETE;
        emit FundsReleased(seller, payment);
        (bool success, ) = payable(seller).call{value: payment}("");
        require(success, "Transfer failed");
    }

    function refund() external onlyBuyer nonReentrant {
        require(block.timestamp > deadline, "Refund not allowed yet");
        require(state == State.AWAITING_DELIVERY, "No funds to refund");
        require(amount > 0, "No funds to refund");
        require(buyer != address(0), "Zero address not allowed");
        uint256 refundAmount = amount;
        amount = 0;
        state = State.REFUNDED;
        emit Refunded(buyer, refundAmount);
        (bool success, ) = payable(buyer).call{value: refundAmount}("");
        require(success, "Transfer failed");
    }

    // Additional setters for buyer, seller, and deadline to initialize contract roles and deadline
    // These are not specified in the spec but necessary for contract usability

    function setBuyer(address _buyer) external onlyOwner {
        require(buyer == address(0), "Buyer already set");
        require(_buyer != address(0), "Zero address not allowed");
        buyer = _buyer;
    }

    function setSeller(address _seller) external onlyOwner {
        require(seller == address(0), "Seller already set");
        require(_seller != address(0), "Zero address not allowed");
        seller = _seller;
    }

    function setDeadline(uint256 _deadline) external onlyOwner {
        require(deadline == 0, "Deadline already set");
        require(_deadline > block.timestamp, "Deadline must be in the future");
        deadline = _deadline;
    }
}