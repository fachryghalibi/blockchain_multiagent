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
        require(block.timestamp <= deadline, "Deadline passed");
        state = EscrowState.RELEASED;
        uint256 payment = amount;
        amount = 0;
        (bool success, ) = seller.call{value: payment}("");
        require(success, "ETH transfer failed");
        emit Released(buyer, seller, payment);
    }

    function refund() external nonReentrant onlyBuyer {
        require(state == EscrowState.AWAITING_RELEASE, "Funds not awaiting release");
        require(block.timestamp > deadline, "Deadline not passed");
        state = EscrowState.REFUNDED;
        uint256 refundAmount = amount;
        amount = 0;
        (bool success, ) = buyer.call{value: refundAmount}("");
        require(success, "ETH refund failed");
        emit Refunded(buyer, refundAmount);
    }

    // Setter for seller, only once
    function setSeller(address _seller) external {
        require(seller == address(0), "Seller already set");
        require(_seller != address(0), "Zero address not allowed");
        seller = _seller;
    }
}
