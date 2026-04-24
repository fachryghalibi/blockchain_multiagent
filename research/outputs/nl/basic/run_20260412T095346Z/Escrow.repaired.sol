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

    address public buyer;
    address public seller;
    uint256 public deadline;
    Status public status;

    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed buyer, address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor() {
        buyer = msg.sender;
        seller = address(0);
        deadline = 0;
        status = Status.Pending;
        // seller and deadline must be set externally or by other means if needed
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer can call");
        _;
    }

    function deposit() external payable onlyBuyer nonReentrant {
        require(block.timestamp <= deadline, "Deposit must be done before deadline");
        require(status == Status.Pending, "Deposit already done or escrow closed");
        require(msg.value > 0, "Must deposit non-zero amount");

        status = Status.Deposited;
        emit Deposited(buyer, msg.value);
    }

    function release() external onlyBuyer nonReentrant {
        require(status == Status.Deposited, "Release can only be done after deposit and before refund");
        require(seller != address(0), "Seller address not set");

        uint256 amount = address(this).balance;
        require(amount > 0, "No funds to release");

        status = Status.Released;
        emit Released(buyer, seller, amount);

        (bool success, ) = payable(seller).call{value: amount}("");
        require(success, "ETH transfer to seller failed");
    }

    function refund() external onlyBuyer nonReentrant {
        require(block.timestamp > deadline, "Refund can only be done after deadline");
        require(status == Status.Deposited, "Refund can only be done if funds not released");
        
        uint256 amount = address(this).balance;
        require(amount > 0, "No funds to refund");

        status = Status.Refunded;
        emit Refunded(buyer, amount);

        (bool success, ) = payable(buyer).call{value: amount}("");
        require(success, "ETH refund to buyer failed");
    }
}