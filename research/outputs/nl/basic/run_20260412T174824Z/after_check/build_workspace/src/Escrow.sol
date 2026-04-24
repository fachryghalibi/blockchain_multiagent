// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
contract Escrow is Ownable, ReentrancyGuard {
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

    event Setup(address indexed buyer, address indexed seller, uint256 deadline);
    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed buyer, address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor() Ownable(msg.sender) {
        status = EscrowStatus.Initialized;
    }

    function setup(address _buyer, address _seller) public onlyOwner {
        require(status == EscrowStatus.Initialized, "Escrow: already setup");
        require(_buyer != address(0), "Zero address not allowed");
        require(_seller != address(0), "Zero address not allowed");
        buyer = _buyer;
        seller = _seller;
        deadline = block.timestamp + 7 days;
        emit Setup(buyer, seller, deadline);
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Escrow: caller is not buyer");
        _;
    }

    function deposit() external payable onlyBuyer nonReentrant {
        require(status == EscrowStatus.Initialized, "Escrow: deposit not allowed");
        require(block.timestamp < deadline, "Escrow: deadline passed");
        require(msg.value > 0, "Escrow: deposit must be > 0");

        status = EscrowStatus.Deposited;
        emit Deposited(msg.sender, msg.value);
    }

    function release() external onlyBuyer nonReentrant {
        require(status == EscrowStatus.Deposited, "Escrow: release not allowed");
        require(seller != address(0), "Zero address not allowed");
        uint256 balance = address(this).balance;
        require(balance > 0, "Escrow: no funds to release");

        status = EscrowStatus.Released;
        (bool success, ) = payable(seller).call{value: balance}("");
        require(success, "Transfer failed");
        emit Released(msg.sender, seller, balance);
    }

    function refund() external onlyBuyer nonReentrant {
        require(status == EscrowStatus.Deposited, "Escrow: refund not allowed");
        require(block.timestamp < deadline, "Escrow: deadline passed");
        require(status != EscrowStatus.Released, "Escrow: already released");
        require(buyer != address(0), "Zero address not allowed");

        uint256 balance = address(this).balance;
        require(balance > 0, "Escrow: no funds to refund");

        status = EscrowStatus.Refunded;
        (bool success, ) = payable(buyer).call{value: balance}("");
        require(success, "Transfer failed");
        emit Refunded(msg.sender, balance);
    }
}