// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

/**
 * @title ProvenanceAndWarranty
 * @dev 分散式产品溯源与保修管理合约。
 * 实现产品生命周期追踪、所有权转移和基于智能合约的保修管理。
 */
contract ProvenanceAndWarranty {

    // ================== 数据结构和枚举定义 ==================

    // 定义所有权转移的类型，用于历史记录追踪
    enum TransferType { 
        ManufactureToRetailer, // 制造商转移给零售商
        RetailSale,            // 零售商转移给客户
        Resale                 // 客户之间的转售
    }

    // 记录产品每一次所有权转移的详情
    struct OwnershipRecord {
        address from;                 // 转移方地址
        address to;                   // 接收方地址
        uint256 timestamp;            // 转移时间戳
        TransferType transferType;    // 转移类型
    }

    // 产品保修详情，所有逻辑都在合约中实现
    struct WarrantyDetails {
        uint256 startDate;              // 保修开始日期
        uint256 expirationDate;         // 保修到期日期
        uint8 maxClaims;                // 允许的最大索赔次数 (0-255)
        uint8 claimsUsed;               // 已使用的索赔次数
        bool isActive;                  // 当前是否有效
    }

    // 完整的单一产品记录结构体
    struct Product {
        bytes32 productID;              // 产品的唯一 ID (使用 bytes32 节省 Gas)
        string modelDetails;            // 产品型号详情 (e.g., "SmartWatch X")
        address manufacturer;           // 制造商地址
        address currentOwner;           // 当前所有者地址
        WarrantyDetails warranty;       // 保修细节
        OwnershipRecord[] ownershipHistory; // 所有权转移历史数组
        uint256 manufactureTimestamp;   // 制造时间戳
    }

    // ================== 状态变量和权限管理 ==================

    // 存储所有产品记录：产品ID(bytes32) -> Product 结构体
    mapping(bytes32 => Product) private products;
    
    // 角色地址定义
    address public immutable manufacturerAddress;
    mapping(address => bool) public isRetailer;
    mapping(address => bool) public isServiceCenter;

    // ================== 事件 (Events) - 日志打印 ==================

    // 产品注册事件
    event ProductRegistered(bytes32 indexed productID, address indexed manufacturer, string model);
    // 所有权转移事件
    event OwnershipTransferred(bytes32 indexed productID, address indexed from, address indexed to, TransferType transferType);
    // 客户请求保修服务事件（通知服务中心）
    event WarrantyRequested(bytes32 indexed productID, address indexed customer);
    // 服务中心记录服务操作事件
    event ServiceActionLogged(
        bytes32 indexed productID, 
        address indexed serviceCenter, 
        uint8 newClaimsCount, 
        bool isActive
    );

    // ================== 构造函数和权限修饰符 ==================

    /**
     * @dev 构造函数：初始化唯一的制造商地址。
     * @param _initialManufacturer 部署合约时指定的制造商地址。
     */
    constructor(address _initialManufacturer) {
        manufacturerAddress = _initialManufacturer;
    }

    // 仅制造商可调用
    modifier onlyManufacturer() {
        require(msg.sender == manufacturerAddress, "P_W: Not Manufacturer.");
        _;
    }

    // 仅注册的零售商可调用
    modifier onlyRetailer() {
        require(isRetailer[msg.sender], "P_W: Not Retailer.");
        _;
    }
    
    // 仅当前所有者（客户）可调用
    modifier onlyCurrentOwner(bytes32 _productID) {
        require(products[_productID].currentOwner == msg.sender, "P_W: Not Current Owner.");
        _;
    }

    // 仅注册的服务中心可调用
    modifier onlyServiceCenter() {
        require(isServiceCenter[msg.sender], "P_W: Not Service Center.");
        _;
    }

    // ================== 管理功能 (由制造商调用) ==================

    function addRetailer(address _retailer) external onlyManufacturer {
        isRetailer[_retailer] = true;
    }

    function addServiceCenter(address _serviceCenter) external onlyManufacturer {
        isServiceCenter[_serviceCenter] = true;
    }
    
    // ================== A. 产品生命周期追踪 ==================

    /**
     * @dev 制造商注册新产品，并初始化所有权和保修。
     * @param _id 产品的唯一标识符。
     * @param _model 产品型号详情。
     * @param _durationInMonths 保修时长（月）。
     * @param _maxClaims 允许的最大索赔次数。
     */
function registerProduct(
        bytes32 _id,
        string memory _model,
        uint256 _durationInMonths,
        uint8 _maxClaims
    ) external onlyManufacturer {
        // 检查：产品ID必须是全新的
        require(products[_id].manufacturer == address(0), "P_W: Product already registered.");
        
        uint256 _startTime = block.timestamp;
        // 简化时间计算：使用 30 days 作为平均月长
        uint256 _expirationTime = _startTime + _durationInMonths * 30 days; 

        WarrantyDetails memory initialWarranty = WarrantyDetails({
            startDate: _startTime,
            expirationDate: _expirationTime,
            maxClaims: _maxClaims,
            claimsUsed: 0,
            isActive: true
        });

        // 1. 创建 memory 实例 (其中 ownershipHistory 是空的 memory 数组)
        Product memory newProductMemory = Product({
            productID: _id,
            modelDetails: _model,
            manufacturer: msg.sender,
            currentOwner: msg.sender, // 初始所有者为制造商
            warranty: initialWarranty,
            ownershipHistory: new OwnershipRecord[](0), // 初始化为空数组
            manufactureTimestamp: _startTime
        });
        
        // 2. 将 memory 实例赋值给 storage 映射，从而将其写入区块链状态
        products[_id] = newProductMemory;
        
        // 3. 获取 storage 引用，以便对内部的动态数组进行修改
        Product storage productStorage = products[_id];

        // 4. 对 storage 引用中的动态数组调用 .push() (合法操作)
        productStorage.ownershipHistory.push(OwnershipRecord({
            from: address(0),
            to: msg.sender,
            timestamp: _startTime,
            transferType: TransferType.ManufactureToRetailer
        }));

        emit ProductRegistered(_id, msg.sender, _model);
    }

/**
     * @dev 制造商将所有权转移给零售商（首次分发）。
     * @param _id 产品ID。
     * @param _retailer 目标零售商的地址。
     */
    function transferToRetailer(bytes32 _id, address _retailer) external onlyManufacturer {
        Product storage product = products[_id];
        require(product.manufacturer != address(0), "P_W: Product not found.");
        // 确保制造商是当前所有者
        require(product.currentOwner == msg.sender, "P_W: Manufacturer is not current owner.");
        require(isRetailer[_retailer], "P_W: Address is not a registered Retailer.");
        require(_retailer != address(0), "P_W: Invalid new owner address.");

        // 记录转移历史
        product.ownershipHistory.push(OwnershipRecord({
            from: msg.sender,
            to: _retailer,
            timestamp: block.timestamp,
            transferType: TransferType.ManufactureToRetailer // 沿用枚举值
        }));
        
        product.currentOwner = _retailer;
        emit OwnershipTransferred(_id, msg.sender, _retailer, TransferType.ManufactureToRetailer);
    }

    /**
     * @dev 零售商将所有权转移给客户（零售）。
     * @param _id 产品ID。
     * @param _customer 新客户的地址。
     */
    function transferToCustomer(bytes32 _id, address _customer) external onlyRetailer {
        Product storage product = products[_id];
        require(product.manufacturer != address(0), "P_W: Product not found.");
        // 检查：零售商必须是当前所有者才能转移
        require(product.currentOwner == msg.sender, "P_W: Not current Retailer.");
        require(_customer != address(0), "P_W: Invalid new owner address.");

        // 记录转移历史
        product.ownershipHistory.push(OwnershipRecord({
            from: msg.sender,
            to: _customer,
            timestamp: block.timestamp,
            transferType: TransferType.RetailSale
        }));
        
        product.currentOwner = _customer;
        emit OwnershipTransferred(_id, msg.sender, _customer, TransferType.RetailSale);
    }
    
    /**
     * @dev 客户转售产品。
     * @param _id 产品ID。
     * @param _newOwner 新所有者（买家）的地址。
     */
    function resellProduct(bytes32 _id, address _newOwner) external onlyCurrentOwner(_id) {
        Product storage product = products[_id];
        require(_newOwner != address(0), "P_W: Invalid new owner address.");
        
        // 记录转移历史
        product.ownershipHistory.push(OwnershipRecord({
            from: msg.sender,
            to: _newOwner,
            timestamp: block.timestamp,
            transferType: TransferType.Resale
        }));

        product.currentOwner = _newOwner;
        emit OwnershipTransferred(_id, msg.sender, _newOwner, TransferType.Resale);
    }

    // ================== B. 保修管理 ==================

    /**
     * @dev 检查保修是否有效。
     * @param _id 产品ID。
     * @return bool 返回保修是否有效。
     */
    function isWarrantyValid(bytes32 _id) public view returns (bool) {
        Product storage product = products[_id];
        if (!product.warranty.isActive) return false;
        // 检查：是否超过到期时间
        if (block.timestamp > product.warranty.expirationDate) return false;
        // 检查：是否达到最大索赔次数
        if (product.warranty.claimsUsed >= product.warranty.maxClaims) return false;
        
        return true;
    }

    /**
     * @dev 客户请求保修服务（通知功能）。
     * @param _id 产品ID。
     */
    function requestWarrantyService(bytes32 _id) external onlyCurrentOwner(_id) {
        // 必须确保保修当前有效才能请求服务
        require(isWarrantyValid(_id), "P_W: Warranty is not currently valid or expired.");
        
        // 发出事件，通知服务中心前端有新的索赔请求
        emit WarrantyRequested(_id, msg.sender);
    }
    
    /**
     * @dev 服务中心记录服务操作，并更新索赔计数。
     * @param _id 产品ID。
     */
    function logServiceAction(bytes32 _id) external onlyServiceCenter {
        Product storage product = products[_id];
        require(product.manufacturer != address(0), "P_W: Product not found.");
        
        // 检查：索赔次数是否已满（双重检查）
        require(product.warranty.claimsUsed < product.warranty.maxClaims, "P_W: Max claims already reached.");

        // 增加索赔计数
        product.warranty.claimsUsed++;

        // 自动管理保修过期：检查是否达到次数限制
        if (product.warranty.claimsUsed >= product.warranty.maxClaims) {
            product.warranty.isActive = false;
        }

        // 自动管理保修过期：检查是否达到时间限制
        if (block.timestamp > product.warranty.expirationDate) {
             product.warranty.isActive = false;
        }

        // 记录服务日志
        emit ServiceActionLogged(_id, msg.sender, product.warranty.claimsUsed, product.warranty.isActive);
    }

    // ================== C. 所有权验证接口（读取） ==================

    /**
     * @dev 获取产品的完整详情，供消费者/各方验证。
     * @param _id 产品ID。
     * @return Product memory 返回产品结构体。
     */
    function getProductDetails(bytes32 _id) public view returns (Product memory) {
        require(products[_id].manufacturer != address(0), "P_W: Product not found.");
        return products[_id];
    }
}