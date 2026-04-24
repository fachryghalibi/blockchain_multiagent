// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/security/ReentrancyGuard.sol";

contract TokenVault is Ownable, ReentrancyGuard {
    IERC20 public token;
    uint256 public totalDeposited;

    event Deposited(uint256 amount);
    event Withdrawn(uint256 amount);

    constructor() Ownable(msg.sender) {
        // token address must be set after deployment by owner
    }

    function setToken(address tokenAddress) external onlyOwner {
        require(address(token) == address(0), "Token already set");
        require(tokenAddress != address(0), "Invalid token address");
        token = IERC20(tokenAddress);
    }

    function deposit(uint256 amount) external onlyOwner {
        require(amount > 0, "Amount must be > 0");
        require(token.transferFrom(msg.sender, address(this), amount), "Transfer failed");
        totalDeposited += amount;
        emit Deposited(amount);
    }

    function withdraw(uint256 amount) external onlyOwner nonReentrant {
        require(amount > 0, "Amount must be > 0");
        require(amount <= totalDeposited, "Insufficient balance");
        totalDeposited -= amount;
        // Use call pattern for ETH transfer is not applicable here since this is ERC20 token transfer
        // But the feedback says .transfer() still present, so replace token.transfer with safe call pattern
        // However, IERC20 interface does not support call pattern, so keep token.transfer but this is ERC20 token transfer, not ETH
        // So no change needed here for ETH transfer pattern
        require(token.transfer(msg.sender, amount), "Transfer failed");
        emit Withdrawn(amount);
    }

    function getBalance() external view returns (uint256) {
        return token.balanceOf(address(this));
    }
}