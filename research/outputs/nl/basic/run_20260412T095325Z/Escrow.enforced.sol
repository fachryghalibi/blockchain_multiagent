// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
contract Escrow is Ownable, ReentrancyGuard {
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

    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed buyer, address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor() Ownable() ReentrancyGuard() {
        buyer = msg.sender;
        status = Status.Created;
        // seller and deadline must be set externally or by other means if needed
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer can call");
        _;
    }

    function deposit() external payable onlyBuyer {
        require(status == Status.Created, "Invalid status");
        require(block.timestamp <= deadline, "Deposit must be done before deadline");
        require(status == Status.Created, "Deposit already done or invalid status");
        require(msg.value > 0, "Must deposit positive amount");

        status = Status.Deposited;
        emit Deposited(buyer, msg.value);
    }

    function release() external onlyBuyer nonReentrant {
        require(status == Status.Deposited, "Release can only be done after deposit and before refund");
        uint256 balance = address(this).balance;
        require(balance > 0, "No funds to release");

        status = Status.Released;
        emit Released(buyer, seller, balance);

        (bool sent, ) = seller.call{value: balance}("");
        require(sent, "Failed to send Ether to seller");
    }

    function refund() external onlyBuyer nonReentrant {
        require(block.timestamp > deadline, "Refund can only be done after deadline");
        require(status == Status.Deposited, "Refund can only be done if funds not released");
        uint256 balance = address(this).balance;
        require(balance > 0, "No funds to refund");

        status = Status.Refunded;
        emit Refunded(buyer, balance);

        (bool sent, ) = buyer.call{value: balance}("");
        require(sent, "Failed to refund Ether to buyer");
    }
}
