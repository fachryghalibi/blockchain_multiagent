// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
contract Subscription is Ownable, ReentrancyGuard {
    enum Status {
        Inactive,
        Active,
        Expired,
        Cancelled
    }

    struct Package {
        uint256 price;
        uint256 duration; // in seconds
        bool active;
    }

    struct SubscriptionData {
        uint256 packageId;
        uint256 expiry;
        Status status;
    }

    uint256 public platformFee;

    mapping(uint256 => Package) public packages;
    mapping(address => SubscriptionData) public subscriptions;

    address public merchant;

    event PackageCreated(uint256 indexed packageId, uint256 price, uint256 duration);
    event PackageDeactivated(uint256 indexed packageId);
    event Subscribed(address indexed subscriber, uint256 indexed packageId, uint256 expiry);
    event Renewed(address indexed subscriber, uint256 indexed packageId, uint256 newExpiry);
    event SubscriptionStatusChanged(address indexed subscriber, Status oldStatus, Status newStatus);
    event PlatformFeeSet(uint256 oldFee, uint256 newFee);
    event MerchantSet(address indexed oldMerchant, address indexed newMerchant);

    modifier onlyMerchant() {
        require(msg.sender == merchant, "Subscription: caller is not the merchant");
        _;
    }

    modifier onlySubscriber() {
        require(msg.sender != address(0), "Subscription: invalid subscriber");
        _;
    }

    constructor() Ownable(msg.sender) ReentrancyGuard() {
        merchant = msg.sender;
        emit MerchantSet(address(0), merchant);
    }

    function setMerchant(address newMerchant) external onlyOwner {
        require(newMerchant != address(0), "Subscription: new merchant is zero address");
        address oldMerchant = merchant;
        merchant = newMerchant;
        emit MerchantSet(oldMerchant, newMerchant);
    }

    function setPlatformFee(uint256 newFee) external onlyOwner {
        uint256 oldFee = platformFee;
        platformFee = newFee;
        emit PlatformFeeSet(oldFee, newFee);
    }

    function createPackage(uint256 packageId, uint256 price, uint256 duration) external onlyMerchant {
        require(duration > 0, "Subscription: duration must be > 0");
        require(price > 0, "Subscription: price must be > 0");
        Package storage pkg = packages[packageId];
        require(!pkg.active, "Subscription: package already active");
        packages[packageId] = Package({
            price: price,
            duration: duration,
            active: true
        });
        emit PackageCreated(packageId, price, duration);
    }

    function deactivatePackage(uint256 packageId) external onlyMerchant {
        Package storage pkg = packages[packageId];
        require(pkg.active, "Subscription: package not active");
        pkg.active = false;
        emit PackageDeactivated(packageId);
    }

    function subscribe(uint256 packageId) external payable onlySubscriber nonReentrant {
        Package memory pkg = packages[packageId];
        require(pkg.active, "Subscription: package not active");
        uint256 totalPrice = pkg.price + platformFee;
        require(msg.value >= totalPrice, "Subscription: insufficient ETH sent");

        SubscriptionData storage sub = subscriptions[msg.sender];
        Status oldStatus = sub.status;

        uint256 expiry = block.timestamp + pkg.duration;
        sub.packageId = packageId;
        sub.expiry = expiry;
        sub.status = Status.Active;

        emit SubscriptionStatusChanged(msg.sender, oldStatus, Status.Active);
        emit Subscribed(msg.sender, packageId, expiry);

        // Transfer platform fee to owner
        if (platformFee > 0) {
            (bool sentFee, ) = payable(owner()).call{value: platformFee}("");
            require(sentFee, "Subscription: platform fee transfer failed");
        }
        // Transfer remaining to merchant
        uint256 merchantAmount = msg.value - platformFee;
        if (merchantAmount > 0) {
            (bool sentMerchant, ) = payable(merchant).call{value: merchantAmount}("");
            require(sentMerchant, "Subscription: merchant transfer failed");
        }
    }

    function renew() external payable onlySubscriber nonReentrant {
        SubscriptionData storage sub = subscriptions[msg.sender];
        require(sub.status == Status.Active, "Subscription: subscription not active");
        Package memory pkg = packages[sub.packageId];
        require(pkg.active, "Subscription: package not active");

        uint256 totalPrice = pkg.price + platformFee;
        require(msg.value >= totalPrice, "Subscription: insufficient ETH sent");

        uint256 oldExpiry = sub.expiry;
        uint256 newExpiry = oldExpiry > block.timestamp ? oldExpiry + pkg.duration : block.timestamp + pkg.duration;
        sub.expiry = newExpiry;

        emit Renewed(msg.sender, sub.packageId, newExpiry);

        // Transfer platform fee to owner
        if (platformFee > 0) {
            (bool sentFee, ) = payable(owner()).call{value: platformFee}("");
            require(sentFee, "Subscription: platform fee transfer failed");
        }
        // Transfer remaining to merchant
        uint256 merchantAmount = msg.value - platformFee;
        if (merchantAmount > 0) {
            (bool sentMerchant, ) = payable(merchant).call{value: merchantAmount}("");
            require(sentMerchant, "Subscription: merchant transfer failed");
        }
    }

    // Optional: function to check and update subscription status if expired
    function checkAndUpdateStatus(address subscriber) external {
        SubscriptionData storage sub = subscriptions[subscriber];
        if (sub.status == Status.Active && block.timestamp > sub.expiry) {
            Status oldStatus = sub.status;
            sub.status = Status.Expired;
            emit SubscriptionStatusChanged(subscriber, oldStatus, Status.Expired);
        }
    }

    // Optional: function to cancel subscription
    function cancelSubscription() external onlySubscriber {
        SubscriptionData storage sub = subscriptions[msg.sender];
        require(sub.status == Status.Active, "Subscription: subscription not active");
        Status oldStatus = sub.status;
        sub.status = Status.Cancelled;
        emit SubscriptionStatusChanged(msg.sender, oldStatus, Status.Cancelled);
    }
}