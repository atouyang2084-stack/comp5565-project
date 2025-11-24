// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

/**
 * @title ProvenanceAndWarranty
 * @dev 分散式产品溯源与保修管理合约。
 * 实现产品生命周期追踪、所有权转移和基于智能合约的保修管理。
 */
contract ProvenanceAndWarranty {

    // ================== 数据结构和枚举定义 ==================

    enum TransferType { 
        ManufactureToRetailer, 
        RetailSale,            
        Resale                 
    }

    struct OwnershipRecord {
        address from;
        address to;
        uint256 timestamp;
        TransferType transferType;
    }

    struct WarrantyDetails {
        uint256 startDate;
        uint256 expirationDate;
        uint8 maxClaims;
        uint8 claimsUsed;
        bool isActive;
    }

    struct Product {
        bytes32 productID;
        string modelDetails;
        address manufacturer;
        address currentOwner;
        WarrantyDetails warranty;
        OwnershipRecord[] ownershipHistory;
        uint256 manufactureTimestamp;
    }

    // ================== 状态变量和权限管理 ==================

    mapping(bytes32 => Product) private products;
    
    uint256 public productsCount; 
    mapping(address => bytes32[]) public manufacturerProducts; 
    mapping(address => bytes32[]) public retailerInventory; 

    // Admin 和角色映射
    address public immutable adminAddress; // 唯一的管理员 (部署者)
    mapping(address => bool) public isManufacturer; 
    mapping(address => bool) public isRetailer;
    mapping(address => bool) public isServiceCenter;

    // ================== 事件 (Events) ==================
    event ProductRegistered(bytes32 indexed productID, address indexed manufacturer, string model);
    event OwnershipTransferred(bytes32 indexed productID, address indexed from, address indexed to, TransferType transferType);
    event RoleAuthorized(address indexed account, string role);
    event WarrantyRequested(bytes32 indexed productID, address indexed customer);
    event ServiceActionLogged(bytes32 indexed productID, address indexed serviceCenter, uint8 newClaimsCount, bool isActive);


    // ================== 构造函数和权限修饰符 ==================

    /**
     * @dev 构造函数：初始化唯一的管理员地址。
     * @param _initialAdmin 部署合约时指定的管理员地址。
     */
    constructor(address _initialAdmin) {
        adminAddress = _initialAdmin;
        // 自动将 Admin 授权为第一个制造商 (方便测试和启动)
        isManufacturer[_initialAdmin] = true;
    }

    modifier onlyAdmin() {
        require(msg.sender == adminAddress, "P_W: Not Admin.");
        _;
    }

    modifier onlyManufacturer() {
        require(isManufacturer[msg.sender], "P_W: Not Manufacturer.");
        _;
    }

    modifier onlyRetailer() {
        require(isRetailer[msg.sender], "P_W: Not Retailer.");
        _;
    }
    
    modifier onlyCurrentOwner(bytes32 _productID) {
        require(products[_productID].currentOwner == msg.sender, "P_W: Not Current Owner.");
        _;
    }

    modifier onlyServiceCenter() {
        require(isServiceCenter[msg.sender], "P_W: Not Service Center.");
        _;
    }

    // ================== 辅助函数：数组移除元素 ==================

    /**
     * @dev 内部函数：从数组中删除指定的 productID (通过将最后一个元素移到目标位置实现 Gas 优化)。
     */
    function _removeProductFromList(address _owner, bytes32 _id) private {
        bytes32[] storage list = retailerInventory[_owner];
        
        // 查找 ID 的位置 (索引)
        uint256 index = list.length;
        for (uint256 i = 0; i < list.length; i++) {
            if (list[i] == _id) {
                index = i;
                break;
            }
        }
        
        // 如果找到索引
        if (index < list.length) {
            // 将数组最后一个元素移动到当前位置 (Gas 优化技巧)
            list[index] = list[list.length - 1];
            // 弹出最后一个元素 (缩减数组长度)
            list.pop();
        }
    }


    // ================== 管理/授权功能 (由 Admin 调用) ==================

    /**
     * @dev Admin 调用，授权新注册的地址为制造商。
     */
    function authorizeManufacturer(address _newManufacturer) external onlyAdmin {
        require(!isManufacturer[_newManufacturer], "P_W: Already Manufacturer.");
        isManufacturer[_newManufacturer] = true;
        emit RoleAuthorized(_newManufacturer, "Manufacturer");
    }

    /**
     * @dev Admin 调用，授权新注册的地址为零售商。
     */
    function authorizeRetailer(address _newRetailer) external onlyAdmin {
        require(!isRetailer[_newRetailer], "P_W: Already Retailer.");
        isRetailer[_newRetailer] = true;
        emit RoleAuthorized(_newRetailer, "Retailer");
    }

    /**
     * @dev Admin 调用，授权新注册的地址为服务中心。
     */
    function authorizeServiceCenter(address _newServiceCenter) external onlyAdmin {
        require(!isServiceCenter[_newServiceCenter], "P_W: Already ServiceCenter.");
        isServiceCenter[_newServiceCenter] = true;
        emit RoleAuthorized(_newServiceCenter, "ServiceCenter");
    }
    
    // ================== A. 产品生命周期追踪 ==================

    function registerProduct(
        bytes32 _id,
        string memory _model,
        uint256 _durationInMonths,
        uint8 _maxClaims
    ) external onlyManufacturer {
        require(products[_id].manufacturer == address(0), "P_W: Product already registered.");
        
        uint256 _startTime = block.timestamp;
        uint256 _expirationTime = _startTime + _durationInMonths * 30 days;

        WarrantyDetails memory initialWarranty = WarrantyDetails({
            startDate: _startTime, expirationDate: _expirationTime, maxClaims: _maxClaims,
            claimsUsed: 0, isActive: true
        });

        Product memory newProductMemory = Product({
            productID: _id, modelDetails: _model, manufacturer: msg.sender,
            currentOwner: msg.sender, warranty: initialWarranty,
            ownershipHistory: new OwnershipRecord[](0), manufactureTimestamp: _startTime
        });

        products[_id] = newProductMemory;
        
        Product storage productStorage = products[_id];
        productStorage.ownershipHistory.push(OwnershipRecord({
            from: address(0), to: msg.sender, timestamp: _startTime,
            transferType: TransferType.ManufactureToRetailer
        }));

        productsCount++; 
        manufacturerProducts[msg.sender].push(_id);

        emit ProductRegistered(_id, msg.sender, _model);
    }

    function transferToRetailer(bytes32 _id, address _retailer) external onlyManufacturer {
        Product storage product = products[_id];
        require(product.manufacturer != address(0), "P_W: Product not found.");
        require(product.currentOwner == msg.sender, "P_W: Manufacturer is not current owner.");
        require(isRetailer[_retailer], "P_W: Address is not a registered Retailer.");
        require(_retailer != address(0), "P_W: Invalid new owner address.");
        
        retailerInventory[_retailer].push(_id); 

        product.ownershipHistory.push(OwnershipRecord({
            from: msg.sender, to: _retailer, timestamp: block.timestamp,
            transferType: TransferType.ManufactureToRetailer
        }));
        
        product.currentOwner = _retailer;
        emit OwnershipTransferred(_id, msg.sender, _retailer, TransferType.ManufactureToRetailer);
    }

    function transferToCustomer(bytes32 _id, address _customer) external onlyRetailer {
        Product storage product = products[_id];
        require(product.manufacturer != address(0), "P_W: Product not found.");
        require(product.currentOwner == msg.sender, "P_W: Not current Retailer.");
        require(_customer != address(0), "P_W: Invalid new owner address.");

        _removeProductFromList(msg.sender, _id); // 移除库存

        product.ownershipHistory.push(OwnershipRecord({
            from: msg.sender, to: _customer, timestamp: block.timestamp,
            transferType: TransferType.RetailSale
        }));
        
        product.currentOwner = _customer;
        emit OwnershipTransferred(_id, msg.sender, _customer, TransferType.RetailSale);
    }
    
    function resellProduct(bytes32 _id, address _newOwner) external onlyCurrentOwner(_id) {
        Product storage product = products[_id];
        require(_newOwner != address(0), "P_W: Invalid new owner address.");
        
        product.ownershipHistory.push(OwnershipRecord({
            from: msg.sender, to: _newOwner, timestamp: block.timestamp,
            transferType: TransferType.Resale
        }));
        
        product.currentOwner = _newOwner;
        emit OwnershipTransferred(_id, msg.sender, _newOwner, TransferType.Resale);
    }

    // ================== B. 保修管理 ==================

    function isWarrantyValid(bytes32 _id) public view returns (bool) {
        Product storage product = products[_id];
        if (!product.warranty.isActive) return false;
        if (block.timestamp > product.warranty.expirationDate) return false;
        if (product.warranty.claimsUsed >= product.warranty.maxClaims) return false;
        
        return true;
    }

    function requestWarrantyService(bytes32 _id) external onlyCurrentOwner(_id) {
        require(isWarrantyValid(_id), "P_W: Warranty is not currently valid or expired.");
        emit WarrantyRequested(_id, msg.sender);
    }
    
    function logServiceAction(bytes32 _id) external onlyServiceCenter {
        Product storage product = products[_id];
        require(product.manufacturer != address(0), "P_W: Product not found.");
        
        require(product.warranty.claimsUsed < product.warranty.maxClaims, "P_W: Max claims already reached.");
        
        product.warranty.claimsUsed++;
        
        if (product.warranty.claimsUsed >= product.warranty.maxClaims) {
            product.warranty.isActive = false;
        }

        if (block.timestamp > product.warranty.expirationDate) {
             product.warranty.isActive = false;
        }

        emit ServiceActionLogged(_id, msg.sender, product.warranty.claimsUsed, product.warranty.isActive);
    }

    // ================== C. 所有权验证接口（读取） ==================

    function getProductDetails(bytes32 _id) public view returns (Product memory) {
        require(products[_id].manufacturer != address(0), "P_W: Product not found.");
        return products[_id];
    }
    
    function getManufacturerProductIds(address _manufacturerAddress) 
        public view returns (bytes32[] memory) 
    {
        return manufacturerProducts[_manufacturerAddress];
    }

    function getRetailerInventory(address _retailerAddress) 
        public view returns (bytes32[] memory) 
    {
        return retailerInventory[_retailerAddress];
    }
}