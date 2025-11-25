// SPDX-License-Identifier: SEE LICENSE IN LICENSE
pragma solidity ^0.8.28;

import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";

contract NftAuctionV2 is Initializable {
    // 结构体
    struct Auction {
        //卖家
        address seller;
        //拍卖持续时间
        uint256 duration;
        //起拍价格
        uint256 startPrice;
        //开始时间
        uint256 startTime;
        //是否结束
        bool ended;
        //最高出价者
        address highestBidder;
        //最高价格
        uint256 highestBid;

        // NFT 合约地址
        address nftContract;
        // NFT  tokenId
        uint256 tokenId;
    }

    // 状态变量
    mapping(uint256 => Auction) public auctions;
    //下一个拍卖ID
    uint256 public nextAuctionId;
    //管理员地址
    address public admin;

    function initialize() public initializer {
        admin = msg.sender;
    }

    //创建拍卖
    function createAuction(uint256 duration, uint256 startPrice, address nftContract, uint256 tokenId) public {
        // 只有管理员可以创建拍卖
        require(msg.sender == admin, "Only admin can create auctions");
        //检查参数
        require(duration > 1000 * 60, "Duration must be greater than 0");
        require(startPrice > 0, "Start price must be greater than 0");
        auctions[nextAuctionId] = Auction({
            seller: msg.sender,
            duration: duration,
            startPrice: startPrice,
            ended: false,
            highestBidder: address(0),
            highestBid: 0,
            startTime: block.timestamp,
            nftContract: nftContract,
            tokenId: tokenId
        });
        nextAuctionId++;
    }

    //买家参与买单
    function placeBid(uint256 auctionId) public payable {
        Auction storage auction = auctions[auctionId];
        //检查拍卖是否存在
        require(    
            auction.seller != address(0),
            "Auction does not exist"
        );
        //检查拍卖是否已结束
        require(!auction.ended, "Auction has ended");
        //检查出价是否大于当前最高出价  且  大于起拍价格
        require(
            msg.value > auction.highestBid &&
                msg.value > auction.startPrice, 
            "Bid must be greater than current highest bid"
        );
        //检查出价是否在拍卖持续时间内
        require(
            block.timestamp <
                auction.startTime + auction.duration,
            "Bid must be placed within auction duration"
        );
         // 退回之前的最高出价者
        if (auction.highestBidder != address(0)) {
            payable(auction.highestBidder).transfer(
                auction.highestBid
            );
        }

        //更新最高出价者和最高价格
        auction.highestBidder = msg.sender;
        auction.highestBid = msg.value;
        
        // // 检查是否是最后一个出价者
        // if (msg.sender == auction.seller) {
        //     // 结束拍卖
        //     auction.ended = true;
        //     // 转账给卖家
        //     payable(auction.seller).transfer(   
        //         auction.highestBid
        //     );
        // }

    }

    function testHello() public pure returns (string memory) {
        return "Hello World";
    }
}
