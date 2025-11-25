// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import "@openzeppelin/contracts/token/ERC721/IERC721Receiver.sol";
import "@openzeppelin/contracts/token/ERC721/extensions/IERC721Metadata.sol";
import "@openzeppelin/contracts/utils/Address.sol";
import "@openzeppelin/contracts/utils/Context.sol";
import "@openzeppelin/contracts/utils/Strings.sol";
import "@openzeppelin/contracts/utils/introspection/ERC165.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title SimpleERC721
 * @dev 基于 ERC721 标准的简单NFT合约，支持铸造、转账、元数据功能
 */
contract SimpleERC721 is Context, ERC165, IERC721, IERC721Metadata, Ownable {
    using Address for address;
    using Strings for uint256;

    // ========== 状态变量 ==========
    string private _name;            // NFT名称
    string private _symbol;          // NFT符号
    string public baseURI;           // 基础URI，用于生成tokenURI
    string public baseExtension;     // URI扩展名（如 ".json"）
    uint256 public nextTokenId;      // 下一个tokenId
    address public immutable minter; // 铸造者地址（仅铸造者可铸造NFT）

    // Token所有权映射：tokenId => owner
    mapping(uint256 => address) private _owners;
    
    // 账户余额映射：owner => balance
    mapping(address => uint256) private _balances;
    
    // Token授权映射：tokenId => approved address
    mapping(uint256 => address) private _tokenApprovals;
    
    // 操作者授权映射：owner => operator => approved
    mapping(address => mapping(address => bool)) private _operatorApprovals;
    
    // Token URI映射：tokenId -> 自定义URI（可选）
    mapping(uint256 => string) private _tokenURIs;

    // ========== 事件定义 ==========
    /**
     * @dev 铸造事件：当创建新的NFT时触发
     * @param to NFT接收者地址
     * @param tokenId NFT的唯一标识符
     */
    event Mint(address indexed to, uint256 indexed tokenId);

    /**
     * @dev 设置基础URI事件
     * @param baseURI 新的基础URI
     */
    event SetBaseURI(string baseURI);

    /**
     * @dev 设置tokenURI事件
     * @param tokenId NFT的唯一标识符
     * @param uri 新的tokenURI
     */
    event SetTokenURI(uint256 indexed tokenId, string uri);

    // ========== 修饰器 ==========
    /**
     * @dev 仅铸造者可调用
     */
    modifier onlyMinter() {
        require(msg.sender == minter, "SimpleERC721: caller is not the minter");
        _;
    }

    // ========== 构造函数 ==========
    /**
     * @dev 初始化NFT合约信息
     * @param name_ NFT名称
     * @param symbol_ NFT符号
     * @param baseURI_ 基础URI
     */
    constructor(
        string memory name_,
        string memory symbol_,
        string memory baseURI_
    ) Ownable(msg.sender) {
        _name = name_;
        _symbol = symbol_;
        baseURI = baseURI_;
        baseExtension = ".json";
        nextTokenId = 1;
        minter = msg.sender; // 部署者为铸造者
    }

    // ========== ERC165 标准函数 ==========
    /**
     * @dev 检查合约是否支持指定接口
     * @param interfaceId 接口标识符
     * @return 是否支持该接口
     */
    function supportsInterface(bytes4 interfaceId) public view override(ERC165, IERC165) returns (bool) {
        return
            interfaceId == type(IERC721).interfaceId ||
            interfaceId == type(IERC721Metadata).interfaceId ||
            super.supportsInterface(interfaceId);
    }

    // ========== ERC721 Metadata 标准函数 ==========
    /**
     * @dev 获取NFT名称
     * @return NFT名称
     */
    function name() public view override returns (string memory) {
        return _name;
    }

    /**
     * @dev 获取NFT符号
     * @return NFT符号
     */
    function symbol() public view override returns (string memory) {
        return _symbol;
    }

    /**
     * @dev 获取NFT的URI
     * @param tokenId NFT的唯一标识符
     * @return NFT的URI
     */
    function tokenURI(uint256 tokenId) public view override returns (string memory) {
        require(_exists(tokenId), "SimpleERC721: URI query for nonexistent token");
        
        // 如果为该tokenId设置了自定义URI，则返回自定义URI
        string memory _tokenURI = _tokenURIs[tokenId];
        if (bytes(_tokenURI).length > 0) {
            return _tokenURI;
        }
        
        // 否则返回基于baseURI的默认URI
        if (bytes(baseURI).length > 0) {
            return string(abi.encodePacked(baseURI, _toString(tokenId), baseExtension));
        }
        
        return "";
    }

    // ========== ERC721 核心函数 ==========
    /**
     * @dev 获取指定地址拥有的NFT数量
     * @param owner 查询地址
     * @return 拥有的NFT数量
     */
    function balanceOf(address owner) public view override returns (uint256) {
        require(owner != address(0), "SimpleERC721: balance query for the zero address");
        return _balances[owner];
    }

    /**
     * @dev 获取指定NFT的所有者
     * @param tokenId NFT的唯一标识符
     * @return NFT所有者地址
     */
    function ownerOf(uint256 tokenId) public view override returns (address) {
        address owner = _owners[tokenId];
        require(owner != address(0), "SimpleERC721: owner query for nonexistent token");
        return owner;
    }

    /**
     * @dev 安全转移NFT（检查接收者是否能处理NFT）
     * @param from 当前所有者地址
     * @param to 新所有者地址
     * @param tokenId NFT的唯一标识符
     */
    function safeTransferFrom(
        address from,
        address to,
        uint256 tokenId
    ) public override {
        safeTransferFrom(from, to, tokenId, "");
    }

    /**
     * @dev 安全转移NFT（带额外数据）
     * @param from 当前所有者地址
     * @param to 新所有者地址
     * @param tokenId NFT的唯一标识符
     * @param data 额外数据
     */
    function safeTransferFrom(
        address from,
        address to,
        uint256 tokenId,
        bytes memory data
    ) public override {
        transferFrom(from, to, tokenId);
        require(
            _checkOnERC721Received(from, to, tokenId, data),
            "SimpleERC721: transfer to non ERC721Receiver implementer"
        );
    }

    /**
     * @dev 转移NFT所有权
     * @param from 当前所有者地址
     * @param to 新所有者地址
     * @param tokenId NFT的唯一标识符
     */
    function transferFrom(
        address from,
        address to,
        uint256 tokenId
    ) public override {
        // 检查调用者是否有权转移该NFT
        require(_isApprovedOrOwner(_msgSender(), tokenId), "SimpleERC721: transfer caller is not owner nor approved");

        _transfer(from, to, tokenId);
    }

    /**
     * @dev 授权地址管理指定NFT
     * @param to 被授权地址
     * @param tokenId NFT的唯一标识符
     */
    function approve(address to, uint256 tokenId) public override {
        address owner = ownerOf(tokenId);
        require(to != owner, "SimpleERC721: approval to current owner");

        require(
            _msgSender() == owner || isApprovedForAll(owner, _msgSender()),
            "SimpleERC721: approve caller is not owner nor approved for all"
        );

        _approve(to, tokenId);
    }

    /**
     * @dev 获取指定NFT的被授权地址
     * @param tokenId NFT的唯一标识符
     * @return 被授权地址
     */
    function getApproved(uint256 tokenId) public view override returns (address) {
        require(_exists(tokenId), "SimpleERC721: approved query for nonexistent token");

        return _tokenApprovals[tokenId];
    }

    /**
     * @dev 授权或取消授权操作者管理所有NFT
     * @param operator 操作者地址
     * @param approved 是否授权
     */
    function setApprovalForAll(address operator, bool approved) public override {
        require(operator != _msgSender(), "SimpleERC721: approve to caller");

        _operatorApprovals[_msgSender()][operator] = approved;
        emit IERC721.ApprovalForAll(_msgSender(), operator, approved);
    }

    /**
     * @dev 查询操作者是否被授权管理所有NFT
     * @param owner 所有者地址
     * @param operator 操作者地址
     * @return 是否被授权
     */
    function isApprovedForAll(address owner, address operator) public view override returns (bool) {
        return _operatorApprovals[owner][operator];
    }

    // ========== 扩展功能 ==========
    /**
     * @dev 设置基础URI
     * @param baseURI_ 新的基础URI
     */
    function setBaseURI(string memory baseURI_) external onlyOwner {
        baseURI = baseURI_;
        emit SetBaseURI(baseURI_);
    }

    /**
     * @dev 设置基础扩展名
     * @param baseExtension_ 新的基础扩展名
     */
    function setBaseExtension(string memory baseExtension_) external onlyOwner {
        baseExtension = baseExtension_;
    }

    /**
     * @dev 为特定tokenId设置自定义URI
     * @param tokenId NFT的唯一标识符
     * @param _tokenURI 新的tokenURI
     */
    function setTokenURI(uint256 tokenId, string memory _tokenURI) external onlyOwner {
        require(_exists(tokenId), "SimpleERC721: URI set of nonexistent token");
        _tokenURIs[tokenId] = _tokenURI;
        emit SetTokenURI(tokenId, _tokenURI);
    }

    // ========== 铸造功能 ==========
    /**
     * @dev 铸造新的NFT
     * @param to NFT接收者地址
     * @return 新铸造的NFT的tokenId
     */
    function mint(address to) external onlyMinter returns (uint256) {
        uint256 tokenId = nextTokenId;
        nextTokenId++;
        
        _mint(to, tokenId);
        emit Mint(to, tokenId);
        
        return tokenId;
    }

    /**
     * @dev 批量铸造NFT
     * @param to NFT接收者地址
     * @param count 铸造数量
     */
    function mintBatch(address to, uint256 count) external onlyMinter {
        for (uint256 i = 0; i < count; i++) {
            uint256 tokenId = nextTokenId;
            nextTokenId++;
            
            _mint(to, tokenId);
            emit Mint(to, tokenId);
        }
    }

    // ========== 内部函数 ==========
    /**
     * @dev 铸造NFT
     * @param to NFT接收者地址
     * @param tokenId NFT的唯一标识符
     */
    function _mint(address to, uint256 tokenId) internal virtual {
        require(to != address(0), "SimpleERC721: mint to the zero address");
        require(!_exists(tokenId), "SimpleERC721: token already minted");

        _beforeTokenTransfer(address(0), to, tokenId);

        _balances[to] += 1;
        _owners[tokenId] = to;

        emit IERC721.Transfer(address(0), to, tokenId);

        _afterTokenTransfer(address(0), to, tokenId);
    }

    /**
     * @dev 转移NFT所有权
     * @param from 当前所有者地址
     * @param to 新所有者地址
     * @param tokenId NFT的唯一标识符
     */
    function _transfer(
        address from,
        address to,
        uint256 tokenId
    ) internal virtual {
        require(ownerOf(tokenId) == from, "SimpleERC721: transfer from incorrect owner");
        require(to != address(0), "SimpleERC721: transfer to the zero address");

        _beforeTokenTransfer(from, to, tokenId);

        // 清除先前的授权
        _approve(address(0), tokenId);

        _balances[from] -= 1;
        _balances[to] += 1;
        _owners[tokenId] = to;

        emit IERC721.Transfer(from, to, tokenId);

        _afterTokenTransfer(from, to, tokenId);
    }

    /**
     * @dev 授权地址管理指定NFT
     * @param to 被授权地址
     * @param tokenId NFT的唯一标识符
     */
    function _approve(address to, uint256 tokenId) internal virtual {
        _tokenApprovals[tokenId] = to;
        emit IERC721.Approval(ownerOf(tokenId), to, tokenId);
    }

    /**
     * @dev 检查调用者是否有权操作指定NFT
     * @param spender 调用者地址
     * @param tokenId NFT的唯一标识符
     * @return 是否有权操作
     */
    function _isApprovedOrOwner(address spender, uint256 tokenId) internal view virtual returns (bool) {
        require(_exists(tokenId), "SimpleERC721: operator query for nonexistent token");
        address owner = ownerOf(tokenId);
        
        return (spender == owner || 
                getApproved(tokenId) == spender || 
                isApprovedForAll(owner, spender));
    }

    /**
     * @dev 检查tokenId是否存在
     * @param tokenId NFT的唯一标识符
     * @return tokenId是否存在
     */
    function _exists(uint256 tokenId) internal view virtual returns (bool) {
        return _owners[tokenId] != address(0);
    }

    /**
     * @dev 转移前钩子函数
     * @param from 转移发起地址
     * @param to 转移接收地址
     * @param tokenId NFT的唯一标识符
     */
    function _beforeTokenTransfer(
        address from,
        address to,
        uint256 tokenId
    ) internal virtual {}

    /**
     * @dev 转移后钩子函数
     * @param from 转移发起地址
     * @param to 转移接收地址
     * @param tokenId NFT的唯一标识符
     */
    function _afterTokenTransfer(
        address from,
        address to,
        uint256 tokenId
    ) internal virtual {}

    /**
     * @dev 检查接收者是否能处理ERC721
     * @param from 转移发起地址
     * @param to 转移接收地址
     * @param tokenId NFT的唯一标识符
     * @param data 额外数据
     * @return 是否能处理
     */
    function _checkOnERC721Received(
        address from,
        address to,
        uint256 tokenId,
        bytes memory data
    ) private returns (bool) {
        if (to.code.length > 0) {
            try IERC721Receiver(to).onERC721Received(_msgSender(), from, tokenId, data) returns (bytes4 retval) {
                return retval == IERC721Receiver.onERC721Received.selector;
            } catch (bytes memory reason) {
                if (reason.length == 0) {
                    revert("SimpleERC721: transfer to non ERC721Receiver implementer");
                } else {
                    /// @solidity memory-safe-assembly
                    assembly {
                        revert(add(32, reason), mload(reason))
                    }
                }
            }
        } else {
            return true;
        }
    }

    /**
     * @dev 将uint256转换为string
     * @param value 要转换的数值
     * @return 转换后的字符串
     */
    function _toString(uint256 value) internal pure returns (string memory) {
        if (value == 0) {
            return "0";
        }
        uint256 temp = value;
        uint256 digits;
        while (temp != 0) {
            digits++;
            temp /= 10;
        }
        bytes memory buffer = new bytes(digits);
        while (value != 0) {
            digits -= 1;
            buffer[digits] = bytes1(uint8(48 + uint256(value % 10)));
            value /= 10;
        }
        return string(buffer);
    }
}