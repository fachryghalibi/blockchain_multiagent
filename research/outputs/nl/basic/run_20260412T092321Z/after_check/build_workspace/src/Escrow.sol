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
    uint256 public balance;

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
        require(block.timestamp <= deadline, "Deposit must be done before deadline");
        require(status == Status.Pending, "Deposit already done");
        require(msg.value > 0, "Must deposit positive amount");

        balance = msg.value;
        status = Status.Deposited;

        emit Deposited(msg.sender, msg.value);
    }

    function release() external nonReentrant onlyBuyer {
        require(seller != address(0), "Zero address not allowed");
        require(status == Status.Deposited, "Release can only be done after deposit and before refund");
        require(block.timestamp <= deadline, "Release must be before refund");

        uint256 amount = balance;
        balance = 0;
        status = Status.Released;

        (bool sent, ) = seller.call{value: amount}("");
        require(sent, "Failed to send Ether");

        emit Released(msg.sender, seller, amount);
    }

    function refund() external nonReentrant onlyBuyer {
        require(buyer != address(0), "Zero address not allowed");
        require(block.timestamp > deadline, "Refund can only be done after deadline");
        require(status == Status.Deposited, "Refund only if funds not released");

        uint256 amount = balance;
        balance = 0;
        status = Status.Refunded;

        (bool sent, ) = buyer.call{value: amount}("");
        require(sent, "Failed to send Ether");

        emit Refunded(msg.sender, amount);
    }

    function setBuyer(address _buyer) external {
        require(buyer == address(0), "Buyer already set");
        require(_buyer != address(0), "Zero address not allowed");
        buyer = _buyer;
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