// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
contract Escrow is Ownable, ReentrancyGuard {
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
    uint256 public balance;

    event Setup(address indexed buyer, address indexed seller, uint256 deadline);
    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed buyer, address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor() Ownable(msg.sender) {
        status = EscrowStatus.Initialized;
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer can call");
        _;
    }

    function setup() public {
        require(status == EscrowStatus.Initialized, "Already setup");
        buyer = msg.sender;
        seller = address(0);
        deadline = block.timestamp + 7 days;
        balance = 0;
        status = EscrowStatus.Initialized;
        emit Setup(buyer, seller, deadline);
    }

    function deposit() external payable onlyBuyer nonReentrant {
        require(status == EscrowStatus.Initialized, "Deposit not allowed");
        require(block.timestamp <= deadline, "Deadline passed");
        require(msg.value > 0, "Must deposit positive amount");

        balance += msg.value;
        status = EscrowStatus.Deposited;

        emit Deposited(msg.sender, msg.value);
    }

    function release() external onlyBuyer nonReentrant {
        require(status == EscrowStatus.Deposited, "Release not allowed");
        uint256 amount = balance;
        require(amount > 0, "No balance to release");

        // Checks-effects-interactions pattern
        status = EscrowStatus.Released;
        balance = 0;

        (bool success, ) = payable(seller).call{value: amount}("");
        require(success, "Transfer failed");

        emit Released(msg.sender, seller, amount);
    }

    function refund() external onlyBuyer nonReentrant {
        require(status == EscrowStatus.Deposited, "Refund not allowed");
        require(block.timestamp > deadline, "Deadline not passed");
        uint256 amount = balance;
        require(amount > 0, "No balance to refund");

        // Checks-effects-interactions pattern
        status = EscrowStatus.Refunded;
        balance = 0;

        (bool success, ) = payable(buyer).call{value: amount}("");
        require(success, "Transfer failed");

        emit Refunded(msg.sender, amount);
    }
}