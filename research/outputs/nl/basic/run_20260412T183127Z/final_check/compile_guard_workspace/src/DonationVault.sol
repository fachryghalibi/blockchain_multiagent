// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
contract DonationVault is Ownable, ReentrancyGuard {
    address public beneficiary;
    bool public beneficiarySet;

    event BeneficiarySet(address indexed beneficiary);
    event DonationReceived(address indexed donor, uint256 amount);
    event Withdrawal(address indexed beneficiary, uint256 amount);

    constructor() Ownable(msg.sender) {
        // Ownable(msg.sender) is called by Ownable constructor
        require(owner() != address(0), "Owner address zero");
    }

    modifier onlyBeneficiary() {
        require(beneficiarySet && msg.sender == beneficiary, "Caller is not beneficiary");
        _;
    }

    function setBeneficiary(address _beneficiary) external onlyOwner {
        require(_beneficiary != address(0), "Beneficiary cannot be zero address");
        beneficiary = _beneficiary;
        beneficiarySet = true;
        emit BeneficiarySet(_beneficiary);
    }

    function donate() external payable {
        require(msg.value > 0, "Donation must be greater than zero");
        emit DonationReceived(msg.sender, msg.value);
    }

    function withdraw() external nonReentrant onlyBeneficiary {
        uint256 balance = address(this).balance;
        require(balance > 0, "No funds to withdraw");
        // Checks-effects-interactions pattern: no state to update before transfer here except balance is implicit
        (bool success, ) = payable(beneficiary).call{value: balance}("");
        require(success, "Transfer failed");
        emit Withdrawal(beneficiary, balance);
    }
}