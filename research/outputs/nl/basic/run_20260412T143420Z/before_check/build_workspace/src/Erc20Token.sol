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

    event MinterSet(address indexed minter, bool enabled);
    event Mint(address indexed to, uint256 amount);
    event Burn(address indexed from, uint256 amount);
    event Transfer(address indexed from, address indexed to, uint256 amount);
    event Paused();
    event Unpaused();

    constructor() Ownable() ReentrancyGuard() {
        status = Status.Active;
    }

    modifier onlyMinter() {
        require(minters[msg.sender], "Only minter can call");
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

    function setMinter(address minter, bool enabled) external onlyOwner {
        minters[minter] = enabled;
        emit MinterSet(minter, enabled);
    }

    function mint(address to, uint256 amount) external onlyMinter whenActive nonReentrant {
        require(to != address(0), "Mint to zero address");
        balances[to] += amount;
        emit Mint(to, amount);
    }

    function burn(uint256 amount) external onlyHolder(msg.sender) whenActive nonReentrant {
        uint256 bal = balances[msg.sender];
        require(bal >= amount, "Burn amount exceeds balance");
        unchecked {
            balances[msg.sender] = bal - amount;
        }
        emit Burn(msg.sender, amount);
    }

    function transfer(address to, uint256 amount) external onlyHolder(msg.sender) whenActive nonReentrant {
        require(to != address(0), "Transfer to zero address");
        uint256 bal = balances[msg.sender];
        require(bal >= amount, "Transfer amount exceeds balance");
        unchecked {
            balances[msg.sender] = bal - amount;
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
        require(status == Status.Paused, "Already active");
        status = Status.Active;
        emit Unpaused();
    }
}
