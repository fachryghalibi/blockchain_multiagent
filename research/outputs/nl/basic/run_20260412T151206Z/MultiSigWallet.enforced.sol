// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
contract MultiSigWallet is Ownable, ReentrancyGuard {
    enum Status {
        Pending,
        Approved,
        Executed,
        Cancelled
    }

    struct Proposal {
        address to;
        uint256 value;
        bytes data;
        Status status;
        uint256 approvalCount;
        mapping(address => bool) approvals;
    }

    address[] public owners;
    uint256 public minApprovals;
    uint256 public proposalCount;
    mapping(uint256 => Proposal) private proposals;

    event ProposalCreated(uint256 indexed proposalId, address indexed creator, address to, uint256 value, bytes data);
    event ProposalApproved(uint256 indexed proposalId, address indexed approver);
    event ProposalExecuted(uint256 indexed proposalId);
    event ProposalCancelled(uint256 indexed proposalId);

    modifier onlyOwner() {
        require(isOwner(msg.sender), "Not owner");
        _;
    }

    constructor() Ownable(msg.sender) {
        // Initialize owners and minApprovals here for example purposes
        // In practice, these should be set by separate functions or constructor params
        // but constructor must have zero parameters per requirements.
        // So we initialize with msg.sender as sole owner and minApprovals = 1
        owners.push(msg.sender);
        minApprovals = 1;
    }

    function isOwner(address account) public view returns (bool) {
        uint256 len = owners.length;
        for (uint256 i = 0; i < len; i++) {
            if (owners[i] == account) {
                return true;
            }
        }
        return false;
    }

    function createProposal(address to, uint256 value, bytes calldata data) external onlyOwner {
        uint256 id = proposalCount;
        Proposal storage p = proposals[id];
        p.to = to;
        p.value = value;
        p.data = data;
        p.status = Status.Pending;
        p.approvalCount = 0;
        proposalCount = id + 1;

        emit ProposalCreated(id, msg.sender, to, value, data);
    }

    function approveProposal(uint256 proposalId) external onlyOwner {
        require(proposalId < proposalCount, "Invalid proposalId");
        Proposal storage p = proposals[proposalId];
        require(p.status == Status.Pending || p.status == Status.Approved, "Proposal not pending or approved");
        require(!p.approvals[msg.sender], "Already approved");

        p.approvals[msg.sender] = true;
        p.approvalCount++;

        if (p.approvalCount >= minApprovals && p.status == Status.Pending) {
            p.status = Status.Approved;
        }

        emit ProposalApproved(proposalId, msg.sender);
    }

    function executeTransaction(uint256 proposalId) external onlyOwner nonReentrant {
        require(proposalId < proposalCount, "Invalid proposalId");
        Proposal storage p = proposals[proposalId];
        require(p.status == Status.Pending || p.status == Status.Approved, "Proposal not pending or approved");
        require(p.approvalCount >= minApprovals, "Not enough approvals");
        p.status = Status.Executed;

        (bool success, ) = p.to.call{value: p.value}(p.data);
        require(success, "Transaction failed");

        emit ProposalExecuted(proposalId);
    }

    function cancelProposal(uint256 proposalId) external onlyOwner {
        require(proposalId < proposalCount, "Invalid proposalId");
        Proposal storage p = proposals[proposalId];
        require(p.status != Status.Executed, "Cannot cancel executed proposal");
        require(p.status != Status.Cancelled, "Already cancelled");

        p.status = Status.Cancelled;

        emit ProposalCancelled(proposalId);
    }

    receive() external payable {}
}
