// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
contract Erc20Token is Ownable, ReentrancyGuard {
    enum Status {
        Active,
        Paused
    }

    address public minter;
    mapping(address => uint256) public balances;
    uint256 public totalSupply;
    Status public status;

    event MinterSet(address indexed newMinter);
    event Mint(address indexed to, uint256 amount);
    event Burn(address indexed from, uint256 amount);
    event Transfer(address indexed from, address indexed to, uint256 amount);
    event Paused();
    event Unpaused();

    constructor() Ownable(msg.sender) {
        status = Status.Active;
    }

    modifier onlyMinter() {
        require(msg.sender == minter, "Only minter can call");
        _;
    }

    modifier onlyHolder(address account) {
        require(balances[account] > 0, "Only token holder can call");
        _;
    }

    modifier whenActive() {
        require(status == Status.Active, "Contract is paused");
        _;
    }

    function setMinter(address newMinter) external onlyOwner {
        require(newMinter != address(0), "Zero address not allowed");
        minter = newMinter;
        emit MinterSet(newMinter);
    }

    function mint(address to, uint256 amount) external onlyMinter whenActive nonReentrant {
        require(to != address(0), "Mint to zero address");
        totalSupply += amount;
        balances[to] += amount;
        emit Mint(to, amount);
    }

    function burn(uint256 amount) external onlyHolder(msg.sender) whenActive nonReentrant {
        require(balances[msg.sender] >= amount, "Insufficient balance to burn");
        balances[msg.sender] -= amount;
        totalSupply -= amount;
        emit Burn(msg.sender, amount);
    }

    function transfer(address to, uint256 amount) external onlyHolder(msg.sender) whenActive {
        require(to != address(0), "Transfer to zero address");
        require(balances[msg.sender] >= amount, "Insufficient balance to transfer");
        balances[msg.sender] -= amount;
        balances[to] += amount;
        emit Transfer(msg.sender, to, amount);
    }

    function pause() external onlyOwner {
        require(status == Status.Active, "Already paused");
        status = Status.Paused;
        emit Paused();
    }

    function unpause() external onlyOwner {
        require(status == Status.Paused, "Already active");
        status = Status.Active;
        emit Unpaused();
    }
}