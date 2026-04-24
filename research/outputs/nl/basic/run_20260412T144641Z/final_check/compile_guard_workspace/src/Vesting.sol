// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
contract Vesting is Ownable, ReentrancyGuard {
    enum Status {
        Active,
        Claimed,
        Cancelled
    }

    struct BeneficiaryInfo {
        uint256 amount;
        uint256 start;
        uint256 duration;
        Status status;
        uint256 claimed;
    }

    mapping(address => BeneficiaryInfo) public beneficiaries;

    event BeneficiaryRegistered(address indexed beneficiary, uint256 amount, uint256 start, uint256 duration);
    event Claimed(address indexed beneficiary, uint256 amount);
    event Cancelled(address indexed beneficiary, uint256 refundedAmount);

    constructor() Ownable(msg.sender) {
        // Ownable initialized with msg.sender by default
    }

    modifier onlyBeneficiary() {
        require(beneficiaries[msg.sender].status == Status.Active, "Not an active beneficiary");
        _;
    }

    function registerBeneficiary(address _beneficiary, uint256 _start, uint256 _duration) external payable onlyOwner {
        require(_beneficiary != address(0), "Zero address not allowed");
        require(msg.value > 0, "Must send ETH to vest");
        BeneficiaryInfo storage info = beneficiaries[_beneficiary];
        require(info.status != Status.Active, "Beneficiary already active");

        info.amount = msg.value;
        info.start = _start;
        info.duration = _duration;
        info.status = Status.Active;
        info.claimed = 0;

        emit BeneficiaryRegistered(_beneficiary, msg.value, _start, _duration);
    }

    function claim() external nonReentrant onlyBeneficiary {
        require(msg.sender != address(0), "Zero address not allowed");
        BeneficiaryInfo storage info = beneficiaries[msg.sender];
        uint256 vested = _vestedAmount(info);
        uint256 claimable = vested - info.claimed;
        require(claimable > 0, "No claimable amount");

        info.claimed += claimable;

        if (info.claimed == info.amount) {
            info.status = Status.Claimed;
            emit Claimed(msg.sender, claimable);
        } else {
            emit Claimed(msg.sender, claimable);
        }

        (bool sent, ) = payable(msg.sender).call{value: claimable}("");
        require(sent, "Transfer failed");
    }

    function cancel(address _beneficiary) external onlyOwner nonReentrant {
        require(_beneficiary != address(0), "Zero address not allowed");
        BeneficiaryInfo storage info = beneficiaries[_beneficiary];
        require(info.status == Status.Active, "Beneficiary not active");

        uint256 vested = _vestedAmount(info);
        uint256 claimable = vested - info.claimed;
        uint256 refund = info.amount - vested;

        info.status = Status.Cancelled;

        if (claimable > 0) {
            info.claimed += claimable;
            (bool sentClaim, ) = payable(_beneficiary).call{value: claimable}("");
            require(sentClaim, "Transfer failed");
            emit Claimed(_beneficiary, claimable);
        }

        if (refund > 0) {
            (bool sentRefund, ) = payable(owner()).call{value: refund}("");
            require(sentRefund, "Transfer failed");
        }

        emit Cancelled(_beneficiary, refund);
    }

    function _vestedAmount(BeneficiaryInfo memory info) internal view returns (uint256) {
        if (block.timestamp < info.start) {
            return 0;
        } else if (block.timestamp >= info.start + info.duration) {
            return info.amount;
        } else {
            return (info.amount * (block.timestamp - info.start)) / info.duration;
        }
    }
}