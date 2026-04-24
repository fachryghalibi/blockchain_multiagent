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

    address public buyer;
    address public seller;
    uint256 public deadline;
    EscrowState public state;

    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor() {
        buyer = address(0);
        seller = address(0);
        deadline = 0;
        state = EscrowState.Pending;
    }

    function deposit() external payable {
        require(state == EscrowState.Pending, "Escrow: not pending");
        require(msg.value > 0, "Escrow: zero deposit");
        buyer = msg.sender;
        state = EscrowState.Deposited;
        emit Deposited(buyer, msg.value);
    }

    function release() external nonReentrant {
        require(state == EscrowState.Deposited, "Escrow: not deposited");
        require(msg.sender == buyer, "Escrow: only buyer can release");
        require(seller != address(0), "Escrow: seller not set");
        state = EscrowState.Released;
        uint256 amount = address(this).balance;
        emit Released(seller, amount);
        (bool success, ) = seller.call{value: amount}("");
        require(success, "Escrow: release transfer failed");
    }

    function refund() external nonReentrant {
        require(state == EscrowState.Deposited, "Escrow: not deposited");
        require(msg.sender == seller, "Escrow: only seller can refund");
        require(buyer != address(0), "Escrow: buyer not set");
        require(block.timestamp > deadline, "Escrow: deadline not passed");
        state = EscrowState.Refunded;
        uint256 amount = address(this).balance;
        emit Refunded(buyer, amount);
        (bool success, ) = buyer.call{value: amount}("");
        require(success, "Escrow: refund transfer failed");
    }
}
