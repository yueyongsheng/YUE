const { ethers, deployments, upgrades } = require("hardhat");
const { expect } = require("chai")

describe("Test upgrade", async function () {
    it("Should create an auction", async function () {
        // 1.部署业务合约
        await deployments.fixture(["deployNftAuction"]);

        const mftAuctionProxy = await deployments.get("NftAuctionProxy");
        // 2.调用 createAuction  方法创建拍卖
        const nftAuction = await ethers.getContractAt("NftAuction", mftAuctionProxy.address);

        await nftAuction.createAuction(
            100 * 1000,
            ethers.parseEther("0.01"),
            ethers.ZeroAddress,
            1
        );
        const auction = await nftAuction.auctions(0);
        console.log("创建拍卖成功", auction);
        const implAddress1 = await upgrades.erc1967.getImplementationAddress(mftAuctionProxy.address);

        //3.升级合约
        await deployments.fixture(["upgradeNftAuction"]);

        const implAddress2 = await upgrades.erc1967.getImplementationAddress(mftAuctionProxy.address);

        // 读取V2测试函数
        const nftAuctionv2 = await ethers.getContractAt("NftAuctionV2", mftAuctionProxy.address);

        const helllo = await nftAuctionv2.testHello();
        console.log("testHello return:", helllo);

        //4.读取合约 auction[0]
        const auction2 = await nftAuctionv2.auctions(0);
        console.log("升级后读取拍卖成功", auction2);

        expect(auction2.startTime).to.equal(auction.startTime);
        //验证不相等      
        expect(implAddress1).to.not.equal(implAddress2);

        // const Contract = await ethers.getContractFactory("NftAuction");
        // const contract = await Contract.deploy();
        // await contract.waitForDeployment();

        // await contract.createAuction(
        //     100 * 1000,
        //     ethers.parseEther("0.00000000000000001"),
        //     ethers.ZeroAddress,
        //     1);

        // const auction = await contract.auctions(0);

        // console.log(auction);
    });
});