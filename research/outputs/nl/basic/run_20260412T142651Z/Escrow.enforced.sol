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

    event StatusChanged(Status indexed newStatus);
    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor() Ownable() ReentrancyGuard() {
        buyer = msg.sender;
        status = Status.PendingDeposit;
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer can call");
        _;
    }

    modifier onlySeller() {
        require(msg.sender == seller, "Only seller can call");
        _;
    }

    function setSeller(address _seller) external onlyBuyer {
        require(seller == address(0), "Seller already set");
        require(_seller != address(0), "Invalid seller address");
        seller = _seller;
    }

    function setDeadline(uint256 _deadline) external onlyBuyer {
        require(deadline == 0, "Deadline already set");
        require(_deadline > block.timestamp, "Deadline must be future");
        deadline = _deadline;
    }

    function deposit() external payable onlyBuyer nonReentrant {
        require(block.timestamp <= deadline, "Deposit must be done before deadline");
        require(status == Status.PendingDeposit, "Deposit already done");
        require(block.timestamp <= deadline, "Deposit after deadline");
        require(msg.value > 0, "Deposit must be > 0");

        balance += msg.value;
        status = Status.Deposited;

        emit Deposited(msg.sender, msg.value);
        emit StatusChanged(status);
    }

    function release() external onlyBuyer nonReentrant {
        require(status == Status.Deposited, "Release only after deposit");
        require(seller != address(0), "Seller not set");
        uint256 amount = balance;
        balance = 0;
        status = Status.Released;

        (bool sent, ) = seller.call{value: amount}("");
        require(sent, "ETH transfer failed");

        emit Released(seller, amount);
        emit StatusChanged(status);
    }

    function refund() external onlyBuyer nonReentrant {
        require(status == Status.Deposited, "Refund only after deposit");
        require(block.timestamp > deadline, "Refund only after deadline");
        require(status != Status.Released, "Already released");

        uint256 amount = balance;
        balance = 0;
        status = Status.Refunded;

        (bool sent, ) = buyer.call{value: amount}("");
        require(sent, "ETH transfer failed");

        emit Refunded(buyer, amount);
        emit StatusChanged(status);
    }
}
