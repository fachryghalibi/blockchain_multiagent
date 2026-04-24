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
        buyer = msg.sender;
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
        deadline = block.timestamp + 7 days;
        state = State.AWAITING_DELIVERY;
        emit Deposited(msg.sender, msg.value);
    }

    function releaseFunds() external onlyBuyer nonReentrant {
        require(state == State.AWAITING_DELIVERY, "Funds not locked or already released");
        require(seller != address(0), "Seller not set");
        uint256 payment = amount;
        amount = 0;
        state = State.COMPLETE;
        (bool success, ) = payable(seller).call{value: payment}("");
        require(success, "Transfer failed");
        emit FundsReleased(seller, payment);
    }

    function refund() external onlyBuyer nonReentrant {
        require(state == State.AWAITING_DELIVERY, "No funds to refund");
        require(block.timestamp > deadline, "Deadline not reached");
        require(buyer != address(0), "Zero address not allowed");
        uint256 refundAmount = amount;
        amount = 0;
        state = State.REFUNDED;
        (bool success, ) = payable(buyer).call{value: refundAmount}("");
        require(success, "Transfer failed");
        emit Refunded(buyer, refundAmount);
    }

    function setSeller(address _seller) external onlyOwner {
        require(_seller != address(0), "Invalid seller address");
        seller = _seller;
    }
}