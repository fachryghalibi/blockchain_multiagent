// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
contract EscrowSkip is ReentrancyGuard {
    enum EscrowState {
        Pending,
        Deposited,
        Released,
        Refunded
    }

    address public buyer = address(0);
    address public seller = address(0);
    uint256 public deadline = 0;
    EscrowState public state;

    event BuyerSet(address indexed buyer);
    event SellerSet(address indexed seller);
    event DeadlineSet(uint256 deadline);
    event Deposited(address indexed sender, uint256 amount);
    event Released(address indexed to, uint256 amount);
    event Refunded(address indexed to, uint256 amount);

    constructor() {
        state = EscrowState.Pending;
    }

    function deposit() external payable {
        require(state == EscrowState.Pending, "Escrow: not pending");
        require(msg.value > 0, "Escrow: zero deposit");
        buyer = msg.sender;
        require(buyer != address(0), "Zero address not allowed");
        state = EscrowState.Deposited;
        emit BuyerSet(buyer);
        emit Deposited(msg.sender, msg.value);
    }

    function release() external nonReentrant {
        require(state == EscrowState.Deposited, "Escrow: not deposited");
        require(msg.sender == buyer, "Escrow: only buyer can release");
        require(seller != address(0), "Zero address not allowed");
        state = EscrowState.Released;
        uint256 amount = address(this).balance;
        emit Released(seller, amount);
        (bool success, ) = payable(seller).call{value: amount}("");
        require(success, "Transfer failed");
    }

    function refund() external nonReentrant {
        require(state == EscrowState.Deposited, "Escrow: not deposited");
        require(msg.sender == seller, "Escrow: only seller can refund");
        require(buyer != address(0), "Zero address not allowed");
        require(block.timestamp >= deadline, "Escrow: deadline not reached");
        state = EscrowState.Refunded;
        uint256 amount = address(this).balance;
        emit Refunded(buyer, amount);
        (bool success, ) = payable(buyer).call{value: amount}("");
        require(success, "Transfer failed");
    }
}