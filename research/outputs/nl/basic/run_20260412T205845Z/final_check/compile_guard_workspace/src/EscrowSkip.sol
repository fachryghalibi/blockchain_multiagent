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
        require(buyer != address(0), "Escrow: buyer not set");
        require(seller != address(0), "Escrow: seller not set");

        state = EscrowState.Deposited;
        emit Deposited(msg.sender, msg.value);
    }

    function release() external nonReentrant {
        require(state == EscrowState.Deposited, "Escrow: not deposited");
        require(msg.sender == buyer, "Escrow: only buyer can release");
        require(seller != address(0), "Escrow: seller zero address");
        uint256 balance = address(this).balance;
        require(balance > 0, "Escrow: no funds");

        state = EscrowState.Released;
        emit Released(seller, balance);

        (bool success, ) = payable(seller).call{value: balance}("");
        require(success, "Transfer failed");
    }

    function refund() external nonReentrant {
        require(state == EscrowState.Deposited, "Escrow: not deposited");
        require(msg.sender == seller, "Escrow: only seller can refund");
        require(block.timestamp >= deadline, "Escrow: deadline not reached");
        require(buyer != address(0), "Escrow: buyer zero address");
        uint256 balance = address(this).balance;
        require(balance > 0, "Escrow: no funds");

        state = EscrowState.Refunded;
        emit Refunded(buyer, balance);

        (bool success, ) = payable(buyer).call{value: balance}("");
        require(success, "Transfer failed");
    }

    function setBuyer(address _buyer) external {
        require(buyer == address(0), "Escrow: buyer already set");
        require(_buyer != address(0), "Escrow: buyer zero address");
        buyer = _buyer;
        emit BuyerSet(_buyer);
    }

    function setSeller(address _seller) external {
        require(seller == address(0), "Escrow: seller already set");
        require(_seller != address(0), "Escrow: seller zero address");
        seller = _seller;
        emit SellerSet(_seller);
    }

    function setDeadline(uint256 _deadline) external {
        require(deadline == 0, "Escrow: deadline already set");
        require(_deadline > block.timestamp, "Escrow: deadline in past");
        deadline = _deadline;
        emit DeadlineSet(_deadline);
    }
}