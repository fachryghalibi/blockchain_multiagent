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

    function deposit() external payable nonReentrant {
        require(status == Status.Created, "Invalid status");
        require(block.timestamp <= deadline, "Deposit must be done before deadline");
        require(msg.value > 0, "Must send ETH to deposit");
        require(msg.sender != address(0), "Zero address not allowed");
        buyer = msg.sender;
        status = Status.Deposited;
        emit Deposited(buyer, msg.value);
    }

    function release() external onlyBuyer nonReentrant {
        require(status == Status.Deposited, "Release can only be done after deposit and before refund");
        require(seller != address(0), "Seller address not set");
        uint256 balance = address(this).balance;
        require(balance > 0, "No funds to release");

        // Checks-effects-interactions pattern
        status = Status.Released;
        emit Released(buyer, seller, balance);

        (bool success, ) = seller.call{value: balance}("");
        require(success, "Transfer failed");
    }

    function refund() external onlyBuyer nonReentrant {
        require(block.timestamp > deadline, "Refund can only be done after deadline");
        require(status == Status.Deposited, "Refund can only be done if funds not released");
        uint256 balance = address(this).balance;
        require(balance > 0, "No funds to refund");

        // Checks-effects-interactions pattern
        status = Status.Refunded;
        emit Refunded(buyer, balance);

        (bool success, ) = buyer.call{value: balance}("");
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