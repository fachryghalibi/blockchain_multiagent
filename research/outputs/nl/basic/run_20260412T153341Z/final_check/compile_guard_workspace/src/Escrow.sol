// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
contract Escrow is ReentrancyGuard {
    enum EscrowStatus {
        Pending,
        Funded,
        Released,
        Refunded
    }

    address public buyer;
    address public seller;
    uint256 public deadline;
    EscrowStatus public status;
    uint256 public balance;

    event Setup(address indexed buyer, address indexed seller, uint256 deadline);
    event Deposit(address indexed buyer, uint256 amount, uint256 balance);
    event Release(address indexed seller, uint256 amount);
    event Refund(address indexed buyer, uint256 amount);

    constructor() {
        buyer = address(0);
        seller = address(0);
        deadline = 0;
        status = EscrowStatus.Pending;
        balance = 0;
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer can call");
        _;
    }

    function setup(address _seller, uint256 _deadline) public {
        require(buyer == address(0), "Already setup");
        require(msg.sender != address(0), "Zero address not allowed");
        require(_seller != address(0), "Zero address not allowed");
        require(_deadline > block.timestamp, "Deadline must be in future");
        buyer = msg.sender;
        seller = _seller;
        deadline = _deadline;
        status = EscrowStatus.Pending;
        emit Setup(buyer, seller, deadline);
    }

    function deposit() public payable onlyBuyer nonReentrant {
        require(block.timestamp < deadline, "Deadline passed");
        require(
            status == EscrowStatus.Pending || status == EscrowStatus.Funded,
            "Deposit not allowed in current status"
        );
        balance += msg.value;
        if (status == EscrowStatus.Pending) {
            status = EscrowStatus.Funded;
        }
        emit Deposit(msg.sender, msg.value, balance);
    }

    function release() public onlyBuyer nonReentrant {
        require(status == EscrowStatus.Funded, "Release allowed only when Funded");
        require(seller != address(0), "Seller not set");
        uint256 amount = balance;
        balance = 0;
        status = EscrowStatus.Released;
        (bool success, ) = payable(seller).call{value: amount}("");
        require(success, "Transfer failed");
        emit Release(seller, amount);
    }

    function refund() public onlyBuyer nonReentrant {
        require(block.timestamp >= deadline, "Deadline not reached");
        require(status == EscrowStatus.Funded, "Refund allowed only when Funded");
        require(buyer != address(0), "Buyer not set");
        uint256 amount = balance;
        balance = 0;
        status = EscrowStatus.Refunded;
        (bool success, ) = payable(buyer).call{value: amount}("");
        require(success, "Transfer failed");
        emit Refund(buyer, amount);
    }
}