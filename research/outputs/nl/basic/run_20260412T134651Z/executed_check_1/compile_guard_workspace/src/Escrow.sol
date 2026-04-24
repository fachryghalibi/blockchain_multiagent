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
    uint256 public deadline = 0;
    Status public status = Status.Created;
    uint256 public balance = 0;

    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed buyer, address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor() {
        // status initialized inline
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer can call");
        _;
    }

    function setParticipants(address _buyer, address _seller, uint256 _deadline) external {
        require(buyer == address(0) && seller == address(0), "Participants already set");
        require(_buyer != address(0), "Zero address not allowed for buyer");
        require(_seller != address(0), "Zero address not allowed for seller");
        require(_deadline > block.timestamp, "Deadline must be in the future");
        buyer = _buyer;
        seller = _seller;
        deadline = _deadline;
    }

    function deposit() external payable onlyBuyer {
        require(status == Status.Created, "Invalid status");
        require(block.timestamp <= deadline, "Deposit must be done before deadline");
        require(msg.value > 0, "Deposit amount must be > 0");

        balance = msg.value;
        status = Status.Deposited;
        emit Deposited(msg.sender, msg.value);
    }

    function release() external nonReentrant onlyBuyer {
        require(status == Status.Deposited, "Release can only be done after deposit and before refund");
        require(balance > 0, "No balance to release");
        require(seller != address(0), "Zero address not allowed for seller");

        status = Status.Released;

        uint256 amount = balance;
        balance = 0;

        payable(seller).transfer(amount);

        emit Released(msg.sender, seller, amount);
    }

    function refund() external nonReentrant onlyBuyer {
        require(block.timestamp > deadline, "Refund can only be done after deadline");
        require(status == Status.Deposited, "Refund can only be done if funds not released");
        require(balance > 0, "No balance to refund");
        require(buyer != address(0), "Zero address not allowed for buyer");

        status = Status.Refunded;

        uint256 amount = balance;
        balance = 0;

        payable(buyer).transfer(amount);

        emit Refunded(msg.sender, amount);
    }
}