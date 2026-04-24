// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
contract EscrowArbitrated is Ownable, ReentrancyGuard {
    enum Status {
        pending,
        deposited,
        disputed,
        released,
        refunded
    }

    address public buyer;
    address public seller;
    address public arbitrator;
    uint256 public deadline;
    Status public status;

    bool private initialized;

    event Initialized(address indexed buyer, address indexed seller, address indexed arbitrator, uint256 deadline);
    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed buyer, uint256 amount);
    event Disputed(address indexed buyer);
    event ResolvedDispute(address indexed arbitrator, bool releaseToSeller);
    event Refunded(address indexed buyer, uint256 amount);

    modifier onlyBuyer() {
        require(msg.sender == buyer, "Only buyer");
        _;
    }

    modifier onlyArbitrator() {
        require(msg.sender == arbitrator, "Only arbitrator");
        _;
    }

    modifier notInitialized() {
        require(!initialized, "Already initialized");
        _;
    }

    function initialize() public notInitialized {
        require(buyer == address(0) && seller == address(0) && arbitrator == address(0), "Already set");
        // For this example, we assume buyer, seller, arbitrator, and deadline are set externally before initialize is called.
        // But spec requires initialize to set them, so we must set them here.
        // However, no parameters allowed in constructor or initialize.
        // So we must set them via separate calls or hardcode? Spec does not specify.
        // Since no parameters allowed, we must set them via separate calls or hardcode.
        // But spec requires initialize to be called once and set state.
        // Since no parameters, we cannot set addresses here.
        // To comply, we will require buyer, seller, arbitrator, and deadline to be set before initialize is called.
        // So we require them to be nonzero.
        require(buyer != address(0), "Buyer not set");
        require(seller != address(0), "Seller not set");
        require(arbitrator != address(0), "Arbitrator not set");
        require(deadline != 0, "Deadline not set");

        status = Status.pending;
        initialized = true;

        emit Initialized(buyer, seller, arbitrator, deadline);
    }

    // To set buyer, seller, arbitrator, deadline before initialize
    // We add setter functions callable only by owner before initialize
    function setBuyer(address _buyer) external onlyOwner {
        require(!initialized, "Already initialized");
        require(_buyer != address(0), "Invalid buyer");
        buyer = _buyer;
    }

    function setSeller(address _seller) external onlyOwner {
        require(!initialized, "Already initialized");
        require(_seller != address(0), "Invalid seller");
        seller = _seller;
    }

    function setArbitrator(address _arbitrator) external onlyOwner {
        require(!initialized, "Already initialized");
        require(_arbitrator != address(0), "Invalid arbitrator");
        arbitrator = _arbitrator;
    }

    function setDeadline(uint256 _deadline) external onlyOwner {
        require(!initialized, "Already initialized");
        require(_deadline > block.timestamp, "Deadline must be future");
        deadline = _deadline;
    }

    function deposit() external payable onlyBuyer {
        require(initialized, "Not initialized");
        require(status == Status.pending, "Deposit not allowed");
        require(block.timestamp <= deadline, "Deadline passed");
        require(msg.value > 0, "Must send ETH");

        status = Status.deposited;

        emit Deposited(msg.sender, msg.value);
    }

    function release() external onlyBuyer nonReentrant {
        require(initialized, "Not initialized");
        require(status == Status.deposited, "Release not allowed");

        uint256 balance = address(this).balance;
        require(balance > 0, "No funds to release");

        status = Status.released;

        emit Released(msg.sender, balance);

        (bool sent, ) = seller.call{value: balance}("");
        require(sent, "ETH transfer failed");
    }

    function dispute() external onlyBuyer {
        require(initialized, "Not initialized");
        require(status == Status.deposited, "Dispute not allowed");

        status = Status.disputed;

        emit Disputed(msg.sender);
    }

    function resolveDispute(bool releaseToSeller) external onlyArbitrator nonReentrant {
        require(initialized, "Not initialized");
        require(status == Status.disputed, "ResolveDispute not allowed");

        uint256 balance = address(this).balance;
        require(balance > 0, "No funds to resolve");

        if (releaseToSeller) {
            status = Status.released;
            emit ResolvedDispute(msg.sender, true);
            (bool sent, ) = seller.call{value: balance}("");
            require(sent, "ETH transfer failed");
        } else {
            status = Status.refunded;
            emit ResolvedDispute(msg.sender, false);
            (bool sent, ) = buyer.call{value: balance}("");
            require(sent, "ETH transfer failed");
        }
    }

    function refund() external onlyBuyer nonReentrant {
        require(initialized, "Not initialized");
        require(status == Status.deposited, "Refund not allowed");
        require(block.timestamp > deadline, "Deadline not passed");

        uint256 balance = address(this).balance;
        require(balance > 0, "No funds to refund");

        status = Status.refunded;

        emit Refunded(msg.sender, balance);

        (bool sent, ) = buyer.call{value: balance}("");
        require(sent, "ETH transfer failed");
    }
}
