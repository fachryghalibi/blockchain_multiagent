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

    address payable public buyer;
    address payable public seller;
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
        require(msg.value > 0, "Must send ETH");
        amount = msg.value;
        state = State.AWAITING_DELIVERY;
        deadline = block.timestamp + 7 days;
        emit Deposited(msg.sender, msg.value);
    }

    function releaseFunds() external onlyBuyer nonReentrant {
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

    function refund() external onlyBuyer nonReentrant {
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

    function setBuyer(address payable _buyer) external onlyOwner {
        require(_buyer != address(0), "Invalid buyer address");
        buyer = _buyer;
    }

    function setSeller(address payable _seller) external onlyOwner {
        require(_seller != address(0), "Invalid seller address");
        seller = _seller;
    }
}