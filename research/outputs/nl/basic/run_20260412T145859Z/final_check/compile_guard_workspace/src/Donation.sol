// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
contract Donation is Ownable, ReentrancyGuard {
    enum Status {
        Active,
        Verified,
        Blocked,
        Completed,
        Cancelled
    }

    struct Campaign {
        address owner;
        uint target;
        uint deadline;
        Status status;
        uint raised;
        mapping(address => uint) donations;
    }

    mapping(uint => Campaign) private campaigns;
    uint public campaignCount;

    event CampaignCreated(uint indexed campaignId, address indexed owner, uint target, uint deadline);
    event Donated(uint indexed campaignId, address indexed donor, uint amount);
    event DonationWithdrawn(uint indexed campaignId, address indexed campaignOwner, uint amount);
    event CampaignVerified(uint indexed campaignId);
    event CampaignBlocked(uint indexed campaignId);
    event RefundIssued(uint indexed campaignId, address indexed donor, uint amount);

    modifier onlyCampaignOwner(uint campaignId) {
        require(campaigns[campaignId].owner == msg.sender, "Not campaign owner");
        _;
    }

    modifier onlyDonor() {
        require(msg.sender != address(0), "Invalid donor");
        _;
    }

    constructor() Ownable(msg.sender) ReentrancyGuard() {}

    function createCampaign(uint target, uint deadline) external {
        require(deadline > block.timestamp, "Deadline must be in future");
        campaignCount++;
        Campaign storage c = campaigns[campaignCount];
        c.owner = msg.sender;
        c.target = target;
        c.deadline = deadline;
        c.status = Status.Active;
        c.raised = 0;
        emit CampaignCreated(campaignCount, msg.sender, target, deadline);
    }

    function donate(uint campaignId) external payable onlyDonor nonReentrant {
        Campaign storage c = campaigns[campaignId];
        require(c.status == Status.Active, "Campaign not active");
        require(block.timestamp < c.deadline, "Campaign deadline passed");
        require(msg.value > 0, "Donation must be > 0");

        c.donations[msg.sender] += msg.value;
        c.raised += msg.value;

        emit Donated(campaignId, msg.sender, msg.value);
    }

    function withdrawDonation(uint campaignId, uint amount) external onlyCampaignOwner(campaignId) nonReentrant {
        Campaign storage c = campaigns[campaignId];
        require(c.status == Status.Verified || c.status == Status.Completed, "Withdraw not allowed");
        require(amount > 0 && amount <= c.raised, "Invalid amount");

        c.raised -= amount;

        (bool success, ) = payable(msg.sender).call{value: amount}("");
        require(success, "Transfer failed");

        emit DonationWithdrawn(campaignId, msg.sender, amount);
    }

    function markVerified(uint campaignId) external onlyOwner {
        Campaign storage c = campaigns[campaignId];
        require(c.status == Status.Active, "Can only verify active");
        c.status = Status.Verified;
        emit CampaignVerified(campaignId);
    }

    function markBlocked(uint campaignId) external onlyOwner {
        Campaign storage c = campaigns[campaignId];
        require(c.status == Status.Active || c.status == Status.Verified, "Can only block active or verified");
        c.status = Status.Blocked;
        emit CampaignBlocked(campaignId);
    }

    function refund(uint campaignId) external nonReentrant {
        Campaign storage c = campaigns[campaignId];
        require(c.status == Status.Cancelled, "Refund only if cancelled");
        uint donorAmount = c.donations[msg.sender];
        require(donorAmount > 0, "No donation to refund");

        c.donations[msg.sender] = 0;
        c.raised -= donorAmount;

        (bool success, ) = payable(msg.sender).call{value: donorAmount}("");
        require(success, "Transfer failed");

        emit RefundIssued(campaignId, msg.sender, donorAmount);
    }

    // View functions to access campaign data

    function getCampaign(uint campaignId) external view returns (
        address owner,
        uint target,
        uint deadline,
        Status status,
        uint raised
    ) {
        Campaign storage c = campaigns[campaignId];
        return (c.owner, c.target, c.deadline, c.status, c.raised);
    }

    function getDonation(uint campaignId, address donor) external view returns (uint) {
        return campaigns[campaignId].donations[donor];
    }
}