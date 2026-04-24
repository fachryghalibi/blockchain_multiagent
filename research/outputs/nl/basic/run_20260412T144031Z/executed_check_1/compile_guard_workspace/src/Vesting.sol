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
        uint256 claimed;
        uint256 start;
        uint256 duration;
        Status status;
    }

    mapping(address => BeneficiaryInfo) public beneficiaries;

    event BeneficiaryRegistered(address indexed beneficiary, uint256 amount, uint256 start, uint256 duration);
    event Claimed(address indexed beneficiary, uint256 amount);
    event Cancelled(address indexed beneficiary);

    constructor() Ownable() {
        // Ownable constructor sets owner to msg.sender by default, no need to call _transferOwnership here
    }

    modifier onlyBeneficiary() {
        require(beneficiaries[msg.sender].amount != 0, "Not a beneficiary");
        _;
    }

    function registerBeneficiary(address _beneficiary, uint256 _duration) external payable onlyOwner nonReentrant {
        require(_beneficiary != address(0), "Invalid beneficiary");
        require(msg.value != 0, "No ETH sent");
        BeneficiaryInfo storage info = beneficiaries[_beneficiary];
        require(info.status != Status.Active, "Already active");
        info.amount = msg.value;
        info.claimed = 0;
        info.start = block.timestamp;
        info.duration = _duration;
        info.status = Status.Active;
        emit BeneficiaryRegistered(_beneficiary, msg.value, block.timestamp, _duration);
    }

    function claim() external nonReentrant onlyBeneficiary {
        BeneficiaryInfo storage info = beneficiaries[msg.sender];
        require(info.status == Status.Active || info.status == Status.Cancelled, "Vesting not active or cancelled");
        uint256 vested = _vestedAmount(info);
        uint256 claimable = vested - info.claimed;
        require(claimable != 0, "Nothing to claim");
        info.claimed += claimable;
        if (info.claimed == info.amount) {
            info.status = Status.Claimed;
        }
        require(msg.sender != address(0), "Zero address not allowed");
        (bool success, ) = payable(msg.sender).call{value: claimable}("");
        require(success, "Transfer failed");
        emit Claimed(msg.sender, claimable);
    }

    function cancel(address _beneficiary) external onlyOwner nonReentrant {
        require(_beneficiary != address(0), "Zero address not allowed");
        BeneficiaryInfo storage info = beneficiaries[_beneficiary];
        require(info.status == Status.Active, "Vesting not active");
        info.status = Status.Cancelled;
        emit Cancelled(_beneficiary);
    }

    function _vestedAmount(BeneficiaryInfo memory info) internal view returns (uint256) {
        if (block.timestamp < info.start) {
            return 0;
        }
        if (block.timestamp >= info.start + info.duration) {
            return info.amount;
        }
        return (info.amount * (block.timestamp - info.start)) / info.duration;
    }
}