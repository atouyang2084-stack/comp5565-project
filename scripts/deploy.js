const hre = require("hardhat");
const copyAbi = require('./copy-abi');
require("dotenv").config(); 

async function main() {
    const networkName = hre.network.name;
    const signers = await hre.ethers.getSigners();
    
    let adminAddress; // 部署者地址
    let adminSigner; // 部署者/Admin 的 Signer 对象

    if (networkName === "localhost" || networkName === "hardhat") {
        adminSigner = signers[0];
        adminAddress = adminSigner.address;

    } else if (networkName === "sepolia" || networkName === "mainnet") {
        adminSigner = signers[0];
        adminAddress = adminSigner.address;
        
        // 从 .env 读取 Sepolia/主网的真实地址
        if (!process.env.SEPOLIA_RETAILER_ADDR || !process.env.SEPOLIA_SERVICE_CENTER_ADDR) {
            throw new Error("❌ 公共网络部署失败：请在 .env 文件中配置零售商和服务中心的地址！");
        }
    } else {
        throw new Error(`❌ 未知的网络: ${networkName}`);
    }

    console.log(`\n--- 部署到网络: ${networkName} ---`);
    console.log("Admin/Deployer Address:", adminAddress);

    // -----------------------------------------------------
    // 1. 部署 ProvenanceAndWarranty 合约，传入 Admin 地址
    // -----------------------------------------------------
    const ContractFactory = await hre.ethers.getContractFactory("ProvenanceAndWarranty");
    
    // 构造函数传入 Admin 地址
    const provenanceAndWarranty = await ContractFactory.deploy(adminAddress); 

    await provenanceAndWarranty.waitForDeployment();
    const contractAddress = await provenanceAndWarranty.getAddress();

    console.log("\nContract Deployed to Address:", contractAddress);
    
    // -----------------------------------------------------
    // 2. 初始化角色 (Admin 使用 authorize 函数进行授权)
    // -----------------------------------------------------
    console.log("\n--- 初始化 Admin 权限 ---");
    
    // Admin 连接合约
    const adminContract = provenanceAndWarranty.connect(adminSigner);

    // 【注意：制造商自动被构造函数授权，无需再授权一次】
    console.log(`✅ Admin ${adminAddress} 已被自动授权为制造商。`);

    if (networkName === "localhost" || networkName === "hardhat") {
        // 仅在本地测试时，自动授权零售商和服务中心
        const retailerAddress = signers[2].address; 
        const serviceCenterAddress = signers[3].address;

        await adminContract.authorizeRetailer(retailerAddress);
        await adminContract.authorizeServiceCenter(serviceCenterAddress);
        console.log(`✅ 本地测试: 授权零售商: ${retailerAddress}`);
        console.log(`✅ 本地测试: 授权服务中心: ${serviceCenterAddress}`);
        
        copyAbi(); // 复制 ABI
        
    } else if (networkName === "sepolia" || networkName === "mainnet") {
        // 在公共网络中，使用 .env 中配置的真实地址进行授权
        const retailerAddress = process.env.SEPOLIA_RETAILER_ADDR; 
        const serviceCenterAddress = process.env.SEPOLIA_SERVICE_CENTER_ADDR;

        await adminContract.authorizeRetailer(retailerAddress);
        await adminContract.authorizeServiceCenter(serviceCenterAddress);
        console.log(`✅ Sepolia: 授权零售商: ${retailerAddress}`);
        console.log(`✅ Sepolia: 授权服务中心: ${serviceCenterAddress}`);
    }

    console.log("--- Setup Complete ---");

    return { contractAddress, adminAddress };
}

main().catch((error) => {
    console.error(error);
    process.exitCode = 1;
});