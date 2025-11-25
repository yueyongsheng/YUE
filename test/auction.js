const { ethers, deployments } = require("hardhat");
const { expect } = require("chai");

describe("Test auction", async function () {
    it("Should be ok", async function () {
        await main();
    });
    
    it("Should test dynamic fee calculation and deduction", async function () {
        await feeTest();
    });
})

async function main() {
    // 部署 NftAuction 合约
    await deployments.fixture(["deployNftAuction"]);
    const nftAuctionProxy = await deployments.get("NftAuctionProxy");

    // 获取部署用户地址
    const [signer, buyer] = await ethers.getSigners();

    // 1. 部署 TestERC721 合约
    const TestERC721 = await ethers.getContractFactory("TestERC721");
    const testERC721 = await TestERC721.deploy();
    await testERC721.waitForDeployment();
    const testERC721Address = await testERC721.getAddress();
    console.log("TestERC721 合约地址:", testERC721Address);

    // min 10个 NFT
    for (let i = 0; i < 10; i++) {
        await testERC721.mint(signer.address, i + 1);
    }

    const tokenId = 1;
    // 2.调用 createAuction 函数创建拍卖
    const nftAuction = await ethers.getContractAt("NftAuction", nftAuctionProxy.address);

    // 部署 MockPriceFeed 合约
    const MockPriceFeed = await ethers.getContractFactory("MockPriceFeed");
    const mockPriceFeed = await MockPriceFeed.deploy(300000000000, 8); // 3000 USD/ETH, 8 decimals
    await mockPriceFeed.waitForDeployment();
    
    // 设置价格源
    await nftAuction.setPriceFeed(ethers.ZeroAddress, await mockPriceFeed.getAddress());

    // 给代理合约授权
    await testERC721.connect(signer).setApprovalForAll(nftAuctionProxy.address, true);

    await nftAuction.createAuction(10, ethers.parseEther("0.01"), testERC721Address, tokenId);

    const auction = await nftAuction.auctions(0);
    console.log("创建拍卖成功", auction);

    // 3. 购买者参与拍卖
    await nftAuction.connect(buyer).placeBid(0, ethers.parseEther("0.02"), ethers.ZeroAddress, { value: ethers.parseEther("0.02") });  
    const auctionAfterBid = await nftAuction.auctions(0);
    console.log("购买者参与拍卖后", auctionAfterBid);

    // 4.结束拍卖
    // 等待10s
    await new Promise(resolve => setTimeout(resolve, 10 * 1000));
    await nftAuction.connect(signer).endAuction(0);

    // 验证结果
    const auctionEnded = await nftAuction.auctions(0);
    console.log("拍卖结束后", auctionEnded);
    expect(auctionEnded.highestBidder).to.equal(buyer.address);
    expect(auctionEnded.highestBid).to.be.greaterThan(ethers.parseEther("0.01"));

    // 验证NFT 所有权
    const ownerAfterAuction = await testERC721.ownerOf(tokenId);
    console.log("拍卖结束后NFT 所有权:", ownerAfterAuction);
    expect(ownerAfterAuction).to.equal(buyer.address);
}

async function feeTest() {
    // 部署 NftAuction 合约
    await deployments.fixture(["deployNftAuction"]);
    const nftAuctionProxy = await deployments.get("NftAuctionProxy");

    // 获取部署用户地址
    const [signer, buyer] = await ethers.getSigners();

    // 1. 部署 TestERC721 合约
    const TestERC721 = await ethers.getContractFactory("TestERC721");
    const testERC721 = await TestERC721.deploy();
    await testERC721.waitForDeployment();
    const testERC721Address = await testERC721.getAddress();
    console.log("TestERC721 合约地址:", testERC721Address);

    // mint 20个 NFT
    for (let i = 0; i < 20; i++) {
        await testERC721.mint(signer.address, i + 1);
    }

    // 2. 获取合约实例
    const nftAuction = await ethers.getContractAt("NftAuction", nftAuctionProxy.address);

    // 部署 MockPriceFeed 合约---模拟价格信息
    const MockPriceFeed = await ethers.getContractFactory("MockPriceFeed");
    const mockPriceFeed = await MockPriceFeed.deploy(300000000000, 8); // 3000 USD/ETH, 8 decimals
    await mockPriceFeed.waitForDeployment();

    // 设置价格源
    await nftAuction.setPriceFeed(ethers.ZeroAddress, await mockPriceFeed.getAddress());

    // 给代理合约授权
    await testERC721.connect(signer).setApprovalForAll(nftAuctionProxy.address, true);


    console.log("-----基础手续费 (5%)");
    const tokenId1 = 1;
    await nftAuction.createAuction(10, ethers.parseEther("0.01"), testERC721Address, tokenId1);
    console.log("创建第一个拍卖成功 (拍卖ID: 0)");

    // 记录卖家初始余额
    let initialBalance = await ethers.provider.getBalance(signer.address);
   console.log("卖家初始余额：", ethers.formatEther(initialBalance), "ETH");

    // 购买者出价 5 ETH (小于 10 ETH 阈值)
    const lowBidAmount = ethers.parseEther("5");
    await nftAuction.connect(buyer).placeBid(0, lowBidAmount, ethers.ZeroAddress, { value: lowBidAmount });
    console.log("买家出价:", ethers.formatEther(lowBidAmount), "ETH");

    // 等待并结束拍卖
    await new Promise(resolve => setTimeout(resolve, 10 * 1000));
    let tx = await nftAuction.connect(signer).endAuction(0);
    let receipt = await tx.wait();
    let gasCost = receipt.gasUsed * receipt.gasPrice;

    // 验证基础手续费 (5%)
    const baseFeeBasisPoints = 500n;
    const expectedBaseFee = (lowBidAmount * baseFeeBasisPoints) / 10000n;
    const expectedBaseSellerAmount = lowBidAmount - expectedBaseFee;

    console.log("出价金额:", ethers.formatEther(lowBidAmount), "ETH");
    console.log("预期手续费 (5%):", ethers.formatEther(expectedBaseFee), "ETH");
    console.log("预期卖家收到:", ethers.formatEther(expectedBaseSellerAmount), "ETH");

    // 验证余额变化 (signer 既是卖家又是管理员，应该收到全部金额)
    let finalBalance = await ethers.provider.getBalance(signer.address);
    let actualBalanceChange = finalBalance - initialBalance + gasCost;
    console.log("实际余额变化:", ethers.formatEther(actualBalanceChange), "ETH");

    expect(actualBalanceChange).to.equal(lowBidAmount);

    // 验证NFT所有权
    let owner1 = await testERC721.ownerOf(tokenId1);
    expect(owner1).to.equal(buyer.address);

    console.log("-----动态手续费 (3%)");

    const tokenId2 = 2;
    await nftAuction.createAuction(10, ethers.parseEther("0.01"), testERC721Address, tokenId2);
    console.log("创建第二个拍卖成功 (拍卖ID: 1)");

    // 记录卖家初始余额
    initialBalance = await ethers.provider.getBalance(signer.address);
   console.log("卖家初始余额：", ethers.formatEther(initialBalance), "ETH");

    // 购买者出价 15 ETH (大于 10 ETH 阈值)
    const highBidAmount = ethers.parseEther("15");
    await nftAuction.connect(buyer).placeBid(1, highBidAmount, ethers.ZeroAddress, { value: highBidAmount });
    console.log("买家出价:", ethers.formatEther(highBidAmount), "ETH");

    // 等待并结束拍卖
    await new Promise(resolve => setTimeout(resolve, 10 * 1000));
    tx = await nftAuction.connect(signer).endAuction(1);
    receipt = await tx.wait();
    gasCost = receipt.gasUsed * receipt.gasPrice;

    // 验证动态手续费 (3%)
    const dynamicFeeBasisPoints = 300n;
    const expectedDynamicFee = (highBidAmount * dynamicFeeBasisPoints) / 10000n;
    const expectedDynamicSellerAmount = highBidAmount - expectedDynamicFee;

    console.log("出价金额:", ethers.formatEther(highBidAmount), "ETH");
    console.log("预期手续费 (3%):", ethers.formatEther(expectedDynamicFee), "ETH");
    console.log("预期卖家收到:", ethers.formatEther(expectedDynamicSellerAmount), "ETH");

    // 验证余额变化
    finalBalance = await ethers.provider.getBalance(signer.address);
    actualBalanceChange = finalBalance - initialBalance + gasCost;
    console.log("实际余额变化:", ethers.formatEther(actualBalanceChange), "ETH");

    expect(actualBalanceChange).to.equal(highBidAmount);

    // 验证NFT所有权
    let owner2 = await testERC721.ownerOf(tokenId2);
    expect(owner2).to.equal(buyer.address);
}