// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC721} from "@openzeppelin/contracts/token/ERC721/IERC721.sol";

contract MarketplaceNft is Ownable, ReentrancyGuard {
    enum ListingStatus {
        Listed,
        Sold,
        Cancelled
    }

    struct Listing {
        address seller;
        address nftAddress;
        uint256 tokenId;
        uint256 price;
        ListingStatus status;
    }

    uint256 public feePercent;
    address public owner;

    // listingId => Listing
    mapping(uint256 => Listing) public listings;
    uint256 private _listingCounter;

    event Listed(
        uint256 indexed listingId,
        address indexed seller,
        address indexed nftAddress,
        uint256 tokenId,
        uint256 price
    );
    event Cancelled(uint256 indexed listingId, address indexed seller);
    event Bought(
        uint256 indexed listingId,
        address indexed buyer,
        address indexed nftAddress,
        uint256 tokenId,
        uint256 price
    );

    constructor() Ownable(msg.sender) {
        feePercent = 25; // 2.5% fee, feePercent is in tenths of a percent (2.5% = 25/1000)
        owner = msg.sender;
    }

    modifier onlySeller(uint256 listingId) {
        require(listings[listingId].seller == msg.sender, "Not seller");
        _;
    }

    modifier onlyBuyer() {
        require(msg.sender != address(0), "Invalid buyer");
        _;
    }

    function list(
        address nftAddress,
        uint256 tokenId,
        uint256 price
    ) external {
        require(price > 0, "Price must be > 0");
        IERC721 nft = IERC721(nftAddress);
        require(nft.ownerOf(tokenId) == msg.sender, "Not NFT owner");
        require(
            nft.getApproved(tokenId) == address(this) ||
                nft.isApprovedForAll(msg.sender, address(this)),
            "Marketplace not approved"
        );

        _listingCounter++;
        listings[_listingCounter] = Listing({
            seller: msg.sender,
            nftAddress: nftAddress,
            tokenId: tokenId,
            price: price,
            status: ListingStatus.Listed
        });

        emit Listed(_listingCounter, msg.sender, nftAddress, tokenId, price);
    }

    function cancel(uint256 listingId) external onlySeller(listingId) {
        Listing storage listing = listings[listingId];
        require(listing.status == ListingStatus.Listed, "Not listed");

        listing.status = ListingStatus.Cancelled;

        emit Cancelled(listingId, msg.sender);
    }

    function buy(uint256 listingId) external payable nonReentrant onlyBuyer {
        Listing storage listing = listings[listingId];
        require(listing.status == ListingStatus.Listed, "Not listed");
        require(msg.value == listing.price, "Incorrect ETH amount");

        listing.status = ListingStatus.Sold;

        uint256 fee = (msg.value * feePercent) / 1000;
        uint256 sellerAmount = msg.value - fee;

        // Transfer fee to owner
        (bool feeSent, ) = owner.call{value: fee}("");
        require(feeSent, "Fee transfer failed");

        // Transfer remaining ETH to seller
        (bool sellerSent, ) = listing.seller.call{value: sellerAmount}("");
        require(sellerSent, "Seller transfer failed");

        // Transfer NFT to buyer
        IERC721 nft = IERC721(listing.nftAddress);
        nft.safeTransferFrom(listing.seller, msg.sender, listing.tokenId);

        emit Bought(
            listingId,
            msg.sender,
            listing.nftAddress,
            listing.tokenId,
            listing.price
        );
    }
}
