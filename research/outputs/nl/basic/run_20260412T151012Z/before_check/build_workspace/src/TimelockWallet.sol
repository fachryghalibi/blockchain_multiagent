// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
contract TimelockWallet is Ownable, ReentrancyGuard {
    enum Status {
        Locked,
        Unlocked,
        Withdrawn,
        Cancelled
    }

    address public owner;
    address public beneficiary;
    uint256 public amount;
    uint256 public unlockTime;
    bool public revocable;
    Status public status;

    event TimelockCreated(address indexed owner, address indexed beneficiary, uint256 amount, uint256 unlockTime, bool revocable);
    event Withdrawn(address indexed beneficiary, uint256 amount);
    event Cancelled(address indexed owner, uint256 amount);

    modifier onlyOwner() {
        require(msg.sender == owner, "TimelockWallet: caller is not the owner");
        _;
    }

    modifier onlyBeneficiary() {
        require(msg.sender == beneficiary, "TimelockWallet: caller is not the beneficiary");
        _;
    }

    constructor() Ownable(msg.sender) {
        owner = msg.sender;
        status = Status.Cancelled; // initial status to prevent misuse before creation
    }

    function createTimelock(address _beneficiary, uint256 _unlockTime, bool _revocable) external payable onlyOwner nonReentrant {
        require(status == Status.Cancelled || status == Status.Withdrawn, "TimelockWallet: active timelock exists");
        require(msg.value > 0, "TimelockWallet: ETH amount must be deposited");
        require(_beneficiary != address(0), "TimelockWallet: beneficiary is zero address");
        require(_unlockTime > block.timestamp, "TimelockWallet: unlockTime must be in the future");

        beneficiary = _beneficiary;
        amount = msg.value;
        unlockTime = _unlockTime;
        revocable = _revocable;
        status = Status.Locked;

        emit TimelockCreated(owner, beneficiary, amount, unlockTime, revocable);
    }

    function withdraw() external onlyBeneficiary nonReentrant {
        require(status == Status.Locked || status == Status.Unlocked, "TimelockWallet: no funds to withdraw");
        require(block.timestamp >= unlockTime, "TimelockWallet: cannot withdraw before unlockTime");
        require(amount > 0, "TimelockWallet: no amount to withdraw");

        status = Status.Withdrawn;
        uint256 payout = amount;
        amount = 0;

        (bool success, ) = beneficiary.call{value: payout}("");
        require(success, "TimelockWallet: ETH transfer failed");

        emit Withdrawn(beneficiary, payout);
    }

    function cancel() external onlyOwner nonReentrant {
        require(status == Status.Locked || status == Status.Unlocked, "TimelockWallet: no active timelock to cancel");
        require(revocable, "TimelockWallet: timelock is not revocable");
        require(block.timestamp < unlockTime, "TimelockWallet: cannot cancel after unlockTime");
        require(amount > 0, "TimelockWallet: no amount to refund");

        status = Status.Cancelled;
        uint256 refund = amount;
        amount = 0;

        (bool success, ) = owner.call{value: refund}("");
        require(success, "TimelockWallet: ETH refund failed");

        emit Cancelled(owner, refund);
    }
}
