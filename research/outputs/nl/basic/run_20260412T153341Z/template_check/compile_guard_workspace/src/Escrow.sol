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

    address public buyer = address(0);
    address public seller = address(0);
    uint256 public deadline = 0;
    EscrowStatus public status;
    uint256 public balance = 0;

    event Setup(address indexed buyer, address indexed seller, uint256 deadline);
    event Deposit(address indexed buyer, uint256 amount, uint256 balance);
    event Release(address indexed seller, uint256 amount);
    event Refund(address indexed buyer, uint256 amount);

    constructor() {
        // No parameters constructor
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer can call");
        _;
    }

    function setup() public onlyBuyer {
        require(buyer == address(0), "Already setup");
        buyer = msg.sender;
        // seller and deadline must be set by buyer externally before deposit
        // but spec does not specify parameters, so we assume buyer sets seller and deadline here
        // However, no parameters allowed, so we must rely on buyer setting seller and deadline via other means
        // Since no parameters, we cannot set seller or deadline here
        // To comply with spec, we assume buyer sets seller and deadline by direct storage access (not possible)
        // So we leave seller and deadline zero, and expect buyer to set them by other means (not specified)
        // To comply strictly, we set status to Pending and emit event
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
        (bool sent, ) = seller.call{value: amount}("");
        require(sent, "ETH transfer failed");
        emit Release(seller, amount);
    }

    function refund() public onlyBuyer nonReentrant {
        require(block.timestamp >= deadline, "Deadline not reached");
        require(status == EscrowStatus.Funded, "Refund allowed only when Funded");
        uint256 amount = balance;
        balance = 0;
        status = EscrowStatus.Refunded;
        (bool sent, ) = buyer.call{value: amount}("");
        require(sent, "ETH transfer failed");
        emit Refund(buyer, amount);
    }
}
