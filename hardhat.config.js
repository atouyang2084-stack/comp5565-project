require("@nomicfoundation/hardhat-toolbox");
require("dotenv").config(); // 引入 dotenv

// 从 .env 文件中读取配置
const SEPOLIA_PRIVATE_KEY = process.env.SEPOLIA_PRIVATE_KEY;
const SEPOLIA_RPC_URL = process.env.SEPOLIA_RPC_URL;

/** @type import('hardhat/config').HardhatUserConfig */
module.exports = {
  solidity: {
    // 确保版本号与您本地安装的版本一致
    version: "0.8.28", 
    settings: {
      optimizer: {
        enabled: true,
        runs: 200, // 优化智能合约以减少部署和交易成本
      },
      // === 核心修改点：启用 IR 管道解决复制错误 ===
      viaIR: true, 
    },
  },
  networks: {
    localhost: {
      url: "http://127.0.0.1:8545",
    },
    sepolia: {
      url: SEPOLIA_RPC_URL || "",
      // 部署账户：使用您的私钥，Hardhat 会从中提取地址并签名交易
      accounts: SEPOLIA_PRIVATE_KEY ? [SEPOLIA_PRIVATE_KEY] : [],
      chainId: 11155111, // Sepolia 的 Chain ID
    }
  }
};
