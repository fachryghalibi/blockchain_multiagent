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
        status = Status.Pending;
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer can call");
        _;
    }

    function deposit() external payable onlyBuyer {
        require(block.timestamp < deadline, "Deposit must be done before deadline");
        require(status == Status.Pending, "Deposit already done");
        require(msg.value > 0, "Must send ETH to deposit");

        status = Status.Deposited;
        emit Deposited(msg.sender, msg.value);
    }

    function release() external nonReentrant onlyBuyer {
        require(status == Status.Deposited, "Release can only be done after deposit and before refund");
        require(seller != address(0), "Seller address not set");

        uint256 amount = address(this).balance;
        status = Status.Released;
        emit Released(msg.sender, seller, amount);

        (bool success, ) = payable(seller).call{value: amount}("");
        require(success, "ETH transfer to seller failed");
    }

    function refund() external nonReentrant onlyBuyer {
        require(block.timestamp >= deadline, "Refund can only be done after deadline");
        require(status == Status.Deposited, "Refund can only be done if funds not released");

        uint256 amount = address(this).balance;
        status = Status.Refunded;
        emit Refunded(msg.sender, amount);

        (bool success, ) = payable(buyer).call{value: amount}("");
        require(success, "ETH refund to buyer failed");
    }

    function setParticipants(address _buyer, address _seller, uint256 _deadline) external {
        require(buyer == address(0) && seller == address(0), "Participants already set");
        require(_buyer != address(0) && _seller != address(0), "Invalid participant address");
        require(_deadline > block.timestamp, "Deadline must be in the future");

        buyer = _buyer;
        seller = _seller;
        deadline = _deadline;
    }
}