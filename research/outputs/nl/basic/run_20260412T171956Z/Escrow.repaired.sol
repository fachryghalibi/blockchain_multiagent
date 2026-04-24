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
    uint256 public balance;

    event Setup(address indexed buyer, address indexed seller, uint256 deadline);
    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed buyer, address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer allowed");
        _;
    }

    constructor() {
        status = EscrowStatus.Initialized;
    }

    function setup() public {
        require(status == EscrowStatus.Initialized, "Already setup");
        buyer = msg.sender;
        seller = address(0);
        deadline = block.timestamp + 7 days;
        balance = 0;
        emit Setup(buyer, seller, deadline);
    }

    function deposit(address _seller) external payable onlyBuyer nonReentrant {
        require(status == EscrowStatus.Initialized, "Deposit not allowed");
        require(block.timestamp <= deadline, "Deadline passed");
        require(msg.value > 0, "Deposit must be > 0");
        require(_seller != address(0), "Zero address not allowed");
        seller = _seller;
        balance = msg.value;
        status = EscrowStatus.Deposited;
        emit Deposited(buyer, msg.value);
    }

    function release() external onlyBuyer nonReentrant {
        require(status == EscrowStatus.Deposited, "Release not allowed");
        require(seller != address(0), "Zero address not allowed");
        uint256 amount = balance;
        balance = 0;
        status = EscrowStatus.Released;
        (bool success, ) = payable(seller).call{value: amount}("");
        require(success, "Transfer failed");
        emit Released(buyer, seller, amount);
    }

    function refund() external onlyBuyer nonReentrant {
        require(status == EscrowStatus.Deposited, "Refund not allowed");
        require(block.timestamp <= deadline, "Deadline passed");
        require(buyer != address(0), "Zero address not allowed");
        uint256 amount = balance;
        balance = 0;
        status = EscrowStatus.Refunded;
        (bool success, ) = payable(buyer).call{value: amount}("");
        require(success, "Transfer failed");
        emit Refunded(buyer, amount);
    }
}