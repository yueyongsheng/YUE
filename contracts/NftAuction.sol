// SPDX-License-Identifier: SEE LICENSE IN LICENSE
pragma solidity ^0.8.28;

import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC721/IERC721.sol";
//价格预言机 
import {
    AggregatorV3Interface
} from "@chainlink/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";

import "hardhat/console.sol";

contract NftAuction is Initializable, UUPSUpgradeable {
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
        // 参与竞价的资产类型 0x 地址表示eth 其他表示erc20
        // 0x0000000000000000000000000000000000000000 表示eth
        // 其他地址表示erc20资产
        address tokenAddress;
    }

    // 状态变量
    mapping(uint256 => Auction) public auctions;
    //下一个拍卖ID
    uint256 public nextAuctionId;
    //管理员地址
    address public admin;
    // 基础手续费比例 (以基点表示，100基点 = 1%)
    uint256 public baseFeeBasisPoints;
    // 动态手续费阈值 (ETH)
    uint256 public dynamicFeeThreshold;
    // 动态手续费比例 (以基点表示，100基点 = 1%)
    uint256 public dynamicFeeBasisPoints;

    // 链上资产价格查询合约
    // AggregatorV3Interface internal priceETHFeed;

    mapping(address => AggregatorV3Interface) public priceFeeds;

    function initialize() public initializer {
        admin = msg.sender;
        baseFeeBasisPoints = 500; // 默认基础手续费 5% (500基点)
        dynamicFeeThreshold = 10 ether; // 默认动态手续费阈值 10 ETH
        dynamicFeeBasisPoints = 300; // 默认动态手续费 3% (300基点)
    }

    // 计算法拍品的动态手续费
    function calculateFee(uint256 ethAmount) public view returns (uint256) {
        uint256 feeBasisPoints = baseFeeBasisPoints;

        // 如果拍卖金额超过动态手续费阈值，则使用动态手续费比例
        if (ethAmount >= dynamicFeeThreshold) {
            feeBasisPoints = dynamicFeeBasisPoints;
        }

        return (ethAmount * feeBasisPoints) / 10000; // 10000基点 = 100%
    }

    // 设置基础手续费比例 (以基点表示，100基点 = 1%)
    function setBaseFeeBasisPoints(uint256 _baseFeeBasisPoints) public {
        require(
            msg.sender == admin,
            "Only admin can set base fee basis points"
        );
        require(
            _baseFeeBasisPoints <= 1000,
            "Base fee basis points must be <= 1000 (10%)"
        );
        baseFeeBasisPoints = _baseFeeBasisPoints;
    }

    // 设置动态手续费阈值
    function setDynamicFeeThreshold(uint256 _dynamicFeeThreshold) public {
        require(
            msg.sender == admin,
            "Only admin can set dynamic fee threshold"
        );
        dynamicFeeThreshold = _dynamicFeeThreshold;
    }

    // 设置动态手续费比例 (以基点表示，100基点 = 1%)
    function setDynamicFeeBasisPoints(uint256 _dynamicFeeBasisPoints) public {
        require(
            msg.sender == admin,
            "Only admin can set dynamic fee basis points"
        );
        require(
            _dynamicFeeBasisPoints <= 1000,
            "Dynamic fee basis points must be <= 1000 (10%)"
        );
        dynamicFeeBasisPoints = _dynamicFeeBasisPoints;
    }

    // tokenAddress 代币地址   _priceETHFeed 喂价合约
    function setPriceFeed(address tokenAddress, address _priceETHFeed) public {
        //priceETHFeed = AggregatorV3Interface(_priceETHFeed);
        priceFeeds[tokenAddress] = AggregatorV3Interface(_priceETHFeed);
    }
    // ETH ->USD =>3168 1131 0000=》3168.1131
    // USDC ->USD =>9998 6931 -》0.99986931
    function getChainlinkDataFeedLatestAnswer(
        address tokenAddress
    ) public view returns (int256) {
        AggregatorV3Interface priceFeed = priceFeeds[tokenAddress];
        // prettier-ignore
        (
            /* uint80 roundId */,
            int256 answer,
            /*uint256 startedAt*/,
            /*uint256 updatedAt*/,
            /*uint80 answeredInRound*/
        ) = priceFeed.latestRoundData();
        return answer;
    }

    //创建拍卖
    function createAuction(
        uint256 duration,
        uint256 startPrice,
        address nftContract,
        uint256 tokenId
    ) public {
        // 只有管理员可以创建拍卖
        require(msg.sender == admin, "Only admin can create auctions");
        //检查参数
        require(duration >= 10, "Duration must be greater than 10");
        require(startPrice > 0, "Start price must be greater than 0");

        // 转移NFT到合约
        // IERC721(nftContract).approve(address(this), tokenId);
        IERC721(nftContract).transferFrom(msg.sender, address(this), tokenId);

        auctions[nextAuctionId] = Auction({
            seller: msg.sender,
            duration: duration,
            startPrice: startPrice,
            ended: false,
            highestBidder: address(0),
            highestBid: 0,
            startTime: block.timestamp,
            nftContract: nftContract,
            tokenId: tokenId,
            tokenAddress: address(0)
        });
        nextAuctionId++;
    }

    //买家参与买单
    // TOOD:ERC20 也能参与
    function placeBid(
        uint256 auctionId,
        uint256 amount,
        address _tokenAddress
    ) public payable {
        Auction storage auction = auctions[auctionId];
        //检查拍卖是否存在
        require(auction.seller != address(0), "Auction does not exist");
        //检查拍卖是否已结束
        require(!auction.ended, "Auction has ended");
        //检查出价是否在拍卖持续时间内
        require(
            block.timestamp < auction.startTime + auction.duration,
            "Bid must be placed within auction duration"
        );

        uint payValue;
        //检查出价是否大于当前最高出价  且  大于起拍价格
        if (_tokenAddress != address(0)) {
            // 检查是否是 ERC20 资产
            payValue =
                amount *
                uint(getChainlinkDataFeedLatestAnswer(_tokenAddress));
        } else {
            // 处理ETH
            amount = msg.value;

            payValue =
                amount *
                uint(getChainlinkDataFeedLatestAnswer(address(0)));
        }

        uint startPriceValue = auction.startPrice *
            uint(getChainlinkDataFeedLatestAnswer(auction.tokenAddress));

        uint highestBidValue = auction.highestBid *
            uint(getChainlinkDataFeedLatestAnswer(auction.tokenAddress));

        require(
            payValue >= startPriceValue && payValue > highestBidValue,
            "Bid must be greater than start price and highest bid"
        );

        // 转移ERC20 到合约
        if (_tokenAddress != address(0)) {
            // 1. 检查是否指定了 ERC20 代币地址
            IERC20(_tokenAddress).transferFrom(
                // 2. 调用 ERC20 的授权转移函数
                msg.sender, // 3. 代币转出地址（用户地址）
                address(this), // 4. 代币转入地址（当前合约地址）
                amount // 5. 转移的代币数量（带小数位，需符合 ERC20 代币的 decimals）
            );
        }
        // 退还前最高价
        if (auction.highestBid > 0) {
            // 退回之前的最高出价者
            if (auction.tokenAddress == address(0)) {
                // auction.tokenAddress = _tokenAddress;
                payable(auction.highestBidder).transfer(auction.highestBid);
            } else {
                // 退回之前的ERC20
                IERC20(auction.tokenAddress).transfer(
                    auction.highestBidder,
                    auction.highestBid
                );
            }
        }
        //更新最高出价者和最高价格
        auction.tokenAddress = _tokenAddress;
        auction.highestBid = amount;
        auction.highestBidder = msg.sender;
    }

    // 结束拍卖
    function endAuction(uint256 auctionId) public {
        Auction storage auction = auctions[auctionId];
        //检查拍卖是否存在
        require(auction.seller != address(0), "Auction does not exist");
        //检查拍卖是否已结束
        require(
            !auction.ended &&
                auction.startTime + auction.duration < block.timestamp,
            "Auction has ended"
        );
        require(auction.highestBidder != address(0), "No bids placed");

        // 计算手续费
        uint256 fee = calculateFee(auction.highestBid);
        uint256 sellerAmount = auction.highestBid - fee;

        // 结束拍卖
        auction.ended = true;

        // 转移NFT到最高出价者-买家
        IERC721(auction.nftContract).safeTransferFrom(
            address(this), // NFT 在合约中
            auction.highestBidder,
            auction.tokenId
        );

        // 转移全部资金给卖家
        //payable(auction.seller).transfer(auction.highestBid);

        // 转移资金：根据代币类型分别处理
        if (auction.tokenAddress == address(0)) {
            // ETH 转账
            payable(auction.seller).transfer(sellerAmount); //  转账扣除手续费后的金额
            // 转移手续费给平台管理员
            if (fee > 0) {
                payable(admin).transfer(fee); // 平台收取手续费
            }
        } else {
            // ERC20 转账
            IERC20(auction.tokenAddress).transfer(auction.seller, sellerAmount);
            if (fee > 0) {
                IERC20(auction.tokenAddress).transfer(admin, fee);
            }
        }
    }

    // UUPS 授权升级
    function _authorizeUpgrade(
        address /*newImplementation*/
    ) internal view override {
        // 只有管理员可以升级合约
        require(msg.sender == admin, "Only admin can upgrade contract");
    }
}
