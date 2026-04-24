// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC721} from "@openzeppelin/contracts/token/ERC721/IERC721.sol";

contract MarketplaceNFT is Ownable, ReentrancyGuard {
    enum Status {
        Listed,
        Sold,
        Cancelled
    }

    struct Listing {
        address seller;
        uint256 price;
        Status status;
    }

    address public owner;
    uint256 public feePercent;
    mapping(uint256 => Listing) public listings;

    IERC721 public immutable nftContract;

    event NFTListed(uint256 indexed tokenId, address indexed seller, uint256 price);
    event ListingCancelled(uint256 indexed tokenId, address indexed seller);
    event NFTSold(uint256 indexed tokenId, address indexed buyer, address indexed seller, uint256 price);

    constructor() Ownable(msg.sender) ReentrancyGuard() {
        owner = msg.sender;
        feePercent = 25; // 2.5% fee represented as 25 / 1000
        // nftContract must be set after deployment or via a setter if needed
        // but spec does not specify, so we assume NFT contract is known or set externally
        // For this example, we leave nftContract uninitialized
        // To comply with spec, we add a setter for nftContract restricted to owner
    }

    function setNFTContract(address _nftContract) external onlyOwner {
        require(address(nftContract) == address(0), "NFT contract already set");
        require(_nftContract != address(0), "Invalid NFT contract address");
        // solhint-disable-next-line reason-string
        nftContract = IERC721(_nftContract);
    }

    modifier onlySeller(uint256 tokenId) {
        require(listings[tokenId].seller == msg.sender, "Caller is not seller");
        _;
    }

    modifier onlyBuyer() {
        require(msg.sender != address(0), "Invalid buyer");
        _;
    }

    function listNFT(uint256 tokenId, uint256 price) external {
        require(price > 0, "Price must be greater than zero");
        require(address(nftContract) != address(0), "NFT contract not set");
        require(nftContract.ownerOf(tokenId) == msg.sender, "Caller is not NFT owner");
        require(listings[tokenId].status != Status.Listed, "NFT already listed");

        // Transfer NFT to marketplace contract for escrow
        nftContract.transferFrom(msg.sender, address(this), tokenId);

        listings[tokenId] = Listing({
            seller: msg.sender,
            price: price,
            status: Status.Listed
        });

        emit NFTListed(tokenId, msg.sender, price);
    }

    function cancelListing(uint256 tokenId) external onlySeller(tokenId) {
        Listing storage listing = listings[tokenId];
        require(listing.status == Status.Listed, "Listing is not active");

        listing.status = Status.Cancelled;

        // Return NFT to seller
        nftContract.transferFrom(address(this), listing.seller, tokenId);

        emit ListingCancelled(tokenId, msg.sender);
    }

    function buy(uint256 tokenId) external payable nonReentrant onlyBuyer {
        Listing storage listing = listings[tokenId];
        require(listing.status == Status.Listed, "NFT not listed for sale");
        require(msg.value == listing.price, "Incorrect ETH amount sent");

        listing.status = Status.Sold;

        uint256 fee = (msg.value * feePercent) / 1000;
        uint256 sellerAmount = msg.value - fee;

        // Transfer ETH to seller
        (bool sentSeller, ) = payable(listing.seller).call{value: sellerAmount}("");
        require(sentSeller, "Failed to send ETH to seller");

        // Transfer fee to owner
        (bool sentOwner, ) = payable(owner).call{value: fee}("");
        require(sentOwner, "Failed to send fee to owner");

        // Transfer NFT to buyer
        nftContract.transferFrom(address(this), msg.sender, tokenId);

        emit NFTSold(tokenId, msg.sender, listing.seller, listing.price);
    }
}
