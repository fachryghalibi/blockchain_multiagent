// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
contract EscrowSafe is ReentrancyGuard {
    enum State {
        Pending,
        Deposited,
        Released,
        Refunded
    }

    address public buyer;
    address public seller;
    uint256 public deadline;
    State public state;

    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed buyer, address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor(address _buyer, address _seller, uint256 _deadline) {
        require(_buyer != address(0), "Zero address not allowed for buyer");
        require(_seller != address(0), "Zero address not allowed for seller");
        require(_deadline > block.timestamp, "Deadline must be in the future");

        buyer = _buyer;
        seller = _seller;
        deadline = _deadline;
        state = State.Pending;
    }

    function deposit() external payable nonReentrant {
        require(state == State.Pending, "Deposit allowed only in Pending state");
        require(msg.sender == buyer, "Only buyer can deposit");
        require(block.timestamp <= deadline, "Deposit deadline passed");
        require(msg.value > 0, "Deposit amount must be > 0");

        state = State.Deposited;

        emit Deposited(msg.sender, msg.value);
    }

    function release() external nonReentrant {
        require(state == State.Deposited, "Release allowed only in Deposited state");
        require(msg.sender == buyer, "Only buyer can release");
        require(seller != address(0), "Zero address not allowed");

        uint256 amount = address(this).balance;
        state = State.Released;

        (bool success, ) = payable(seller).call{value: amount}("");
        require(success, "Transfer failed");

        emit Released(msg.sender, seller, amount);
    }

    function refund() external nonReentrant {
        require(state == State.Deposited, "Refund allowed only in Deposited state");
        require(msg.sender == buyer, "Only buyer can refund");
        require(block.timestamp > deadline, "Refund allowed only after deadline");
        require(buyer != address(0), "Zero address not allowed");

        uint256 amount = address(this).balance;
        state = State.Refunded;

        (bool success, ) = payable(buyer).call{value: amount}("");
        require(success, "Transfer failed");

        emit Refunded(msg.sender, amount);
    }
}