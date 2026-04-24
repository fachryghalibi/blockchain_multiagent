// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
contract Escrow is ReentrancyGuard {
    enum Status {
        Created,
        Deposited,
        Released,
        Refunded
    }

    address public buyer;
    address public seller;
    uint256 public deadline;
    Status public status;
    uint256 public balance;

    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed buyer, address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor() {
        status = Status.Created;
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer can call");
        _;
    }

    function deposit() external payable onlyBuyer {
        require(status == Status.Created, "Invalid status");
        require(block.timestamp <= deadline, "Deposit must be done before deadline");
        require(status == Status.Created, "Deposit already done or escrow closed");
        require(msg.value > 0, "Deposit amount must be > 0");

        balance = msg.value;
        status = Status.Deposited;
        emit Deposited(msg.sender, msg.value);
    }

    function release() external nonReentrant onlyBuyer {
        require(status == Status.Deposited, "Release can only be done after deposit and before refund");
        require(balance > 0, "No balance to release");
        status = Status.Released;

        uint256 amount = balance;
        balance = 0;

        (bool sent, ) = seller.call{value: amount}("");
        require(sent, "Failed to send Ether");

        emit Released(msg.sender, seller, amount);
    }

    function refund() external nonReentrant onlyBuyer {
        require(block.timestamp > deadline, "Refund can only be done after deadline");
        require(status == Status.Deposited, "Refund can only be done if funds not released");
        require(balance > 0, "No balance to refund");
        status = Status.Refunded;

        uint256 amount = balance;
        balance = 0;

        (bool sent, ) = buyer.call{value: amount}("");
        require(sent, "Failed to send Ether");

        emit Refunded(msg.sender, amount);
    }
}
