// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
contract Escrow is ReentrancyGuard {
    enum EscrowStatus {
        pendingDeposit,
        deposited,
        released,
        refunded
    }

    address public buyer;
    address public seller;
    uint256 public deadline;
    EscrowStatus public status;
    bool public setupDone;

    event Setup(address indexed buyer, address indexed seller, uint256 deadline);
    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed buyer, address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor() {
        // no parameters, no initialization needed here
    }

    function setup() public {
        require(!setupDone, "Setup already done");
        buyer = msg.sender;
        seller = address(0);
        deadline = block.timestamp + 7 days;
        status = EscrowStatus.pendingDeposit;
        setupDone = true;

        emit Setup(buyer, seller, deadline);
    }

    function deposit() public payable nonReentrant {
        require(setupDone, "Setup not done");
        require(msg.sender == buyer, "Only buyer can deposit");
        require(block.timestamp <= deadline, "Deadline passed");
        require(status == EscrowStatus.pendingDeposit, "Deposit not allowed now");
        require(msg.value > 0, "Deposit must be > 0");

        status = EscrowStatus.deposited;

        emit Deposited(msg.sender, msg.value);
    }

    function release() public nonReentrant {
        require(setupDone, "Setup not done");
        require(msg.sender == buyer, "Only buyer can release");
        require(status == EscrowStatus.deposited, "Release not allowed now");
        require(seller != address(0), "Zero address not allowed");

        uint256 amount = address(this).balance;
        status = EscrowStatus.released;

        (bool success, ) = payable(seller).call{value: amount}("");
        require(success, "Transfer failed");

        emit Released(buyer, seller, amount);
    }

    function refund() public nonReentrant {
        require(setupDone, "Setup not done");
        require(msg.sender == buyer, "Only buyer can refund");
        require(block.timestamp > deadline, "Deadline not passed");
        require(status == EscrowStatus.deposited, "Refund not allowed now");
        require(buyer != address(0), "Zero address not allowed");

        uint256 amount = address(this).balance;
        status = EscrowStatus.refunded;

        (bool success, ) = payable(buyer).call{value: amount}("");
        require(success, "Transfer failed");

        emit Refunded(buyer, amount);
    }
}