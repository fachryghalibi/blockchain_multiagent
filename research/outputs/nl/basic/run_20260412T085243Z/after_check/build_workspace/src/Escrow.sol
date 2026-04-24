// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
contract Escrow is ReentrancyGuard {
    enum Status {
        Pending,
        Deposited,
        Released,
        Refunded
    }

    address public buyer = address(0);
    address public seller = address(0);
    uint256 public deadline = 0;
    Status public status = Status.Pending;
    uint256 public balance = 0;

    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed buyer, address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor() {
        buyer = msg.sender;
        status = Status.Pending;
        // seller and deadline must be set externally or via other means (not specified in spec)
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer can call");
        _;
    }

    function deposit() external payable onlyBuyer nonReentrant {
        require(block.timestamp <= deadline, "Deposit must be done before deadline");
        require(status == Status.Pending, "Deposit already done");
        require(msg.value > 0, "Deposit amount must be > 0");

        balance += msg.value;
        status = Status.Deposited;

        emit Deposited(buyer, msg.value);
    }

    function release() external onlyBuyer nonReentrant {
        require(status == Status.Deposited, "Release can only be done after deposit and before refund");
        uint256 amount = balance;
        balance = 0;
        status = Status.Released;

        (bool sent, ) = seller.call{value: amount}("");
        require(sent, "Failed to send Ether to seller");

        emit Released(buyer, seller, amount);
    }

    function refund() external onlyBuyer nonReentrant {
        require(block.timestamp > deadline, "Refund can only be done after deadline");
        require(status == Status.Deposited, "Refund can only be done if funds not released");
        uint256 amount = balance;
        balance = 0;
        status = Status.Refunded;

        (bool sent, ) = payable(buyer).call{value: amount}("");
        require(sent, "Failed to refund Ether to buyer");

        emit Refunded(buyer, amount);
    }
}