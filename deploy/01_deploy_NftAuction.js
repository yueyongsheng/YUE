const { ethers, deployments, upgrades } = require("hardhat");

const fs = require("fs");
const path = require("path");

module.exports = async function ({ getNamedAccounts, deployments }) {
    const { save } = deployments;
    const { deployer } = await getNamedAccounts();

    console.log("部署用户地址：", deployer);

    const NftAuction = await ethers.getContractFactory("NftAuction");
    //通过代理部署合约
    const proxy = await upgrades.deployProxy(NftAuction, [], {
        initializers: "initialize"
    });
    await proxy.waitForDeployment();

    const proxyAddress = await proxy.getAddress();
    console.log("代理合约地址:", proxyAddress);
    const implAddress = await upgrades.erc1967.getImplementationAddress(proxyAddress);
    console.log("实现合约地址:", implAddress);
    // __dirname：当前脚本的绝对目录
    const storePath = path.resolve(__dirname, "./.cache/proxyNftAuction.json");
    // 确保目录存在
    const cacheDir = path.dirname(storePath);
    if (!fs.existsSync(cacheDir)) {
        fs.mkdirSync(cacheDir, { recursive: true });
    }
    fs.writeFileSync(
        storePath,
        JSON.stringify({
            proxyAddress,
            implAddress,
            abi: NftAuction.interface.format("json"),
        }, null, 2));

    await save("NftAuctionProxy", {
        abi: NftAuction.interface.format("json"),// 生成 NftAuction 合约的 ABI
        address: proxyAddress,                   // 代理合约的部署地址
        // args: [],                             // 若代理合约无构造参数，可注释或留空
        //log: true,                            // 若需要打印日志，取消注释
    })
};

module.exports.tags = ["deployNftAuction"];

