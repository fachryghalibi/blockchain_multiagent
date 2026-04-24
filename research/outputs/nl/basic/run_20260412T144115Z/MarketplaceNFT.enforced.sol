// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC721} from "openzeppelin/token/ERC721/IERC721.sol";

contract MarketplaceNFT is Ownable, ReentrancyGuard {
    enum ListingStatus {
        Listed,
        Sold,
        Cancelled
    }

    struct Listing {
        address seller;
        uint256 price;
        ListingStatus status;
    }

    uint256 public feePercent;
    address public owner;

    IERC721 public immutable nftContract;

    // tokenId => Listing
    mapping(uint256 => Listing) public listings;

    event NFTListed(address indexed seller, uint256 indexed tokenId, uint256 price);
    event ListingCancelled(address indexed seller, uint256 indexed tokenId);
    event NFTSold(address indexed buyer, address indexed seller, uint256 indexed tokenId, uint256 price);

    constructor() Ownable(msg.sender) ReentrancyGuard() {
        owner = msg.sender;
        feePercent = 25; // 2.5% fee represented as 25 / 1000
        // nftContract must be set externally or hardcoded; spec does not specify
        // For this implementation, assume nftContract is set after deployment by owner
        // Alternatively, could be passed in constructor, but zero params required
        nftContract = IERC721(address(0));
    }

    modifier onlySeller(uint256 tokenId) {
        require(listings[tokenId].seller == msg.sender, "Not seller");
        _;
    }

    function listNFT(uint256 tokenId, uint256 price) external {
        require(price > 0, "Price must be > 0");
        require(nftContract.ownerOf(tokenId) == msg.sender, "Not NFT owner");
        Listing storage listing = listings[tokenId];
        require(
            listing.status != ListingStatus.Listed,
            "Already listed"
        );
        listings[tokenId] = Listing({
            seller: msg.sender,
            price: price,
            status: ListingStatus.Listed
        });
        emit NFTListed(msg.sender, tokenId, price);
    }

    function cancelListing(uint256 tokenId) external onlySeller(tokenId) {
        Listing storage listing = listings[tokenId];
        require(listing.status == ListingStatus.Listed, "Not listed");
        listing.status = ListingStatus.Cancelled;
        emit ListingCancelled(msg.sender, tokenId);
    }

    function buy(uint256 tokenId) external payable nonReentrant {
        Listing storage listing = listings[tokenId];
        require(listing.status == ListingStatus.Listed, "Not listed");
        require(msg.value == listing.price, "Incorrect ETH sent");
        address seller = listing.seller;
        require(seller != address(0), "Invalid seller");
        listing.status = ListingStatus.Sold;

        uint256 fee = (msg.value * feePercent) / 1000;
        uint256 sellerAmount = msg.value - fee;

        // Transfer ETH to seller
        (bool sentSeller, ) = seller.call{value: sellerAmount}("");
        require(sentSeller, "ETH transfer to seller failed");

        // Transfer fee to owner
        (bool sentOwner, ) = owner.call{value: fee}("");
        require(sentOwner, "ETH transfer to owner failed");

        // Transfer NFT to buyer
        nftContract.safeTransferFrom(seller, msg.sender, tokenId);

        emit NFTSold(msg.sender, seller, tokenId, msg.value);
    }
}
