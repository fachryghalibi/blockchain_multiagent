// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
contract EscrowSafe is ReentrancyGuard {
    enum EscrowState {
        AWAITING_PAYMENT,
        AWAITING_RELEASE,
        RELEASED,
        REFUNDED
    }

    address public buyer;
    address public seller;
    uint256 public amount;
    uint256 public deadline;
    EscrowState public state;
    bool public locked;

    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed buyer, address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor() {
        // Initialize state variables if needed
        state = EscrowState.AWAITING_PAYMENT;
        locked = false;
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer can call");
        _;
    }

    function deposit() external payable {
        require(state == EscrowState.AWAITING_PAYMENT, "Not awaiting payment");
        require(msg.value > 0, "Must send ETH");
        buyer = msg.sender;
        amount = msg.value;
        state = EscrowState.AWAITING_RELEASE;
        deadline = block.timestamp + 7 days;
        emit Deposited(buyer, amount);
    }

    function releaseFunds() external nonReentrant onlyBuyer {
        require(state == EscrowState.AWAITING_RELEASE, "Funds not awaiting release");
        require(seller != address(0), "Zero address not allowed");
        require(block.timestamp <= deadline, "Deadline passed");

        uint256 payment = amount;
        amount = 0;
        state = EscrowState.RELEASED;

        (bool success, ) = payable(seller).call{value: payment}("");
        require(success, "Transfer failed");

        emit Released(buyer, seller, payment);
    }

    function refund() external nonReentrant onlyBuyer {
        require(state == EscrowState.AWAITING_RELEASE, "Funds not awaiting release");
        require(buyer != address(0), "Zero address not allowed");
        require(block.timestamp > deadline, "Deadline not passed");

        uint256 refundAmount = amount;
        amount = 0;
        state = EscrowState.REFUNDED;

        (bool success, ) = payable(buyer).call{value: refundAmount}("");
        require(success, "Transfer failed");

        emit Refunded(buyer, refundAmount);
    }

    // Setter for seller, only once
    function setSeller(address _seller) external {
        require(seller == address(0), "Seller already set");
        require(_seller != address(0), "Zero address not allowed");
        seller = _seller;
    }
}