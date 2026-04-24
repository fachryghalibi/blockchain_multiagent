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
        require(msg.sender == buyer, "Only buyer can call");
        _;
    }

    function deposit() external payable onlyBuyer {
        require(status == Status.Created, "Invalid status");
        require(block.timestamp <= deadline, "Deposit must be done before deadline");
        require(status == Status.Created, "Deposit already done or invalid status");
        require(msg.value > 0, "Must send ETH to deposit");

        status = Status.Deposited;
        emit Deposited(msg.sender, msg.value);
    }

    function release() external nonReentrant onlyBuyer {
        require(status == Status.Deposited, "Release can only be done after deposit");
        uint256 balance = address(this).balance;
        require(balance > 0, "No funds to release");
        status = Status.Released;
        emit Released(buyer, seller, balance);
        (bool success, ) = seller.call{value: balance}("");
        require(success, "ETH transfer to seller failed");
    }

    function refund() external nonReentrant onlyBuyer {
        require(block.timestamp > deadline, "Refund can only be done after deadline");
        require(status == Status.Deposited, "Refund can only be done if not released");
        uint256 balance = address(this).balance;
        require(balance > 0, "No funds to refund");
        status = Status.Refunded;
        emit Refunded(buyer, balance);
        (bool success, ) = buyer.call{value: balance}("");
        require(success, "ETH refund to buyer failed");
    }

    function initialize(address _buyer, address _seller, uint256 _deadline) external {
        require(buyer == address(0) && seller == address(0) && deadline == 0, "Already initialized");
        require(_buyer != address(0) && _seller != address(0), "Invalid addresses");
        require(_deadline > block.timestamp, "Deadline must be in the future");
        buyer = _buyer;
        seller = _seller;
        deadline = _deadline;
    }
}
