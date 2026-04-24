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

    Status public status;
    uint256 public deadline;
    uint256 public balance;

    address public buyer;
    address public seller;

    event StatusChanged(Status newStatus);
    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor() {
        buyer = msg.sender;
        status = Status.Pending;
        deadline = block.timestamp + 7 days;
        balance = 0;
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer can call");
        _;
    }

    function deposit() external payable onlyBuyer {
        require(block.timestamp <= deadline, "Deposit must be done before deadline");
        require(status == Status.Pending, "Deposit already done");
        require(block.timestamp <= deadline, "Deposit deadline passed");
        require(msg.value > 0, "Must send ETH to deposit");

        balance += msg.value;
        status = Status.Deposited;

        emit Deposited(msg.sender, msg.value);
        emit StatusChanged(status);
    }

    function release() external nonReentrant onlyBuyer {
        require(status == Status.Deposited, "Release only after deposit");
        uint256 amount = balance;
        balance = 0;
        status = Status.Released;

        emit Released(seller, amount);
        emit StatusChanged(status);

        (bool success, ) = seller.call{value: amount}("");
        require(success, "ETH transfer to seller failed");
    }

    function refund() external nonReentrant onlyBuyer {
        require(block.timestamp > deadline, "Refund only after deadline");
        require(status == Status.Deposited, "Refund only if funds not released");
        uint256 amount = balance;
        balance = 0;
        status = Status.Refunded;

        emit Refunded(buyer, amount);
        emit StatusChanged(status);

        (bool success, ) = buyer.call{value: amount}("");
        require(success, "ETH refund to buyer failed");
    }

    function setSeller(address _seller) external onlyBuyer {
        require(seller == address(0), "Seller already set");
        require(_seller != address(0), "Invalid seller address");
        seller = _seller;
    }
}
