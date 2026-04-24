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

    function deposit() external payable nonReentrant {
        require(status == Status.Created, "Invalid status");
        require(block.timestamp <= deadline, "Deposit must be done before deadline");
        require(buyer == address(0) || msg.sender == buyer, "Only buyer");
        require(msg.value > 0, "Must send ETH");

        if (buyer == address(0)) {
            buyer = msg.sender;
            require(buyer != address(0), "Zero address not allowed");
        }
        status = Status.Deposited;
        emit Deposited(buyer, msg.value);
    }

    function release() external nonReentrant onlyBuyer {
        require(status == Status.Deposited, "Release only after deposit");
        require(seller != address(0), "Seller not set");

        uint256 balance = address(this).balance;
        require(balance > 0, "No funds to release");

        status = Status.Released;
        emit Released(buyer, seller, balance);

        (bool success, ) = payable(seller).call{value: balance}("");
        require(success, "Transfer failed");
    }

    function refund() external nonReentrant onlyBuyer {
        require(block.timestamp > deadline, "Refund only after deadline");
        require(status == Status.Deposited, "Refund only if not released");

        uint256 balance = address(this).balance;
        require(balance > 0, "No funds to refund");
        require(buyer != address(0), "Zero address not allowed");

        status = Status.Refunded;
        emit Refunded(buyer, balance);

        (bool success, ) = payable(buyer).call{value: balance}("");
        require(success, "Transfer failed");
    }

    function setSeller(address _seller) external {
        require(seller == address(0), "Seller already set");
        require(_seller != address(0), "Zero address not allowed");
        seller = _seller;
    }

    function setDeadline(uint256 _deadline) external {
        require(deadline == 0, "Deadline already set");
        deadline = _deadline;
    }
}