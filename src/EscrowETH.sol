// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/// @title EscrowETH
/// @notice Minimal escrow skeleton to validate toolchain & verifier.
/// @dev Business logic will be generated later from SC-Spec JSON.
contract EscrowETH is Ownable, ReentrancyGuard {
    error ZeroValue();
    error InvalidStatus();

    enum Status { Created, Funded, Released, Refunded }

    address public buyer;
    address public seller;
    uint256 public amount;
    uint256 public deadline;
    Status public status;

    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    constructor() Ownable(msg.sender) {
        buyer = msg.sender;
        seller = msg.sender;
        deadline = block.timestamp + 7 days;
        status = Status.Created;
    }

    function deposit() external payable {
        require(status == Status.Created, "Invalid status");
        revert InvalidStatus();
    }

    function release() external nonReentrant {
        require(status == Status.Funded, "Invalid status");
        revert InvalidStatus();
    }

    function refund() external nonReentrant {
        require(status == Status.Funded, "Invalid status");
        require(block.timestamp > deadline, "Deadline not reached");
        revert InvalidStatus();
    }
}