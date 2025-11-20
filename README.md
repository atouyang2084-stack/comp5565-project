一、
npm install
npx hardhat compile
npx hardhat node
npx hardhat run --network localhost scripts/deploy.js
npx hardhat test

二、
角色 (Role),核心职责 (Core Functionalities)

制造商 (Manufacturer)
  核心职责描述: 负责产品的源头信息。他们的主要职责是创建产品的链上数字身份，并设置初始的保修条款和所有权。
  对应智能合约功能: 注册新产品 (registerProduct) 。
  
零售商 (Retailer)
  核心职责描述: 扮演销售渠道的角色。当产品售出给终端消费者时，零售商负责执行所有权从自身到客户的转移记录。
  对应智能合约功能: 转移所有权 (transferToCustomer) 。

客户 (Customer)
  核心职责描述: 是产品的最终用户。他们需要验证产品的真实性和所有权，并在需要时，请求保修服务或通过转售转移所有权 。
  对应智能合约功能: 验证所有权 (getProductDetails), 请求保修 (requestWarrantyService), 转移所有权 (resellProduct) 。

服务中心 (Service Center)
  核心职责描述: 负责售后环节。他们根据智能合约的条款验证保修请求的有效性，并记录任何维修或服务行为。
  对应智能合约功能: 验证并记录服务 (logServiceAction)。


产品注册与初始分发：
  制造商 -> 零售商：制造商注册产品，并将产品所有权（或分发权）转移给零售商。
零售与所有权转移：
  零售商 -> 客户：零售商将产品出售，并将所有权转移给客户。此时，客户成为当前所有者，保修期正式开始。
售后服务：
  客户 -> 服务中心：客户通过前端接口请求保修服务。
  服务中心 -> 区块链：服务中心验证保修有效性（通过智能合约自动检查）后，记录服务操作，这会增加索赔计数，并可能导致保修自动过期 
转售：
  客户 -> 新客户：客户可以直接通过 dApp 将所有权（及剩余保修）转移给新买家。



三、
1. 架构与初始化 (Architecture & Setup)
核心功能: 定义所有数据结构 、角色权限 和事件日志 ，并设置初始制造商 。
对应接口/函数: constructor , onlyManufacturer , onlyRetailer, 等权限修饰符。
角色限制: 部署者。

2. 产品生命周期追踪 (Provenance Tracking)
核心功能: 记录产品的制造信息、所有权转移历史 和保修初始状态 。
对应接口/函数:
registerProduct 
transferToRetailer 
transferToCustomer 
resellProduct 
角色限制:
registerProduct: 制造商 
transferToRetailer: 制造商 
transferToCustomer: 零售商 
resellProduct: 客户 

3. 智能合约保修管理 (Warranty Logic)
核心功能: 实施保修规则 、处理索赔 和自动过期逻辑 。
对应接口/函数:
isWarrantyValid 
requestWarrantyService 
logServiceAction 
角色限制:
isWarrantyValid: 公开/查看
requestWarrantyService: 客户 
logServiceAction: 服务中心 、
4. 数据查询接口 (Public Interface)
核心功能: 允许任何第三方（消费者、服务中心等）查询产品的当前所有权和详细历史记录 。
对应接口/函数: getProductDetails 。
角色限制: 公开/查看。


四、
以太坊（EVM）环境中，执行外部合约调用会产生额外的 Gas 费用——在 Hardhat 或小型 dApp 项目中单一合约是很常见的做法————简化部署、减少gas费