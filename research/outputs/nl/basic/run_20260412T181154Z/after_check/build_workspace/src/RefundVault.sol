// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
contract RefundVault is ReentrancyGuard {
    mapping(address => uint256) public balances;

    event Deposited(address indexed depositor, uint256 amount);
    event Withdrawn(address indexed depositor, uint256 amount);

    constructor() {}

    modifier onlyDepositor() {
        _;
    }

    function deposit() external payable onlyDepositor {
        require(msg.value > 0, "Deposit value must be > 0");
        balances[msg.sender] += msg.value;
        emit Deposited(msg.sender, msg.value);
    }

    function withdraw() external nonReentrant onlyDepositor {
        uint256 amount = balances[msg.sender];
        require(amount > 0, "No balance to withdraw");
        require(msg.sender != address(0), "Invalid recipient");
        balances[msg.sender] = 0;
        (bool success, ) = payable(msg.sender).call{value: amount}("");
        require(success, "Transfer failed");
        emit Withdrawn(msg.sender, amount);
    }
}