// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
contract Escrow is Ownable, ReentrancyGuard {
    enum State {
        AWAITING_PAYMENT,
        AWAITING_DELIVERY,
        COMPLETE,
        REFUNDED
    }

    uint256 public deadline;
    uint256 public amount;
    address public buyer;
    address public seller;
    State public state;

    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed seller, uint256 amount);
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
        require(state == State.AWAITING_PAYMENT, "Deposit only allowed if awaiting payment");
        require(msg.value > 0, "Deposit amount must be greater than zero");
        amount = msg.value;
        state = State.AWAITING_DELIVERY;
        deadline = block.timestamp + 7 days;
        emit Deposited(msg.sender, msg.value);
    }

    function release() external onlyBuyer nonReentrant {
        require(state == State.AWAITING_DELIVERY, "Release only allowed if awaiting delivery");
        state = State.COMPLETE;
        uint256 payment = amount;
        amount = 0;
        (bool success, ) = seller.call{value: payment}("");
        require(success, "ETH transfer to seller failed");
        emit Released(seller, payment);
    }

    function refund() external onlyBuyer nonReentrant {
        require(block.timestamp > deadline, "Refund only allowed after deadline");
        require(state == State.AWAITING_DELIVERY, "Refund only allowed if awaiting delivery");
        state = State.REFUNDED;
        uint256 payment = amount;
        amount = 0;
        (bool success, ) = buyer.call{value: payment}("");
        require(success, "ETH refund to buyer failed");
        emit Refunded(buyer, payment);
    }

    function setSeller(address _seller) external onlyOwner {
        require(_seller != address(0), "Seller cannot be zero address");
        seller = _seller;
    }
}
