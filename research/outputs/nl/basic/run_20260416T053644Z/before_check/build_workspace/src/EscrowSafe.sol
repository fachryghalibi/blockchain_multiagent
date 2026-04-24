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
        state = State.COMPLETE;
        uint256 payment = amount;
        amount = 0;
        (bool success, ) = seller.call{value: payment}("");
        require(success, "ETH transfer failed");
        emit FundsReleased(seller, payment);
    }

    function refund() external onlyBuyer nonReentrant {
        require(state == State.AWAITING_DELIVERY, "No funds to refund");
        require(block.timestamp > deadline, "Deadline not passed");
        state = State.REFUNDED;
        uint256 refundAmount = amount;
        amount = 0;
        (bool success, ) = buyer.call{value: refundAmount}("");
        require(success, "ETH refund failed");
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
