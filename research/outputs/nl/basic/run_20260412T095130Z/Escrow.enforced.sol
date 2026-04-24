// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
contract Escrow is Ownable, ReentrancyGuard {
    enum Status {
        PendingDeposit,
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

    constructor() Ownable() ReentrancyGuard() {
        buyer = msg.sender;
        status = Status.PendingDeposit;
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer can call");
        _;
    }

    function deposit() external payable onlyBuyer {
        require(block.timestamp < deadline, "Deposit after deadline not allowed");
        require(status == Status.PendingDeposit, "Deposit not allowed in current status");
        require(msg.value > 0, "Deposit amount must be greater than zero");

        balance += msg.value;
        status = Status.Deposited;

        emit Deposited(msg.sender, msg.value);
    }

    function release() external onlyBuyer nonReentrant {
        require(status == Status.Deposited, "Release allowed only after deposit");
        require(balance > 0, "No balance to release");
        require(seller != address(0), "Seller address not set");

        uint256 amount = balance;
        balance = 0;
        status = Status.Released;

        emit Released(buyer, seller, amount);

        (bool success, ) = seller.call{value: amount}("");
        require(success, "ETH transfer to seller failed");
    }

    function refund() external onlyBuyer nonReentrant {
        require(block.timestamp >= deadline, "Refund allowed only after deadline");
        require(status == Status.Deposited, "Refund allowed only if funds not released");
        require(balance > 0, "No balance to refund");

        uint256 amount = balance;
        balance = 0;
        status = Status.Refunded;

        emit Refunded(buyer, amount);

        (bool success, ) = buyer.call{value: amount}("");
        require(success, "ETH refund to buyer failed");
    }

    function setSeller(address _seller) external onlyOwner {
        require(_seller != address(0), "Invalid seller address");
        seller = _seller;
    }

    function setDeadline(uint256 _deadline) external onlyOwner {
        require(_deadline > block.timestamp, "Deadline must be in the future");
        deadline = _deadline;
    }
}
