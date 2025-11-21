const hre = require("hardhat");
const copyAbi = require('./copy-abi'); // 假设 copy-abi.js 位于同一目录下

async function main() {
  // 1. 获取 Hardhat 提供的测试账户
  // 这些账户将模拟不同的利益相关者角色
  const [deployer, manufacturer, retailer, customer1, serviceCenter] = await hre.ethers.getSigners();

  console.log("--- Deployment Information ---");
  console.log("Deployer Address (Used to pay for deployment):", deployer.address);
  console.log("Manufacturer Address:", manufacturer.address);
  console.log("Retailer Address:", retailer.address);
  console.log("Service Center Address:", serviceCenter.address);
  console.log("Customer Address (Customer1):", customer1.address);
  
  // 2. 部署 ProvenanceAndWarranty 合约
  // 构造函数需要制造商的初始地址
  const ContractFactory = await hre.ethers.getContractFactory("ProvenanceAndWarranty");
  
  // 部署时将制造商的地址传入构造函数
  const provenanceAndWarranty = await ContractFactory.deploy(manufacturer.address);

  // 等待部署完成
  await provenanceAndWarranty.waitForDeployment();
  const contractAddress = await provenanceAndWarranty.getAddress();

  console.log("\nContract Deployed to Address:", contractAddress);
  
  // 3. 初始化角色：将零售商和服务中心地址添加到合约中
  console.log("\n--- Initializing Roles on Contract ---");
  
  // 确保使用制造商的账户连接合约来发送角色设置交易
  const manufacturerContract = provenanceAndWarranty.connect(manufacturer);
  
  // 添加零售商
  let txRetailer = await manufacturerContract.addRetailer(retailer.address);
  await txRetailer.wait();
  console.log(`✅ Retailer ${retailer.address} added successfully.`);

  // 添加服务中心
  let txServiceCenter = await manufacturerContract.addServiceCenter(serviceCenter.address);
  await txServiceCenter.wait();
  console.log(`✅ Service Center ${serviceCenter.address} added successfully.`);
  
  console.log("--- Setup Complete ---");

  copyAbi();

  // 返回关键信息，方便在其他脚本中使用 (如自动化测试)
  return {
    contractAddress,
    manufacturerAddress: manufacturer.address,
    retailerAddress: retailer.address,
    serviceCenterAddress: serviceCenter.address,
    customerAddress: customer1.address
  };
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});