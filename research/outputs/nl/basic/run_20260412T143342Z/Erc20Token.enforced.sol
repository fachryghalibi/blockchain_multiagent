// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
contract Erc20Token is Ownable, ReentrancyGuard {
    enum Status {
        Active,
        Paused
    }

    Status public status;
    mapping(address => uint256) public balances;
    mapping(address => bool) public minters;

    event MinterAssigned(address indexed minter);
    event Mint(address indexed to, uint256 amount);
    event Burn(address indexed from, uint256 amount);
    event Transfer(address indexed from, address indexed to, uint256 amount);
    event Paused();
    event Unpaused();

    constructor() Ownable() ReentrancyGuard() {
        status = Status.Active;
    }

    modifier onlyMinter() {
        require(minters[msg.sender], "Caller is not a minter");
        _;
    }

    modifier onlyHolder() {
        require(balances[msg.sender] > 0, "Caller has no tokens");
        _;
    }

    modifier whenActive() {
        require(status == Status.Active, "Contract is paused");
        _;
    }

    function assignMinter(address minter) external onlyOwner {
        require(minter != address(0), "Invalid minter address");
        minters[minter] = true;
        emit MinterAssigned(minter);
    }

    function mint(address to, uint256 amount) external onlyMinter whenActive nonReentrant {
        require(to != address(0), "Mint to zero address");
        balances[to] += amount;
        emit Mint(to, amount);
    }

    function burn(uint256 amount) external onlyHolder whenActive nonReentrant {
        uint256 balance = balances[msg.sender];
        require(balance >= amount, "Burn amount exceeds balance");
        unchecked {
            balances[msg.sender] = balance - amount;
        }
        emit Burn(msg.sender, amount);
    }

    function transfer(address to, uint256 amount) external onlyHolder whenActive nonReentrant {
        require(to != address(0), "Transfer to zero address");
        uint256 senderBalance = balances[msg.sender];
        require(senderBalance >= amount, "Transfer amount exceeds balance");
        unchecked {
            balances[msg.sender] = senderBalance - amount;
            balances[to] += amount;
        }
        emit Transfer(msg.sender, to, amount);
    }

    function pause() external onlyOwner {
        require(status == Status.Active, "Already paused");
        status = Status.Paused;
        emit Paused();
    }

    function unpause() external onlyOwner {
        require(status == Status.Paused, "Not paused");
        status = Status.Active;
        emit Unpaused();
    }
}
