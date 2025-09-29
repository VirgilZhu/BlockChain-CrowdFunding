import { ethers } from 'ethers';
import CrowdFundingABI from '@/contracts/CrowdFunding.json';

const contractAddress = import.meta.env.VITE_CONTRACT_ADDRESS || "0x5FbDB2315678afecb367f032d93F642f64180aa3";

// 状态变量
let provider = null;
let signer = null;
let contractInstance = null;
let currentAccount = null;

// 账户变化回调列表
const accountChangedCallbacks = new Set();

// 初始化以太坊环境
export async function initEthers() {
  if (!window.ethereum) {
    throw new Error("请安装MetaMask!");
  }

  // 如果已经初始化，直接返回
  if (provider && signer) {
    return { provider, signer, contract: contractInstance };
  }

  try {
    // 创建新的provider和signer
    provider = new ethers.BrowserProvider(window.ethereum);
    signer = await provider.getSigner();
    currentAccount = await signer.getAddress();

    // 创建合约实例
    contractInstance = new ethers.Contract(
      contractAddress,
      CrowdFundingABI,
      signer
    );

    // 设置账户变化监听
    setupAccountListener();
    
    return { provider, signer, contract: contractInstance };
  } catch (error) {
    console.error("Ethers初始化失败:", error);
    throw error;
  }
}

// 设置账户变化监听
function setupAccountListener() {
  if (window.ethereum) {
    window.ethereum.on('accountsChanged', async (accounts) => {
      if (accounts.length > 0) {
        try {
          // 重新初始化以太坊环境
          provider = new ethers.BrowserProvider(window.ethereum);
          signer = await provider.getSigner();
          currentAccount = await signer.getAddress();
          contractInstance = new ethers.Contract(
            contractAddress,
            CrowdFundingABI,
            signer
          );

          // 执行所有回调
          accountChangedCallbacks.forEach(cb => cb(currentAccount));
        } catch (error) {
          console.error("账户变化处理失败:", error);
        }
      }
    });
  }
}

// 注册账户变化回调
export function onAccountChanged(callback) {
  accountChangedCallbacks.add(callback);
  return () => accountChangedCallbacks.delete(callback); // 返回取消订阅函数
}

// 获取合约实例（确保已初始化）
export async function getContract() {
  if (!contractInstance) {
    await initEthers();
  }
  return contractInstance;
}

// 获取当前账户
export async function getCurrentAccount() {
  if (!currentAccount) {
    await initEthers();
  }
  return currentAccount;
}

// 工具函数
export function formatEther(value) {
  return ethers.formatEther(value);
}

export function parseEther(value) {
  return ethers.parseEther(value.toString());
}

export function safeToNumber(value) {
  if (typeof value === 'bigint') {
    return Number(value);
  }
  return value;
}

// 强制刷新合约实例
export async function refreshContract() {
  if (window.ethereum) {
    provider = new ethers.BrowserProvider(window.ethereum);
    signer = await provider.getSigner();
    currentAccount = await signer.getAddress();
    contractInstance = new ethers.Contract(
      contractAddress,
      CrowdFundingABI,
      signer
    );
  }
  return contractInstance;
}