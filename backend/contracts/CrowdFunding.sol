// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

contract CrowdFunding {

    struct Funder {
        address addr;
        uint amount;
        uint time;
    }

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

    uint public campaignid = 0;
    Campaign[] public campaigns;

    mapping(uint => uint) public campaignBalances;    // 项目资金映射，campaignID => 项目资金余额


    event CampaignCreated(uint indexed campaignID, address indexed host, string title, uint goal);
    event Funded(uint indexed campaignID, address indexed funder, uint amount);
    event Retrieved(uint indexed campaignID, address indexed receiver, uint amount);
    event Flushed();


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

    function getFundersName(uint campaignID) public view returns (address[] memory) {
        Campaign memory c = campaigns[campaignID];
        address[] memory fundersName = new address[](c.numFunders);
        if (c.numFunders > 0) {
            for (uint i = 0; i < c.numFunders; i++) {
                fundersName[i] = (c.funders[i].addr);
            }
        }
        return fundersName;
    }

    function getMilestones(uint campaignID) public view returns (uint[] memory) {
        return campaigns[campaignID].milestone;
    }

    function getRetrievePercents(uint campaignID) public view returns (uint[] memory) {
        return campaigns[campaignID].retrievePercent;
    }

    function getCampaignBalance(uint campaignID) internal view returns (uint) {
        return campaignBalances[campaignID];
    }

    function checkCompleted(uint campaignID) public returns (bool) {
        Campaign storage c = campaigns[campaignID];
        if (c.totalAmount >= c.goal) {
            c.isCompleted = true;
            return true;
        }
        return false;
    }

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

    function flush() public {
        for (uint campaignID = 0; campaignID < campaigns.length; campaignID++) {
            checkCompleted(campaignID);
            checkValid(campaignID);
        }
        emit Flushed();
    }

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
}