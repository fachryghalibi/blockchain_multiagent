// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/security/ReentrancyGuard.sol";

contract Erc20Token is ERC20, Ownable, ReentrancyGuard {
    enum Status {
        Active,
        Paused
    }

    Status public status;

    address public minter;

    event MinterAssigned(address indexed newMinter);
    event Minted(address indexed to, uint256 amount);
    event Burned(address indexed from, uint256 amount);
    event Paused();
    event Unpaused();

    constructor() ERC20("Erc20Token", "ETK") Ownable(msg.sender) {
        status = Status.Active;
    }

    modifier onlyMinter() {
        require(msg.sender == minter, "Caller is not the minter");
        _;
    }

    modifier onlyHolder(uint256 amount) {
        require(balanceOf(msg.sender) >= amount, "Caller is not token holder or insufficient balance");
        _;
    }

    modifier whenActive() {
        require(status == Status.Active, "Contract is paused");
        _;
    }

    function assignMinter(address newMinter) external onlyOwner {
        minter = newMinter;
        emit MinterAssigned(newMinter);
    }

    function mint(address to, uint256 amount) external onlyMinter whenActive nonReentrant {
        _mint(to, amount);
        emit Minted(to, amount);
    }

    function burn(uint256 amount) external onlyHolder(amount) whenActive nonReentrant {
        _burn(msg.sender, amount);
        emit Burned(msg.sender, amount);
    }

    function transfer(address to, uint256 amount) public override onlyHolder(amount) whenActive nonReentrant returns (bool) {
        bool success = super.transfer(to, amount);
        return success;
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
