// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
contract Escrow is Ownable, ReentrancyGuard {
    enum State {
        AWAITING_PAYMENT,
        AWAITING_DELIVERY,
        COMPLETE,
        REFUNDED
    }

    address public buyer;
    address public seller;
    uint256 public deadline;
    uint256 public amount;
    State public state;

    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed buyer, address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor() Ownable(msg.sender) ReentrancyGuard() {
        require(msg.sender != address(0), "Zero address not allowed");
        buyer = msg.sender;
        state = State.AWAITING_PAYMENT;
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer can call");
        _;
    }

    function deposit() external payable onlyBuyer nonReentrant {
        require(state == State.AWAITING_PAYMENT, "Already deposited");
        require(msg.value > 0, "Must send ETH");
        amount = msg.value;
        deadline = block.timestamp + 7 days;
        state = State.AWAITING_DELIVERY;
        emit Deposited(msg.sender, msg.value);
    }

    function release() external onlyBuyer nonReentrant {
        require(state == State.AWAITING_DELIVERY, "Cannot release now");
        require(seller != address(0), "Zero address not allowed");
        uint256 value = amount;
        amount = 0;
        state = State.COMPLETE;
        (bool success, ) = payable(seller).call{value: value}("");
        require(success, "Transfer failed");
        emit Released(msg.sender, seller, value);
    }

    function refund() external onlyBuyer nonReentrant {
        require(state == State.AWAITING_DELIVERY, "Cannot refund now");
        require(block.timestamp >= deadline, "Deadline not reached");
        uint256 value = amount;
        amount = 0;
        state = State.REFUNDED;
        require(buyer != address(0), "Zero address not allowed");
        (bool success, ) = payable(buyer).call{value: value}("");
        require(success, "Transfer failed");
        emit Refunded(msg.sender, value);
    }

    function setSeller(address _seller) external onlyOwner {
        require(_seller != address(0), "Zero address not allowed");
        seller = _seller;
    }
}