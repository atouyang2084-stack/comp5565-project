require("@nomicfoundation/hardhat-toolbox");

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
};
