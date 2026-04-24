// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
contract Escrow is ReentrancyGuard {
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

    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor() {
        status = Status.PendingDeposit;
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer can call");
        _;
    }

    function deposit() external payable onlyBuyer {
        require(block.timestamp <= deadline, "Deposit must be done before deadline");
        require(status == Status.PendingDeposit, "Deposit already done");
        require(msg.value > 0, "Must send ETH to deposit");

        status = Status.Deposited;
        emit Deposited(msg.sender, msg.value);
    }

    function release() external onlyBuyer nonReentrant {
        require(status == Status.Deposited, "Release can only be done after deposit");

        uint256 balance = address(this).balance;
        require(balance > 0, "No funds to release");

        status = Status.Released;
        emit Released(seller, balance);

        (bool success, ) = seller.call{value: balance}("");
        require(success, "ETH transfer to seller failed");
    }

    function refund() external onlyBuyer nonReentrant {
        require(block.timestamp > deadline, "Refund can only be done after deadline");
        require(status == Status.Deposited, "Refund can only be done if funds not released");

        uint256 balance = address(this).balance;
        require(balance > 0, "No funds to refund");

        status = Status.Refunded;
        emit Refunded(buyer, balance);

        (bool success, ) = buyer.call{value: balance}("");
        require(success, "ETH refund to buyer failed");
    }

    // Functions to set buyer, seller, and deadline for initialization
    // These are not specified in the spec but needed to set roles and deadline
    // Assuming these are set once by the deployer or via external calls before usage

    function setBuyer(address _buyer) external {
        require(buyer == address(0), "Buyer already set");
        buyer = _buyer;
    }

    function setSeller(address _seller) external {
        require(seller == address(0), "Seller already set");
        seller = _seller;
    }

    function setDeadline(uint256 _deadline) external {
        require(deadline == 0, "Deadline already set");
        deadline = _deadline;
    }
}
