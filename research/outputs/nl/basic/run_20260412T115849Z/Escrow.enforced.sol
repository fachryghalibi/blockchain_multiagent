// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
contract Escrow is ReentrancyGuard {
    enum Status {
        Created,
        Deposited,
        Released,
        Refunded
    }

    address public buyer;
    address public seller;
    uint256 public deadline;
    Status public status;
    uint256 public balance;

    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed buyer, address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor() {
        status = Status.Created;
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer can call");
        _;
    }

    function deposit() external payable nonReentrant {
        require(status == Status.Created, "Deposit already done or invalid state");
        require(block.timestamp <= deadline, "Deposit after deadline");
        require(msg.value > 0, "Deposit must be > 0");

        buyer = msg.sender;
        balance = msg.value;
        status = Status.Deposited;

        emit Deposited(buyer, msg.value);
    }

    function release() external onlyBuyer nonReentrant {
        require(status == Status.Deposited, "Release only after deposit");
        require(seller != address(0), "Seller not set");

        uint256 amount = balance;
        balance = 0;
        status = Status.Released;

        (bool sent, ) = seller.call{value: amount}("");
        require(sent, "ETH transfer failed");

        emit Released(buyer, seller, amount);
    }

    function refund() external onlyBuyer nonReentrant {
        require(block.timestamp > deadline, "Refund only after deadline");
        require(status == Status.Deposited, "Refund only if not released");

        uint256 amount = balance;
        balance = 0;
        status = Status.Refunded;

        (bool sent, ) = buyer.call{value: amount}("");
        require(sent, "ETH transfer failed");

        emit Refunded(buyer, amount);
    }

    function setSeller(address _seller) external {
        require(seller == address(0), "Seller already set");
        seller = _seller;
    }

    function setDeadline(uint256 _deadline) external {
        require(deadline == 0, "Deadline already set");
        deadline = _deadline;
    }
}
