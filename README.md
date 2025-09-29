# 基于区块链的众筹系统 CrowdFunding

<center>
    <b>
        10215300402 朱维清
</center>

---

[TOC]

## 项目框架

+ **后端** `CrowdFunding/backend/`：

  采用 **Hardhat** 2.24.2 进行合约编译、区块链本地 8545 端口部署，**所有合约功能在上线前端之前已经在 Remix 验证过正确性**。

+ **前端** `CrowdFunding/frontend/`：

  采用 **Vue 3** 作为前端框架，**Vite** 作为服务器开发和构建工具，**ethers.js** 与区块链交互、与 Metamask 集成。合约 abi 文件与前端代码分别位于 `frontend/src/contracts/` 和 `frontend/src/App.vue` 。

## 前端运行 CrowdFunding DAPP

  1. 打开终端 1，进入 `CrowdFunding/backend/`，输入 `$ npx hardhat clean` + `$ npx hardhat compile` 进行编译；

  2. 在终端 1 继续输入 `$ npx hardhat node` 本地启动测试链，初始化账户和 CrowdFunding 合约；

     <img src="./image/部署1.png" alt="部署1" style="zoom:50%;" />

     <img src="./image/部署2.png" alt="部署2" style="zoom: 45%;" />

  3. 打开终端 2，进入 `CrowdFunding/backend/`，输入 `$ npx hardhat ignition deploy ./ignition/modules/CrowdFunding.js --network localhost`，自动化部署合约；

     ![部署3](./image/部署3.png)

  4. 打开终端 3，进入 `CrowdFunding/frontend/`，输入 `$ npm run dev` 将前端连接到 `localhost:5173`，浏览器打开即是前端交互界面。

     <img src="./image/部署4.png" alt="部署4" style="zoom:50%;" />

  5. 前端 MetaMask 可见，alice 账户为第一个账户，是合约部署账户，余额已经发生改变：

     ![前端1](./image/前端1.png)

  6. 点击 CreateCampaign 按钮，即可以当前账户作为 host 发起一个众筹项目：
     ![前端2](./image/前端2.png)

  7. 输入项目信息后，点击创建项目，前端 MetaMask 会发出一个交易请求**（最好打开 VPN 再连接前端，不然这里每次点击前端按钮后 MetaMask 发送交易请求可能都会有点延迟，时间在 0-30 秒左右）**，点击"同意"后，可在后端控制台看见合约的 createCampaign 函数被调用。

     <img src="./image/前端3.png" alt="前端3" style="zoom: 40%;" />

     ![后端发送交易](./image/后端发送交易.png)

     ![前端4](./image/前端4.png)

  8. 点击捐赠按钮会向该项目捐赠输入框中的 VETH，同样要同意 MetaMask 的交易请求，交易成功后，前端会自动刷新所有项目状态，可见这里捐赠 1 VETH 后，test111 项目的捐赠进展出现了改变。

  9. 到项目截止时间之后，手动点击页面右上角的 `Flush` 按钮刷新所有项目状态，同样要同意 MetaMask 的交易请求，交易成功后，可见 test111 项目变成“已结束”状态。

     ![前端5](./image/前端5.png)

  10. 点击提取按钮，由于项目未能筹满资金，进行退款，虽然是 alice 发起的众筹，但是 alice 也进行了捐赠，故 alice 可以提取自己作为捐款者所捐赠的款项。最后 alice 的账户余额只发生了微小的损失，这些是部署合约、调用合约函数的交易所产生的损耗。

 ![前端6](./image/前端6.png)

## 代码实现

### 已实现 且 符合逻辑 并 通过测试的功能

> 1. **每个项目独立资金池管理**；
> 2. 项目创建；
> 3. 资金捐赠；
> 4. 基于时间的筹款结束逻辑；
> 5. 基于是否筹满款项的退款和提取款项逻辑；
> 6. 刷新所有项目状态的 Flush 逻辑；
> 7. **基于筹款目标完成度的简化版里程碑**，在每个里程碑到达时，该项目的资金池**自动**向主办人转账目标筹款资金的 X 比例资金；
> 8. **基于时间的早期捐赠奖励机制**，**如果项目筹满款项（防止早期捐赠获取奖励，如果项目未筹满资金也能通过这种方式盈利）**，届时前 X 个捐款者可以**自动**获得**里程碑奖励自动转账后的剩余项目资金池的 X 比例资金**，所有捐款者在提取自己捐赠款项的时候会相应的按比例扣除这部分早期捐赠奖励机制已经发出奖励的资金；
> 9. 前端展示，**支持多账户切换**，多账户创建项目、捐赠、提取款项。

### 智能合约函数介绍

+ **`Funder` 结构体**，用来记录 Funder 的账户地址，捐赠款项和最近捐赠时间（这个最近捐赠时间 `time` 仅用作记录，由于 Funder 被保存在每个项目的 `funders` 数组里，数组的插入是按照最早捐赠时间顺序的，故基于时间的早期捐赠机制是基于 `funders` 数组的 Funder 排序顺序。）

```solidity
    struct Funder {
        address addr;
        uint amount;
        uint time;
    }
```

+ **`Campaign` 结构体**：

```solidity
    struct Campaign {
        address payable host;      // 发起人
        
        bool isValid;              // 是否到期
        bool isCompleted;          // 是否筹足款项

        uint campaignID;           // 项目唯一ID
        string title;              // 项目主题
        string description;        // 项目描述
        uint goal;                 // 目标款项
        uint deadline;             // 截止时间  

        uint totalAmount;            // 当前筹到款项

        uint numFunders;           // 捐赠人数量
        Funder[] funders;          // 捐赠人信息列表

        uint[] milestone;          // 里程碑列表
        uint[] retrievePercent;    // 里程碑对应提款比例
        uint retrieveStep;         // 下一个里程碑
        uint nowFundPercent;       // 当前筹款比例（可超过100）

        uint rewardX;              // X位最早捐赠的人
        uint rewardPercent;        // 在筹足款项的情况下，X位最早捐赠的人可以提出总捐赠款项的百分比
    }
```

+ **合约全局变量**，`campaignID` 记录当前创建的 campaign 个数，用来创建新 campaign，并通过 **`campaignBalances`** 建立项目资金映射，使各项目独立管理资金池：

```solidity
    uint public campaignid = 0;
    Campaign[] public campaigns;

    mapping(uint => uint) public campaignBalances;    // 项目资金映射，campaignID => 项目资金余额
```

+ **`createCampaign`** **创建项目**：

```solidity
    function createCampaign(
        string memory title,
        string memory description, 
        uint goal, 
        uint duration, 
        uint[] memory milestone, 
        uint[] memory retrievePercent,
        uint rewardX,
        uint rewardPercent
        ) public {
        require(duration > 0, "Duration must be greater than 0.");
        require(goal > 0, "Goal must be greater than 0.");
        require(milestone.length == retrievePercent.length, "Milestone must be matched with retrieve percent.");
        
        bool isMilestoneSetValid = true;

        if (milestone.length > 0) {
            for (uint i = 0; i < milestone.length; i++) {
                uint tmpsum = 0;
                for (uint j = 0; j <= i; j++) {
                    tmpsum += retrievePercent[j];
                }
                if (tmpsum > milestone[i]) {
                    isMilestoneSetValid = false;
                    break;
                }
            }
        }
        
        require(isMilestoneSetValid, "Each milestone must be greater than the sum of previous retrievePercents.");
        
        uint newCampaignID = campaignid++;
        campaignBalances[newCampaignID] = 0;

        campaigns.push(Campaign({
            host: payable(msg.sender),
            isValid: true,
            isCompleted: false,
            campaignID: newCampaignID,
            title: title,
            description: description,
            goal: goal * 1e18,
            deadline: block.timestamp + duration,
            totalAmount: 0,
            numFunders: 0,
            funders: new Funder[](0),
            milestone: milestone,
            retrievePercent: retrievePercent,
            retrieveStep: 0,
            nowFundPercent: 0,
            rewardX: rewardX,
            rewardPercent: rewardPercent
        }));
        emit CampaignCreated(newCampaignID, msg.sender, title, goal * 1e18);
    }
```

+ **`checkCompleted`** **检查项目是否筹满款项**，并检测到 `c.totalAmount >= c.goal` 时自动置 `c.isCompleted = true`，每次调用实时更新 `c.isCompleted`，确保正确性：

```
    function checkCompleted(uint campaignID) public returns (bool) {
        Campaign storage c = campaigns[campaignID];
        if (c.totalAmount >= c.goal) {
            c.isCompleted = true;
            return true;
        }
        return false;
    }
```

+ **`checkValid`** **检查项目是否到截止日期**，并检测到 `block.timestamp >= c.deadline` 时自动置 `c.isValid = false`，每次调用实时更新 `c.isValid`，确保正确性。
  **基于时间的早期捐赠奖励机制**也在这里实现，**如果项目筹满款项（防止早期捐赠获取奖励，如果项目未筹满资金也能通过这种方式盈利）**，届时前 X 个捐款者可以**自动**获得**里程碑奖励自动转账后的剩余项目资金池的 X 比例资金**，所有捐款者在提取自己捐赠款项的时候会相应的按比例扣除这部分早期捐赠奖励机制已经发出奖励的资金；

```solidity
    function checkValid(uint campaignID) public returns (bool) {
        Campaign storage c = campaigns[campaignID];
        if (block.timestamp >= c.deadline && c.isValid) {
            c.isValid = false;

            if (c.rewardX == 0 || !c.isCompleted) {
                return false;
            }

            uint tmpX = c.rewardX;
            if (tmpX > c.funders.length) {
                tmpX = c.funders.length;
            }

            uint totalReward = campaignBalances[campaignID] * c.rewardPercent * tmpX / 100;
            if (totalReward > campaignBalances[campaignID]) {
                totalReward = campaignBalances[campaignID];
            }
            
            uint perReward = totalReward / tmpX;

            for (uint i = 0; i < tmpX; i++) {
                campaignBalances[campaignID] -= perReward;
                payable(c.funders[i].addr).transfer(perReward);
            }

            return false;
        }
        else if (block.timestamp >= c.deadline) {
            return false;
        }
        else {
            return true;
        }
    }
```

+ **`flush`** **用来在前端页面刷新所有项目状态**，其实就是遍历所有项目，分别调用 `checkCompleted` 和 `checkValid` 函数来更新 `c.isCompleted` 和 `c.isValid`：

```solidity
    function flush() public {
        for (uint campaignID = 0; campaignID < campaigns.length; campaignID++) {
            checkCompleted(campaignID);
            checkValid(campaignID);
        }
        emit Flushed();
    }
```

+ **`fund`** **捐赠函数**，更新每个项目的捐赠者信息 `funders`。
  此外，通过更新每个项目的 `c.nowFundPercent` 来跟踪项目当前筹款进展，确定是否抵达 `milestone` 数组的某个里程碑，在每个里程碑到达时，该项目的资金池**自动**向主办人转账目标筹款资金的 X 比例资金，通过函数 `doRetrievePart` 来递归实现（为什么递归是因为一次捐赠可能推进项目捐赠进度触发多个里程碑）；

```solidity
    function doRetrievePart(uint campaignID) internal {
        Campaign storage c = campaigns[campaignID];
        if (c.retrieveStep >= c.milestone.length) {
            return;
        }
        if (c.milestone[c.retrieveStep] <= c.nowFundPercent) {
            uint tmpAmount = c.goal * c.retrievePercent[c.retrieveStep] / 100;
            if (tmpAmount > campaignBalances[campaignID]) {
                tmpAmount = campaignBalances[campaignID];
            }
            c.retrieveStep++;
            campaignBalances[campaignID] -= tmpAmount;         
            c.host.transfer(tmpAmount);
            doRetrievePart(campaignID);
        }
    }
```

```solidity
    function fund(uint campaignID) public payable {
        bool isValid = checkValid(campaignID);
        require(isValid, "Campaign isn't valid.");

        Campaign storage c = campaigns[campaignID];
        c.totalAmount += msg.value;
        campaignBalances[campaignID] += msg.value;
        
        c.nowFundPercent = (c.totalAmount * 100) / c.goal;
        if (c.milestone.length > 0 && c.retrieveStep < c.milestone.length) {
            doRetrievePart(campaignID);
        }

        if (c.numFunders == 0) {
            c.numFunders++;
            c.funders.push(Funder(msg.sender, msg.value, block.timestamp));
            checkCompleted(campaignID);
            emit Funded(campaignID, msg.sender, msg.value);
            return;
        }

        for (uint i = 0; i < c.numFunders; i++) {
            if (c.funders[i].addr == msg.sender) {
                c.funders[i].amount += msg.value;
                c.funders[i].time = block.timestamp;
                checkCompleted(campaignID);
                emit Funded(campaignID, msg.sender, msg.value);
                return;
            }
        }
        c.numFunders++;
        c.funders.push(Funder(msg.sender, msg.value, block.timestamp));
        checkCompleted(campaignID);
        emit Funded(campaignID, msg.sender, msg.value);
    }
```

+ **`retrieve` 函数，捐款者在项目到期且未筹满资金时 refund，或是主办方在项目到期且筹满资金时提取所有款项**。有多种不同情况：
  1. 提款者是项目发起人，只有在项目筹满资金时项目发起人才能提取资金池剩余款项；
  2. 提款者不是项目发起人，需要提取自己的捐赠款项，这里需要分类讨论，是否在项目筹款时达到了某几个里程碑，若达到，那么在触发对应里程碑时，已经在 `fund` 函数中提前释放了部分资金给项目发起人，这里需要减去里程碑对应比例 `alreadyRetrievedPercent`；
  3. 还要再减去 `c.isValid` 刚刚转为 `false` 时，可能触发的基于时间的早期捐赠机制对前 X 个捐赠者的资金返还奖励；
  4. 最后才是遍历 `funders` 数组，提取对应减去了上述比例的对应捐赠款项。

```solidity
    function retrieve(uint campaignID) public {
        bool isValid = checkValid(campaignID);
        require(!isValid, "Campaign is still valid.");
        bool isCompleted = checkCompleted(campaignID);

        Campaign storage c = campaigns[campaignID];
        
        if (msg.sender == c.host && isCompleted && campaignBalances[campaignID] > 0) {
            uint amountToSend = campaignBalances[campaignID];
            campaignBalances[campaignID] = 0;
            c.host.transfer(amountToSend);
            emit Retrieved(campaignID, msg.sender, amountToSend);
            return;
        }

        require(!isCompleted, "Campaign is complete, funder can't refund.");

        if (c.retrieveStep == 0) {
            for (uint i = 0; i < c.numFunders; i++) {
                if (msg.sender == c.funders[i].addr) {
                    uint amountToSend = c.funders[i].amount;
                    if (amountToSend > campaignBalances[campaignID]) {
                        amountToSend = campaignBalances[campaignID];
                    }
                    campaignBalances[campaignID] -= amountToSend;
                    c.funders[i].amount = 0;
                    payable(msg.sender).transfer(amountToSend);
                    emit Retrieved(campaignID, msg.sender, amountToSend);
                    return;
                }
            }
        }

        uint alreadyRetrievedPercent = 0;
        uint notRetrievedPercent = 0;
        for (uint j = 0; j < c.retrieveStep; j++) {
            alreadyRetrievedPercent += c.retrievePercent[j];
        }
        uint tmpX = c.rewardX;
        if (tmpX > c.funders.length) {
            tmpX = c.funders.length;
        }
        notRetrievedPercent = c.nowFundPercent - alreadyRetrievedPercent;
        for (uint k = 0; k < c.numFunders; k++) {
            if (msg.sender == c.funders[k].addr) {
                uint amountToSend = c.funders[k].amount * notRetrievedPercent / c.nowFundPercent;
                if (amountToSend > campaignBalances[campaignID]) {
                    amountToSend = campaignBalances[campaignID];
                }
                campaignBalances[campaignID] -= amountToSend;
                c.funders[k].amount = 0;
                payable(msg.sender).transfer(amountToSend);
                emit Retrieved(campaignID, msg.sender, amountToSend);
                return;
            }
        }

        bool notFunder = false;
        require(notFunder, "Not funder, can't refund.");
    }
```

> **所有交易金额在 `transfer` 前都经过了 `amountToSend > campaignBalances[campaignID]` 的判断，由于项目独立资金池的存在，各个项目的资金不互通，不会超额调用合约的资金，确保安全性。**
