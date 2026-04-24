// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
contract Escrow is ReentrancyGuard {
    enum EscrowStatus {
        Initialized,
        Deposited,
        Released,
        Refunded
    }

    address public buyer;
    address public seller;
    uint256 public deadline;
    EscrowStatus public status;

    event Setup(address indexed buyer, address indexed seller, uint256 deadline);
    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed buyer, address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor() {
        status = EscrowStatus.Initialized;
    }

    function setup() public {
        require(status == EscrowStatus.Initialized, "Already setup");
        buyer = msg.sender;
        seller = address(0);
        deadline = block.timestamp + 7 days;
        emit Setup(buyer, seller, deadline);
    }

    function deposit() external payable nonReentrant {
        require(msg.sender == buyer, "Only buyer can deposit");
        require(status == EscrowStatus.Initialized, "Deposit only allowed in Initialized status");
        require(msg.value > 0, "Deposit must be > 0");
        status = EscrowStatus.Deposited;
        emit Deposited(msg.sender, msg.value);
    }

    function release() external nonReentrant {
        require(msg.sender == buyer, "Only buyer can release");
        require(status == EscrowStatus.Deposited, "Release only allowed in Deposited status");
        uint256 amount = address(this).balance;
        require(amount > 0, "No funds to release");
        status = EscrowStatus.Released;
        (bool success, ) = payable(seller).call{value: amount}("");
        require(success, "Transfer failed");
        emit Released(msg.sender, seller, amount);
    }

    function refund() external nonReentrant {
        require(msg.sender == buyer, "Only buyer can refund");
        require(status == EscrowStatus.Deposited, "Refund only allowed in Deposited status");
        require(block.timestamp <= deadline, "Refund deadline passed");
        uint256 amount = address(this).balance;
        require(amount > 0, "No funds to refund");
        status = EscrowStatus.Refunded;
        (bool success, ) = payable(buyer).call{value: amount}("");
        require(success, "Transfer failed");
        emit Refunded(msg.sender, amount);
    }
}