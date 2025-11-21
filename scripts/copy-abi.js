// scripts/copy-abi.js
const fs = require('fs');
const path = require('path');

// 1. 定义源文件和目标文件路径
const contractName = 'ProvenanceAndWarranty';
const contractArtifactPath = path.join(__dirname, '..', 'artifacts', 'contracts', `${contractName}.sol`, `${contractName}.json`);

// 且 ABI 应该放在 "frontend/src/abi" 文件夹下。
const frontendAbiDir = path.join(__dirname, '..', 'frontend', 'src', 'abi');
const frontendAbiPath = path.join(frontendAbiDir, `${contractName}.json`);

function copyAbi() {
    try {
        // 检查源文件是否存在
        if (!fs.existsSync(contractArtifactPath)) {
            console.error(`🚨 错误: 合约 Artifact 文件未找到: ${contractArtifactPath}`);
            console.error('请先运行 npx hardhat compile.');
            return;
        }

        // 确保目标目录存在
        if (!fs.existsSync(frontendAbiDir)) {
            fs.mkdirSync(frontendAbiDir, { recursive: true });
        }

        // 复制文件
        fs.copyFileSync(contractArtifactPath, frontendAbiPath);
        
        console.log(`✅ ABI 文件已成功复制到前端: ${frontendAbiPath}`);

    } catch (err) {
        console.error('❌ 复制 ABI 文件时发生错误:', err);
    }
}

// 如果作为主脚本运行，则直接调用
if (require.main === module) {
    copyAbi();
} else {
    // 否则，导出函数供其他脚本调用
    module.exports = copyAbi;
}