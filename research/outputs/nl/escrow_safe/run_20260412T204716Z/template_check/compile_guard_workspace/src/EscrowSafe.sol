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

    address public buyer = address(0);
    address public seller = address(0);
    uint256 public deadline = 0;
    State public state;

    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed buyer, address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor() {
        state = State.Pending;
    }

    function deposit() external payable nonReentrant {
        require(buyer != address(0), "Buyer not set");
        require(seller != address(0), "Seller not set");
        require(state == State.Pending, "State must be Pending");
        require(msg.sender == buyer, "Only buyer can deposit");
        require(block.timestamp < deadline, "Deadline passed");
        require(msg.value > 0, "Must send ETH");

        state = State.Deposited;

        emit Deposited(msg.sender, msg.value);
    }

    function release() external nonReentrant {
        require(buyer != address(0), "Buyer not set");
        require(seller != address(0), "Seller not set");
        require(state == State.Deposited, "State must be Deposited");
        require(msg.sender == buyer, "Only buyer can release");

        state = State.Released;

        uint256 amount = address(this).balance;
        (bool success, ) = payable(seller).call{value: amount}("");
        require(success, "ETH transfer to seller failed");

        emit Released(msg.sender, seller, amount);
    }

    function refund() external nonReentrant {
        require(buyer != address(0), "Buyer not set");
        require(seller != address(0), "Seller not set");
        require(state == State.Deposited, "State must be Deposited");
        require(msg.sender == buyer, "Only buyer can refund");
        require(block.timestamp >= deadline, "Deadline not reached");

        state = State.Refunded;

        uint256 amount = address(this).balance;
        (bool success, ) = payable(buyer).call{value: amount}("");
        require(success, "ETH refund to buyer failed");

        emit Refunded(msg.sender, amount);
    }
}
