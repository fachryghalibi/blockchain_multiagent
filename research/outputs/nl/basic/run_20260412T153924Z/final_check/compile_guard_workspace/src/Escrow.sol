// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
contract Escrow is Ownable, ReentrancyGuard {
    enum EscrowStatus {
        Pending,
        Released,
        Refunded
    }

    address public buyer;
    address public seller;
    uint256 public deadline;
    EscrowStatus public status;
    uint256 public balance;

    bool private _setupDone;

    event Setup(address indexed buyer, address indexed seller, uint256 deadline);
    event Deposit(address indexed buyer, uint256 amount);
    event Release(address indexed buyer, uint256 amount);
    event Refund(address indexed buyer, uint256 amount);

    constructor() Ownable(msg.sender) {
        status = EscrowStatus.Pending;
        balance = 0;
        _setupDone = false;
    }

    function setup() public {
        require(!_setupDone, "Setup already done");
        require(balance == 0, "Cannot setup after deposit");

        buyer = msg.sender;
        require(buyer != address(0), "Zero address not allowed");
        seller = address(0);
        deadline = 0;
        status = EscrowStatus.Pending;

        _setupDone = true;

        emit Setup(buyer, seller, deadline);
    }

    function deposit() external payable nonReentrant {
        require(msg.sender == buyer, "Only buyer can deposit");
        require(_setupDone, "Setup not done");
        require(status == EscrowStatus.Pending, "Escrow not pending");
        require(msg.value > 0, "Deposit must be > 0");

        balance += msg.value;

        emit Deposit(msg.sender, msg.value);
    }

    function release() external nonReentrant {
        require(msg.sender == buyer, "Only buyer can release");
        require(status == EscrowStatus.Pending, "Escrow not pending");
        require(balance > 0, "No balance to release");
        require(seller != address(0), "Zero address not allowed");

        uint256 amount = balance;
        balance = 0;
        status = EscrowStatus.Released;

        (bool success, ) = payable(seller).call{value: amount}("");
        require(success, "Transfer failed");

        emit Release(msg.sender, amount);
    }

    function refund() external nonReentrant {
        require(msg.sender == buyer, "Only buyer can refund");
        require(status == EscrowStatus.Pending, "Escrow not pending");
        require(balance > 0, "No balance to refund");
        require(buyer != address(0), "Zero address not allowed");

        uint256 amount = balance;
        balance = 0;
        status = EscrowStatus.Refunded;

        (bool success, ) = payable(buyer).call{value: amount}("");
        require(success, "Transfer failed");

        emit Refund(msg.sender, amount);
    }
}