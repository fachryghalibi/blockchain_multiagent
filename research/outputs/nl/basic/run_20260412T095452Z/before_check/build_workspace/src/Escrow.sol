// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
contract Escrow is Ownable, ReentrancyGuard {
    enum Status {
        PendingDeposit,
        Deposited,
        Released,
        Refunded
    }

    address public buyer;
    address public seller;
    uint256 public deadline;
    Status public status;
    uint256 public balance;

    event StatusChanged(Status indexed oldStatus, Status indexed newStatus);
    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed buyer, address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor() Ownable(msg.sender) {
        status = Status.PendingDeposit;
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer can call");
        _;
    }

    function setParticipants(address _buyer, address _seller, uint256 _deadline) external onlyOwner {
        require(buyer == address(0) && seller == address(0), "Participants already set");
        require(_buyer != address(0) && _seller != address(0), "Invalid addresses");
        require(_deadline > block.timestamp, "Deadline must be in the future");
        buyer = _buyer;
        seller = _seller;
        deadline = _deadline;
    }

    function deposit() external payable onlyBuyer nonReentrant {
        require(status == Status.PendingDeposit, "Deposit already made or escrow closed");
        require(block.timestamp <= deadline, "Deposit after deadline not allowed");
        require(msg.value > 0, "Deposit must be greater than zero");

        uint256 oldBalance = balance;
        Status oldStatus = status;

        balance += msg.value;
        status = Status.Deposited;

        emit Deposited(msg.sender, msg.value);
        emit StatusChanged(oldStatus, status);
    }

    function release() external onlyBuyer nonReentrant {
        require(status == Status.Deposited, "Release only after deposit");
        require(balance > 0, "No balance to release");

        uint256 amount = balance;
        address payable to = payable(seller);

        Status oldStatus = status;
        balance = 0;
        status = Status.Released;

        emit StatusChanged(oldStatus, status);
        emit Released(buyer, seller, amount);

        (bool sent, ) = to.call{value: amount}("");
        require(sent, "Failed to send Ether to seller");
    }

    function refund() external onlyBuyer nonReentrant {
        require(block.timestamp > deadline, "Refund only after deadline");
        require(status == Status.Deposited, "Refund only if not released");
        require(balance > 0, "No balance to refund");

        uint256 amount = balance;
        address payable to = payable(buyer);

        Status oldStatus = status;
        balance = 0;
        status = Status.Refunded;

        emit StatusChanged(oldStatus, status);
        emit Refunded(buyer, amount);

        (bool sent, ) = to.call{value: amount}("");
        require(sent, "Failed to refund Ether to buyer");
    }
}
