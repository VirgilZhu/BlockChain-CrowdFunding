<template>
  <div class="container">
    <!-- 顶部操作栏 -->
    <div class="header">
      <div class="create-section">
        <button @click="showCreateForm = !showCreateForm" class="create-btn">
          {{ showCreateForm ? '取消创建' : 'CreateCampaign' }}
        </button>
        
        <div v-if="showCreateForm" class="create-form">
          <div v-for="field in createFields" :key="field.key" class="form-field">
            <label>{{ field.label }}:</label>
            <input 
              v-model="newCampaign[field.key]" 
              :type="field.type"
              :placeholder="field.placeholder"
            >
          </div>
          
          <button @click="createCampaign" class="submit-btn">创建项目</button>
        </div>
      </div>
      
      <div class="wallet-section">
        <button @click="flush" class="flush-btn">Flush</button>
      </div>
    </div>
    
    <!-- 项目列表 -->
    <h1>区块链众筹平台</h1>
    
    <div class="campaigns-container">
      <div v-for="campaign in campaigns" :key="campaign.campaignID" class="campaign-card">
        <div class="campaign-header">
          <h2>{{ campaign.title }}</h2>
          <div :class="['status', statusClass(campaign)]">
            {{ campaignStatus(campaign) }}
          </div>
        </div>
        
        <div class="campaign-details">
          <p><strong>项目ID:</strong> {{ campaign.campaignID }}</p>
          <p><strong>发起人:</strong> {{ shortenAddress(campaign.host) }}</p>
          <p><strong>项目描述:</strong> {{ campaign.description }}</p>
          <p><strong>目标金额:</strong> {{ formatEther(campaign.goal) }} ETH</p>
          <p><strong>已筹集:</strong> {{ formatEther(campaign.totalAmount) }} ETH ({{ campaign.nowFundPercent }}%)</p>
          <p><strong>截止时间:</strong> {{ formatDate(campaign.deadline) }}</p>
          <p><strong>捐赠人数:</strong> {{ campaign.numFunders }} 人</p>
          <p><strong>里程碑:</strong> {{ campaign.milestone.length > 0 ? campaign.milestone.join(',') + '%' : '无' }}</p>
          <p><strong>提款比例:</strong> {{ campaign.retrievePercent.length > 0 ? campaign.retrievePercent.join(',') + '%' : '无' }}</p>
          <p><strong>奖励名额:</strong> {{ campaign.rewardX }} 人</p>
          <p><strong>奖励比例:</strong> {{ campaign.rewardPercent }}%</p>
          
          <!-- 进度条 -->
          <div class="progress-bar">
            <div 
              class="progress" 
              :style="{ width: campaign.nowFundPercent + '%' }"
            ></div>
            <div class="progress-text">
              {{ Math.min(100, campaign.nowFundPercent) }}%
            </div>
          </div>
        </div>
        
        <div class="campaign-actions">
          <input 
            type="number" 
            v-model="campaign.fundAmount" 
            placeholder="捐赠金额 (ETH)" 
            min="0" 
            step="0.01"
            class="fund-input"
          >
          <button 
            @click="fundCampaign(campaign)" 
            :disabled="!campaign.isValid"
            class="action-btn fund-btn"
          >
            捐赠
          </button>
          <button 
            @click="retrieveFunds(campaign)"
            class="action-btn retrieve-btn"
          >
            提取
          </button>
        </div>
      </div>
    </div>
    
    <!-- 交易结果弹窗 -->
    <div v-if="showModal" class="modal">
      <div class="modal-content">
        <h3>{{ modalTitle }}</h3>
        <p :class="[transactionStatus]">{{ modalMessage }}</p>
        <button @click="showModal = false" class="modal-close">关闭</button>
      </div>
    </div>
  </div>
</template>

<script setup>
import { ref, onMounted } from 'vue';
import { initEthers, getContract, formatEther, parseEther, onAccountChanged, getCurrentAccount, refreshContract } from '@/utils/ethers';

onMounted(async () => {
  try {
    // 确保先初始化ethers
    await initEthers();
    currentAccount.value = await getCurrentAccount();
    
    // 设置账户变化回调
    const unsubscribe = onAccountChanged(async (newAccount) => {
      currentAccount.value = newAccount;
      await refreshContract(); // 强制刷新合约实例
      loadCampaigns();
    });
    
    // 加载项目数据
    await loadCampaigns();
    
  } catch (error) {
    showTransactionResult("初始化错误", error.message, "error");
  }
});

// 状态管理
const connected = ref(false);
const currentAccount = ref('');
const campaigns = ref([]);
const showModal = ref(false);
const modalTitle = ref('');
const modalMessage = ref('');
const transactionStatus = ref('');
const showCreateForm = ref(false);

// 创建项目表单字段
const createFields = [
  { key: 'title', label: '标题', type: 'text', placeholder: '项目名称' },
  { key: 'description', label: '描述', type: 'text', placeholder: '项目描述' },
  { key: 'goal', label: '目标金额', type: 'number', placeholder: 'ETH数量' },
  { key: 'duration', label: '持续时间', type: 'number', placeholder: '秒数' },
  { key: 'milestone', label: '里程碑', type: 'text', placeholder: '逗号分隔, 如:30,60,100' },
  { key: 'retrievePercent', label: '提款比例', type: 'text', placeholder: '逗号分隔, 如:10,20,70' },
  { key: 'rewardX', label: '奖励名额', type: 'number', placeholder: '前X名捐赠者' },
  { key: 'rewardPercent', label: '奖励比例', type: 'number', placeholder: '百分比' }
];

// 新项目数据
const newCampaign = ref({
  title: '',
  description: '',
  goal: 0,
  duration: 0,
  milestone: '',
  retrievePercent: '',
  rewardX: 0,
  rewardPercent: 0
});

// 连接钱包
async function connectWallet() {
  if (window.ethereum) {
    try {
      const accounts = await window.ethereum.request({ 
        method: 'eth_requestAccounts' 
      });
      connected.value = true;
      currentAccount.value = accounts[0];
      loadCampaigns();
      showTransactionResult('连接钱包', '成功连接MetaMask钱包', 'success');
    } catch (error) {
      showTransactionResult('连接钱包', `失败: ${error.message}`, 'error');
    }
  } else {
    showTransactionResult('连接钱包', '请安装MetaMask钱包!', 'error');
  }
}

// 加载所有众筹项目
async function loadCampaigns() {
  try {
    const contract = await getContract();
    const campaignCount = await contract.campaignid();
    campaigns.value = [];
    
    if (campaignCount != 0) {
      for (let i = 0; i < campaignCount; i++) {
        // 获取基本campaign信息
        const campaign = await contract.campaigns(i);
        
        // 单独获取数组字段
        const milestoneArray = await contract.getMilestones(i);
        const retrievePercentArray = await contract.getRetrievePercents(i);
        
        // 转换为普通数字数组
        const milestones = milestoneArray.map(m => Number(m));
        const retrievePercents = retrievePercentArray.map(p => Number(p));
        
        campaigns.value.push({
          campaignID: i,
          host: campaign.host,
          isValid: campaign.isValid,
          isCompleted: campaign.isCompleted,
          title: campaign.title,
          description: campaign.description,
          goal: campaign.goal,
          deadline: Number(campaign.deadline),
          totalAmount: campaign.totalAmount,
          numFunders: Number(campaign.numFunders),
          milestone: milestones,
          retrievePercent: retrievePercents,
          retrieveStep: Number(campaign.retrieveStep),
          nowFundPercent: Number(campaign.nowFundPercent),
          rewardX: Number(campaign.rewardX),
          rewardPercent: Number(campaign.rewardPercent),
          fundAmount: 1
        });
      }
    }
  } catch (error) {
    showTransactionResult('加载项目', `失败: ${error.message}`, 'error');
  }
}

// 捐赠功能
async function fundCampaign(campaign) {
  try {
    const contract = await getContract();
    const tx = await contract.fund(
      campaign.campaignID,
      { value: parseEther(campaign.fundAmount) }
    );
    await tx.wait();
    showTransactionResult('捐赠', `成功捐赠 ${campaign.fundAmount} ETH`, 'success');
    loadCampaigns();
  } catch (error) {
    showTransactionResult('捐赠', `失败: ${error.message}`, 'error');
  }
}

// 提取资金
async function retrieveFunds(campaign) {
  try {
    const contract = await getContract();
    const tx = await contract.retrieve(campaign.campaignID);
    await tx.wait();
    showTransactionResult('提取', '资金提取成功', 'success');
    loadCampaigns();
  } catch (error) {
    showTransactionResult('提取', `失败: ${error.message}`, 'error');
  }
}

// 刷新状态
async function flush() {
  try {
    const contract = await getContract();
    
    // 增加 gas 限制
    const tx = await contract.flush({
      gasLimit: 500000 // 增加 gas 限制
    });
    
    await tx.wait();
    showTransactionResult('刷新', '项目状态刷新成功', 'success');
    loadCampaigns();
  } catch (error) {
    // 提供更详细的错误信息
    let errorMessage = error.message;
    
    if (error.code === 'UNPREDICTABLE_GAS_LIMIT') {
      errorMessage = "交易执行失败，可能是合约状态问题";
    } else if (error.code === -32603) {
      errorMessage = "内部 JSON-RPC 错误，请检查合约状态";
    }
    
    showTransactionResult('刷新', `失败: ${errorMessage}`, 'error');
  }
}

// 创建新项目
async function createCampaign() {
  try {
    // 验证输入
    if (!newCampaign.value.title || !newCampaign.value.description) {
      throw new Error('标题和描述不能为空');
    }
    
    // 更健壮地处理数组参数
    const milestone = (newCampaign.value.milestone || '')
      .split(',')
      .filter(item => item.trim() !== '') // 过滤空字符串
      .map(item => parseInt(item.trim()))
      .filter(item => !isNaN(item));
    
    const retrievePercent = (newCampaign.value.retrievePercent || '')
      .split(',')
      .filter(item => item.trim() !== '') // 过滤空字符串
      .map(item => parseInt(item.trim()))
      .filter(item => !isNaN(item));
    
    // 额外验证
    if (milestone.length === 0) {
      throw new Error('里程碑必须为有效的数字数组');
    }
    
    if (retrievePercent.length === 0) {
      throw new Error('提款比例必须为有效的数字数组');
    }
    
    // 检查里程碑和提款比例长度是否匹配
    if (milestone.length !== retrievePercent.length) {
      throw new Error('里程碑和提款比例的数量必须相同');
    }
    
    // 调用合约
    const contract = await getContract();
    const tx = await contract.createCampaign(
      newCampaign.value.title,
      newCampaign.value.description,
      parseFloat(newCampaign.value.goal),
      parseInt(newCampaign.value.duration),
      milestone,
      retrievePercent,
      parseInt(newCampaign.value.rewardX),
      parseInt(newCampaign.value.rewardPercent)
    );
    
    await tx.wait();
    
    // 重置表单并显示结果
    showCreateForm.value = false;
    resetNewCampaign();
    showTransactionResult('创建项目', '项目创建成功', 'success');
    loadCampaigns();
  } catch (error) {
    showTransactionResult('创建项目', `失败: ${error.message}`, 'error');
  }
}

// 重置新项目表单
function resetNewCampaign() {
  newCampaign.value = {
    title: '',
    description: '',
    goal: 0,
    duration: 0,
    milestone: '',
    retrievePercent: '',
    rewardX: 0,
    rewardPercent: 0
  };
}

// 显示交易结果
function showTransactionResult(title, message, status) {
  modalTitle.value = title;
  modalMessage.value = message;
  transactionStatus.value = status;
  showModal.value = true;
  
  // 5秒后自动关闭
  setTimeout(() => {
    showModal.value = false;
  }, 5000);
}

// 辅助函数
function shortenAddress(address) {
  return `${address.slice(0, 6)}...${address.slice(-4)}`;
}

function formatDate(timestamp) {
  return new Date(timestamp * 1000).toLocaleString();
}

function campaignStatus(campaign) {
  if (!campaign.isValid) return '已结束';
  return campaign.isCompleted ? '已筹满' : '未筹满';
}

function statusClass(campaign) {
  if (!campaign.isValid) return 'ended';
  return campaign.isCompleted ? 'completed' : 'active';
}
</script>

<style>
* {
  box-sizing: border-box;
  margin: 0;
  padding: 0;
  font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif;
}

.container {
  max-width: 1200px;
  margin: 0 auto;
  padding: 20px;
  background-color: #f8f9fa;
  min-height: 100vh;
}

.header {
  display: flex;
  justify-content: space-between;
  align-items: flex-start;
  margin-bottom: 30px;
  flex-wrap: wrap;
  gap: 20px;
}

.create-section, .wallet-section {
  display: flex;
  flex-direction: column;
  gap: 15px;
}

.create-btn, .flush-btn, .connect-btn {
  padding: 10px 20px;
  border: none;
  border-radius: 6px;
  font-weight: bold;
  cursor: pointer;
  transition: all 0.3s;
}

.create-btn {
  background-color: #4a6fa5;
  color: white;
}

.create-btn:hover {
  background-color: #3a5a8a;
}

.flush-btn {
  background-color: #5cb85c;
  color: white;
}

.flush-btn:hover {
  background-color: #4cae4c;
}

.connect-btn {
  background-color: #f0ad4e;
  color: white;
}

.connect-btn:hover {
  background-color: #ec971f;
}

.create-form {
  background-color: white;
  padding: 20px;
  border-radius: 8px;
  box-shadow: 0 2px 10px rgba(0,0,0,0.1);
  width: 350px;
}

.form-field {
  margin-bottom: 15px;
}

.form-field label {
  display: block;
  margin-bottom: 5px;
  font-weight: 500;
}

.form-field input {
  width: 100%;
  padding: 8px 12px;
  border: 1px solid #ddd;
  border-radius: 4px;
}

.submit-btn {
  padding: 10px 20px;
  background-color: #5cb85c;
  color: white;
  border: none;
  border-radius: 4px;
  cursor: pointer;
  font-weight: bold;
  width: 100%;
}

.wallet-info {
  padding: 10px 15px;
  background-color: #e9ecef;
  border-radius: 4px;
  font-size: 14px;
}

h1 {
  text-align: center;
  margin-bottom: 30px;
  color: #343a40;
}

.campaigns-container {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(380px, 1fr));
  gap: 25px;
}

.campaign-card {
  background-color: white;
  border-radius: 10px;
  box-shadow: 0 4px 12px rgba(0,0,0,0.08);
  overflow: hidden;
  transition: transform 0.3s;
}

.campaign-card:hover {
  transform: translateY(-5px);
}

.campaign-header {
  padding: 20px;
  background: linear-gradient(135deg, #6a11cb 0%, #2575fc 100%);
  color: white;
  display: flex;
  justify-content: space-between;
  align-items: center;
}

.campaign-header h2 {
  font-size: 1.4rem;
  margin: 0;
}

.status {
  padding: 5px 12px;
  border-radius: 20px;
  font-size: 0.9rem;
  font-weight: bold;
}

.status.active {
  background-color: #28a745;
}

.status.completed {
  background-color: #17a2b8;
}

.status.ended {
  background-color: #dc3545;
}

.campaign-details {
  padding: 20px;
}

.campaign-details p {
  margin-bottom: 12px;
  line-height: 1.5;
}

.progress-bar {
  height: 30px;
  background-color: #e9ecef;
  border-radius: 15px;
  margin: 20px 0;
  position: relative;
  overflow: hidden;
}

.progress {
  height: 100%;
  background: linear-gradient(90deg, #4facfe 0%, #00f2fe 100%);
  border-radius: 15px;
  transition: width 0.5s;
}

.progress-text {
  position: absolute;
  top: 0;
  left: 0;
  width: 100%;
  height: 100%;
  display: flex;
  align-items: center;
  justify-content: center;
  color: white;
  font-weight: bold;
  text-shadow: 0 1px 2px rgba(0,0,0,0.3);
}

.campaign-actions {
  padding: 15px 20px;
  background-color: #f8f9fa;
  display: flex;
  gap: 10px;
  border-top: 1px solid #eee;
}

.fund-input {
  flex: 1;
  padding: 8px 12px;
  border: 1px solid #ddd;
  border-radius: 4px;
}

.action-btn {
  padding: 8px 15px;
  border: none;
  border-radius: 4px;
  font-weight: bold;
  cursor: pointer;
  transition: all 0.2s;
}

.fund-btn {
  background-color: #4CAF50;
  color: white;
}

.fund-btn:hover {
  background-color: #45a049;
}

.retrieve-btn {
  background-color: #2196F3;
  color: white;
}

.retrieve-btn:hover {
  background-color: #0b7dda;
}

.fund-btn:disabled {
  background-color: #cccccc;
  cursor: not-allowed;
}

/* 弹窗样式 */
.modal {
  position: fixed;
  top: 0;
  left: 0;
  right: 0;
  bottom: 0;
  background-color: rgba(0,0,0,0.5);
  display: flex;
  align-items: center;
  justify-content: center;
  z-index: 1000;
}

.modal-content {
  background-color: white;
  padding: 30px;
  border-radius: 10px;
  max-width: 500px;
  width: 90%;
  text-align: center;
  box-shadow: 0 5px 15px rgba(0,0,0,0.3);
}

.modal-content h3 {
  margin-bottom: 20px;
  color: #343a40;
}

.modal-content p {
  margin-bottom: 25px;
  font-size: 1.1rem;
  line-height: 1.6;
}

.modal-content .success {
  color: #28a745;
}

.modal-content .error {
  color: #dc3545;
}

.modal-close {
  padding: 8px 25px;
  background-color: #6c757d;
  color: white;
  border: none;
  border-radius: 4px;
  cursor: pointer;
  font-weight: bold;
}

.account-info {
  padding: 8px 12px;
  background: #e9ecef;
  border-radius: 4px;
  margin-bottom: 10px;
  font-family: monospace;
  font-size: 0.9em;
}

@media (max-width: 768px) {
  .header {
    flex-direction: column;
  }
  
  .create-form {
    width: 100%;
  }
  
  .campaigns-container {
    grid-template-columns: 1fr;
  }
}
</style>