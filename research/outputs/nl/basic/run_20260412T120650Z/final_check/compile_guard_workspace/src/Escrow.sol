// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Address} from "@openzeppelin/contracts/utils/Address.sol";

contract Escrow is ReentrancyGuard {
    using Address for address payable;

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
        buyer = address(0);
        seller = address(0);
        deadline = 0;
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer");
        _;
    }

    function deposit() external payable onlyBuyer nonReentrant {
        require(status == Status.Created, "Invalid status");
        require(block.timestamp <= deadline, "Deposit after deadline");
        require(msg.value > 0, "Must deposit ETH");

        status = Status.Deposited;
        emit Deposited(msg.sender, msg.value);
    }

    function release() external onlyBuyer nonReentrant {
        require(status == Status.Deposited, "Release only after deposit");
        require(seller != address(0), "Invalid seller address");
        uint256 balance = address(this).balance;
        require(balance > 0, "No funds to release");

        status = Status.Released;
        emit Released(buyer, seller, balance);

        payable(seller).sendValue(balance);
    }

    function refund() external onlyBuyer nonReentrant {
        require(block.timestamp > deadline, "Refund only after deadline");
        require(status == Status.Deposited, "Refund only if not released");
        require(buyer != address(0), "Invalid buyer address");
        uint256 balance = address(this).balance;
        require(balance > 0, "No funds to refund");

        status = Status.Refunded;
        emit Refunded(buyer, balance);

        payable(buyer).sendValue(balance);
    }
}