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

    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed buyer, address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor() {
        status = Status.Created;
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer");
        _;
    }

    function deposit() external payable onlyBuyer nonReentrant {
        require(status == Status.Created, "Invalid status");
        require(block.timestamp <= deadline, "Deposit must be done before deadline");
        require(block.timestamp <= deadline, "Deposit after deadline");
        require(status == Status.Created, "Already deposited");
        require(msg.value > 0, "Must deposit ETH");

        status = Status.Deposited;
        emit Deposited(msg.sender, msg.value);
    }

    function release() external onlyBuyer nonReentrant {
        require(status == Status.Deposited, "Release only after deposit");
        uint256 balance = address(this).balance;
        require(balance > 0, "No funds to release");
        status = Status.Released;
        emit Released(buyer, seller, balance);
        payable(seller).transfer(balance);
    }

    function refund() external onlyBuyer nonReentrant {
        require(block.timestamp > deadline, "Refund only after deadline");
        require(status == Status.Deposited, "Refund only if not released");
        uint256 balance = address(this).balance;
        require(balance > 0, "No funds to refund");
        status = Status.Refunded;
        emit Refunded(buyer, balance);
        payable(buyer).transfer(balance);
    }
}
