// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "@chainlink/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";

contract MockPriceFeed {
    int256 public price;
    uint8 public decimalsValue;
    string public descriptionStr;
    uint256 public versionNum;

    constructor(int256 _price, uint8 _decimals) {
        price = _price;
        decimalsValue = _decimals;
        descriptionStr = "Mock Price Feed";
        versionNum = 1;
    }

    function latestRoundData()
        external
        view
        returns (
            uint80 roundId,
            int256 answer,
            uint256 startedAt,
            uint256 updatedAt,
            uint80 answeredInRound
        )
    {
        return (0, price, 0, block.timestamp, 0);
    }

    function decimals() external view returns (uint8) {
        return decimalsValue;
    }

    function description() external view returns (string memory) {
        return descriptionStr;
    }

    function version() external view returns (uint256) {
        return versionNum;
    }

    function getRoundData(uint80 _roundId)
        external
        view
        returns (
            uint80 roundId,
            int256 answer,
            uint256 startedAt,
            uint256 updatedAt,
            uint80 answeredInRound
        )
    {
        return (0, price, 0, block.timestamp, 0);
    }

    function setPrice(int256 _price) external {
        price = _price;
    }
}