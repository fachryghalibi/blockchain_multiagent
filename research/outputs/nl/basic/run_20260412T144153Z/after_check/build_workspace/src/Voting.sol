// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
contract Voting is Ownable {
    enum Status {
        Created,
        Active,
        Closed,
        Executed
    }

    struct Proposal {
        Status status;
        uint yesVotes;
        uint noVotes;
        mapping(address => bool) voted;
    }

    mapping(uint => Proposal) private proposals;
    uint public proposalCount;
    mapping(address => bool) public voters;

    event ProposalCreated(uint indexed proposalId);
    event VotingOpened(uint indexed proposalId);
    event VotingClosed(uint indexed proposalId);
    event Voted(uint indexed proposalId, address indexed voter, bool support);
    event ProposalExecuted(uint indexed proposalId);

    modifier onlyAdmin() {
        require(owner() == msg.sender, "Only admin");
        _;
    }

    modifier onlyVoter() {
        require(voters[msg.sender], "Only voter");
        _;
    }

    constructor() Ownable(msg.sender) {
        // Ownable initialized with msg.sender
    }

    function createProposal() external onlyAdmin {
        proposalCount++;
        Proposal storage p = proposals[proposalCount];
        p.status = Status.Created;
        emit ProposalCreated(proposalCount);
    }

    function openVoting(uint proposalId) external onlyAdmin {
        Proposal storage p = proposals[proposalId];
        require(p.status == Status.Created, "Proposal not in Created status");
        p.status = Status.Active;
        emit VotingOpened(proposalId);
    }

    function closeVoting(uint proposalId) external onlyAdmin {
        Proposal storage p = proposals[proposalId];
        require(p.status == Status.Active, "Proposal not in Active status");
        p.status = Status.Closed;
        emit VotingClosed(proposalId);
    }

    function vote(uint proposalId, bool support) external onlyVoter {
        Proposal storage p = proposals[proposalId];
        require(p.status == Status.Active, "Voting not active");
        require(!p.voted[msg.sender], "Already voted");
        p.voted[msg.sender] = true;
        if (support) {
            p.yesVotes++;
        } else {
            p.noVotes++;
        }
        emit Voted(proposalId, msg.sender, support);
    }

    function executeProposal(uint proposalId) external onlyAdmin {
        Proposal storage p = proposals[proposalId];
        require(p.status == Status.Closed, "Proposal not Closed");
        require(p.yesVotes > p.noVotes, "Not enough yes votes");
        p.status = Status.Executed;
        emit ProposalExecuted(proposalId);
    }

    function addVoter(address voter) external onlyAdmin {
        voters[voter] = true;
    }

    function removeVoter(address voter) external onlyAdmin {
        voters[voter] = false;
    }

    function getProposalStatus(uint proposalId) external view returns (Status) {
        return proposals[proposalId].status;
    }

    function getProposalVotes(uint proposalId) external view returns (uint yesVotes, uint noVotes) {
        Proposal storage p = proposals[proposalId];
        return (p.yesVotes, p.noVotes);
    }

    function hasVoted(uint proposalId, address voter) external view returns (bool) {
        return proposals[proposalId].voted[voter];
    }
}
