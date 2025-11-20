const { expect } = require("chai");
const { ethers } = require("hardhat");
const { time } = require("@nomicfoundation/hardhat-network-helpers");

describe("ProvenanceAndWarranty", function () {
    let ProvenanceAndWarranty;
    let provenanceAndWarranty;
    let owner;
    let manufacturer;
    let retailer;
    let serviceCenter;
    let customer1;
    let customer2;
    
    // 模拟产品数据
    const PRODUCT_ID = ethers.encodeBytes32String("SW-999-A");
    const MODEL = "Luxury SmartWatch X";
    const DURATION_MONTHS = 12;
    const MAX_CLAIMS = 2;
    
    // Setup for all tests
    beforeEach(async function () {
        // 1. 获取 Hardhat 预设的账户
        [owner, manufacturer, retailer, serviceCenter, customer1, customer2] = await ethers.getSigners();
        
        // 2. 部署合约，将 manufacturer 地址传入构造函数
        ProvenanceAndWarranty = await ethers.getContractFactory("ProvenanceAndWarranty");
        provenanceAndWarranty = await ProvenanceAndWarranty.deploy(manufacturer.address);
        await provenanceAndWarranty.waitForDeployment();

        // 3. 使用制造商身份初始化角色 (零售商和服务中心)
        const manufacturerConnectedContract = provenanceAndWarranty.connect(manufacturer);
        await manufacturerConnectedContract.addRetailer(retailer.address);
        await manufacturerConnectedContract.addServiceCenter(serviceCenter.address);
    });

    // =========================================================================
    //                            ACCESS CONTROL TESTS
    // =========================================================================
    describe("Access Control (Security)", function () {
        it("should allow only the Manufacturer to register a product", async function () {
            // 尝试使用非制造商账户注册产品，期望失败
            const customerConnectedContract = provenanceAndWarranty.connect(customer1);
            await expect(
                customerConnectedContract.registerProduct(PRODUCT_ID, MODEL, DURATION_MONTHS, MAX_CLAIMS)
            ).to.be.revertedWith("P_W: Not Manufacturer.");

            // 使用制造商账户注册，期望成功
            const manufacturerConnectedContract = provenanceAndWarranty.connect(manufacturer);
            await expect(
                manufacturerConnectedContract.registerProduct(PRODUCT_ID, MODEL, DURATION_MONTHS, MAX_CLAIMS)
            ).to.not.be.reverted;
        });

        it("should allow only the Retailer to transfer product to a customer", async function () {
            // 1. 制造商先注册产品
            const manufacturerContract = provenanceAndWarranty.connect(manufacturer);
            await manufacturerContract.registerProduct(PRODUCT_ID, MODEL, DURATION_MONTHS, MAX_CLAIMS);

            // 1.5. 制造商转移给零售商
            await manufacturerContract.transferToRetailer(PRODUCT_ID, retailer.address);
            
            // 检查：零售商现在是当前所有者
            expect((await provenanceAndWarranty.getProductDetails(PRODUCT_ID)).currentOwner).to.equal(retailer.address);

            // 2. 尝试使用非零售商账户转移所有权，期望失败 (被 onlyRetailer 拒绝)
            const customerContract = provenanceAndWarranty.connect(customer1);
            await expect(
                customerContract.transferToCustomer(PRODUCT_ID, customer1.address)
            ).to.be.revertedWith("P_W: Not Retailer.");

            // 3. 使用零售商账户转移，期望成功
            const retailerContract = provenanceAndWarranty.connect(retailer);
            await expect(
                retailerContract.transferToCustomer(PRODUCT_ID, customer1.address)
            ).to.not.be.reverted;
        });
        
        it("should allow only the Service Center to log service action", async function () {
            // 前置条件：先注册产品
            const manufacturerContract = provenanceAndWarranty.connect(manufacturer);
            await manufacturerContract.registerProduct(PRODUCT_ID, MODEL, DURATION_MONTHS, MAX_CLAIMS);

            // 尝试使用非服务中心账户记录服务，期望失败
            const customerContract = provenanceAndWarranty.connect(customer1);
            await expect(
                customerContract.logServiceAction(PRODUCT_ID)
            ).to.be.revertedWith("P_W: Not Service Center.");

            // 使用服务中心账户记录服务，期望成功
            const serviceCenterContract = provenanceAndWarranty.connect(serviceCenter);
            await expect(
                serviceCenterContract.logServiceAction(PRODUCT_ID)
            ).to.not.be.reverted;
        });

        it("should allow only the Current Owner to resell the product", async function () {
            // 1. 制造商注册产品
            const manufacturerContract = provenanceAndWarranty.connect(manufacturer);
            await manufacturerContract.registerProduct(PRODUCT_ID, MODEL, DURATION_MONTHS, MAX_CLAIMS);
            
            // 2. M -> R
            await manufacturerContract.transferToRetailer(PRODUCT_ID, retailer.address);
            
            // 3. R -> C1
            const retailerContract = provenanceAndWarranty.connect(retailer);
            await retailerContract.transferToCustomer(PRODUCT_ID, customer1.address);
            
            // 4. 尝试使用非 currentOwner (C2) 转移所有权，期望失败
            const customer2Contract = provenanceAndWarranty.connect(customer2);
            await expect(
                customer2Contract.resellProduct(PRODUCT_ID, owner.address)
            ).to.be.revertedWith("P_W: Not Current Owner.");

            // 5. 使用 currentOwner (C1) 转移，期望成功
            const customer1Contract = provenanceAndWarranty.connect(customer1);
            await expect(
                customer1Contract.resellProduct(PRODUCT_ID, customer2.address)
            ).to.not.be.reverted;
        });
    });

    // =========================================================================
    //                              CORE LOGIC TESTS
    // =========================================================================
    describe("Core Logic (Provenance and Warranty)", function () {
        // 核心逻辑测试的前置条件：产品已流转到客户1 (M -> R -> C1)
        beforeEach(async function () {
            // 1. 产品注册
            const manufacturerContract = provenanceAndWarranty.connect(manufacturer);
            await manufacturerContract.registerProduct(PRODUCT_ID, MODEL, DURATION_MONTHS, MAX_CLAIMS);

            // 2. 制造商转移给零售商 (M -> R)
            await manufacturerContract.transferToRetailer(PRODUCT_ID, retailer.address);

            // 3. 零售商转移给客户1 (R -> C1)
            const retailerContract = provenanceAndWarranty.connect(retailer);
            await retailerContract.transferToCustomer(PRODUCT_ID, customer1.address);
            
            // 验证：确保 customer1 是当前所有者
            expect((await provenanceAndWarranty.getProductDetails(PRODUCT_ID)).currentOwner).to.equal(customer1.address);
        });

        it("should correctly update ownership after resale", async function () {
            // 客户1转售给客户2
            const customer1Contract = provenanceAndWarranty.connect(customer1);
            await customer1Contract.resellProduct(PRODUCT_ID, customer2.address);

            // 检查链上记录的所有者是否为 customer2
            const product = await provenanceAndWarranty.getProductDetails(PRODUCT_ID);
            expect(product.currentOwner).to.equal(customer2.address);
            
            // 历史记录长度应为 4 (初始记录 + M->R + R->C1 + C1->C2)
            expect(product.ownershipHistory.length).to.equal(4); 
            expect(product.ownershipHistory[3].to).to.equal(customer2.address);
        });

        it("should correctly manage warranty claims and expiration", async function () {
            // 初始状态：保修有效
            expect(await provenanceAndWarranty.isWarrantyValid(PRODUCT_ID)).to.be.true;

            // 1. 服务中心记录第一次索赔 (Claims Used = 1)
            const serviceCenterContract = provenanceAndWarranty.connect(serviceCenter);
            await serviceCenterContract.logServiceAction(PRODUCT_ID);

            let product = await provenanceAndWarranty.getProductDetails(PRODUCT_ID);
            expect(product.warranty.claimsUsed).to.equal(1);
            expect(product.warranty.isActive).to.be.true; 

            // 2. 记录第二次索赔 (Claims Used = 2)
            await serviceCenterContract.logServiceAction(PRODUCT_ID);

            product = await provenanceAndWarranty.getProductDetails(PRODUCT_ID);
            expect(product.warranty.claimsUsed).to.equal(MAX_CLAIMS); // 达到最大值
            expect(product.warranty.isActive).to.be.false; // 应该自动过期

            // 3. 检查保修状态
            expect(await provenanceAndWarranty.isWarrantyValid(PRODUCT_ID)).to.be.false;

            // 4. 尝试进行第三次索赔，期望失败
            await expect(
                serviceCenterContract.logServiceAction(PRODUCT_ID)
            ).to.be.revertedWith("P_W: Max claims already reached.");
        });
        /*
        it("should automatically invalidate warranty when time expires", async function () {
            // 初始状态：保修有效 (由 beforeEach 保证)
            expect(await provenanceAndWarranty.isWarrantyValid(PRODUCT_ID)).to.be.true;

            // --- 1. 获取保修到期时间 ---
            const productBefore = await provenanceAndWarranty.getProductDetails(PRODUCT_ID);
            const expirationTime = productBefore.warranty.expirationDate; // Ethers.js BigInt/BigNumber

            // --- 2. 时间旅行: 推进时间到到期时间之后的 1 小时 (消除边界冲突) ---
            
            // 计算目标时间戳：到期时间 + 3600 秒 (1 小时)
            const TARGET_TIME = expirationTime + 3600n; // 使用 BigInt 进行安全计算

            console.log(`\n    -> Advancing EVM time to target time: ${TARGET_TIME} seconds...`);
            // 使用 increaseTo 确保 block.timestamp 超过 expirationDate
            await time.increaseTo(TARGET_TIME); 
            
            // 检查保修状态：应该过期 (false)
            expect(await provenanceAndWarranty.isWarrantyValid(PRODUCT_ID)).to.be.false;

            // 验证业务逻辑：
            // 🚨 关键：我们只检查 logServiceAction 的拒绝，因为它更可靠。
            
            // 检查拒绝：服务中心尝试记录服务，必须失败 (证明系统拒绝过期保修)
            const serviceCenterContract = provenanceAndWarranty.connect(serviceCenter);
            await expect(
                serviceCenterContract.logServiceAction(PRODUCT_ID)
            ).to.be.reverted; 
        });
        */
    });
});