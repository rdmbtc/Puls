/**
 * Живой e2e PulsMarketFactory на Arc TESTNET. Стоит ноль, тратит только тестовый USDC.
 *
 *   cd /opt/puls-contracts && node /opt/puls-e2e/e2e-testnet.mjs
 *
 * Сценарий: деплой → createMarket → bet YES 1 / NO 2 → резолв YES → claim → fee → closeClaims.
 * Ожидание по формуле: YES получает 2.96, treasury 0.04, на контракте остаётся 0.
 */
import fs from "node:fs";
import path from "node:path";
import { createPublicClient, createWalletClient, http, defineChain, getAddress, parseAbi } from "viem";
import { privateKeyToAccount } from "viem/accounts";

const CONTRACTS = "/opt/puls-contracts";
const ENV = "/opt/puls-backend/.env";
const RPC = "https://rpc.testnet.arc.io";
const USDC = "0x3600000000000000000000000000000000000000";

function readEnv(file) {
  const out = {};
  for (const line of fs.readFileSync(file, "utf8").split("\n")) {
    const t = line.trim();
    if (!t || t.startsWith("#") || !t.includes("=")) continue;
    const i = t.indexOf("=");
    out[t.slice(0, i).trim()] = t.slice(i + 1).trim().replace(/^["']|["']$/g, "");
  }
  return out;
}

const env = readEnv(ENV);
const deployer = privateKeyToAccount(env.PRIVATE_KEY.startsWith("0x") ? env.PRIVATE_KEY : "0x" + env.PRIVATE_KEY);
const bettor = privateKeyToAccount(env.BUYER_PRIVATE_KEY.startsWith("0x") ? env.BUYER_PRIVATE_KEY : "0x" + env.BUYER_PRIVATE_KEY);

const arc = defineChain({
  id: 5042002,
  name: "Arc Testnet",
  nativeCurrency: { name: "USDC", symbol: "USDC", decimals: 18 },
  rpcUrls: { default: { http: [RPC] } },
});

const pub = createPublicClient({ chain: arc, transport: http(RPC, { retryCount: 2 }) });
const wDeployer = createWalletClient({ account: deployer, chain: arc, transport: http(RPC) });
const wBettor = createWalletClient({ account: bettor, chain: arc, transport: http(RPC) });

const erc20 = parseAbi([
  "function balanceOf(address) view returns (uint256)",
  "function approve(address,uint256) returns (bool)",
  "function allowance(address,address) view returns (uint256)",
]);

const artifact = JSON.parse(fs.readFileSync(path.join(CONTRACTS, "out/PulsMarketFactory.sol/PulsMarketFactory.json"), "utf8"));
const abi = artifact.abi;
const factoryAbi = parseAbi([
  "function createMarket(string question, uint64 deadline) returns (uint256)",
  "function bet(uint256 marketId, bool side, uint256 amount)",
  "function resolveMarket(uint256 marketId, bool outcome)",
  "function claim(uint256 marketId) returns (uint256)",
  "function withdrawFees(uint256 marketId) returns (uint256)",
  "function closeClaims(uint256 marketId)",
  "function sweepDust(uint256 marketId) returns (uint256)",
  "function previewClaim(uint256 marketId, address user) view returns (uint256)",
  "function marketCount() view returns (uint256)",
  "function getMarket(uint256) view returns ((string,uint64,uint16,bool,bool,bool,uint256,uint256,uint256,uint256,uint256,uint256,bool))",
]);

const log = (...a) => console.log(...a);
const wait = (s) => new Promise((r) => setTimeout(r, s * 1000));

async function send(wallet, params) {
  const hash = await wallet.writeContract(params);
  const rc = await pub.waitForTransactionReceipt({ hash, timeout: 90_000 });
  if (rc.status !== "success") throw new Error(`tx failed: ${hash}`);
  return hash;
}

async function main() {
  log(`deployer ${deployer.address}`);
  log(`bettor   ${bettor.address}`);
  const gas = await pub.getGasPrice();
  log(`gas price ${gas} wei`);

  // 1. Деплой
  const deployHash = await wDeployer.deployContract({
    abi, bytecode: artifact.bytecode.object,
    args: [USDC, deployer.address, deployer.address],
    maxFeePerGas: 30_000_000_000n, maxPriorityFeePerGas: 0n,
  });
  const rc = await pub.waitForTransactionReceipt({ hash: deployHash, timeout: 120_000 });
  const factory = rc.contractAddress;
  log(`\n1. ФАБРИКА ${factory}  gasUsed=${rc.gasUsed}  tx=${deployHash}`);

  const cfg = {};
  for (const f of ["usdc", "treasury", "resolver", "owner", "feeBps", "MAX_FEE", "marketCount"]) {
    cfg[f] = await pub.readContract({ address: factory, abi, functionName: f });
  }
  log(`   конфиг: usdc=${cfg.usdc} fee=${cfg.feeBps} maxFee=${cfg.MAX_FEE} markets=${cfg.marketCount}`);

  // 2. Маркет с коротким дедлайном
  const now = Math.floor(Date.now() / 1000);
  const deadline = BigInt(now + 75);
  const createHash = await send(wDeployer, {
    address: factory, abi: factoryAbi, functionName: "createMarket",
    args: ["E2E: will PULS settle on mainnet?", deadline],
    maxFeePerGas: 30_000_000_000n, maxPriorityFeePerGas: 0n,
  });
  const marketId = (await pub.readContract({ address: factory, abi: factoryAbi, functionName: "marketCount" })) - 1n;
  log(`\n2. МАРКЕТ id=${marketId} deadline=${deadline}  tx=${createHash}`);

  // 3. Ставки
  for (const [who, wallet, side, amount] of [
    ["YES 1.00 USDC", wDeployer, true, 1_000_000n],
    ["NO  2.00 USDC", wBettor, false, 2_000_000n],
  ]) {
    const owner = wallet.account.address;
    const al = await pub.readContract({ address: USDC, abi: erc20, functionName: "allowance", args: [owner, factory] });
    if (al < amount) {
      await send(wallet, { address: USDC, abi: erc20, functionName: "approve", args: [factory, amount * 1000n],
        maxFeePerGas: 30_000_000_000n, maxPriorityFeePerGas: 0n });
    }
    const h = await send(wallet, { address: factory, abi: factoryAbi, functionName: "bet",
      args: [marketId, side, amount], maxFeePerGas: 30_000_000_000n, maxPriorityFeePerGas: 0n });
    log(`3. ставка ${who}  tx=${h}`);
  }

  const pooled = await pub.readContract({ address: USDC, abi: erc20, functionName: "balanceOf", args: [factory] });
  log(`   на контракте ${Number(pooled) / 1e6} USDC (пул 3.00)`);

  // 4. Ждём дедлайн
  const left = Number(deadline) - Math.floor(Date.now() / 1000);
  if (left > 0) { log(`\n4. ждём дедлайн ${left}s`); await wait(left + 3); }

  // 5. Резолв
  const resolveHash = await send(wDeployer, { address: factory, abi: factoryAbi, functionName: "resolveMarket",
    args: [marketId, true], maxFeePerGas: 30_000_000_000n, maxPriorityFeePerGas: 0n });
  const m = await pub.readContract({ address: factory, abi: factoryAbi, functionName: "getMarket", args: [marketId] });
  log(`\n5. РЕЗОЛВ YES  fee=${Number(m[11]) / 1e6} USDC  tx=${resolveHash}`);

  const previewYes = await pub.readContract({ address: factory, abi: factoryAbi, functionName: "previewClaim", args: [marketId, deployer.address] });
  const previewNo = await pub.readContract({ address: factory, abi: factoryAbi, functionName: "previewClaim", args: [marketId, bettor.address] });
  log(`   preview YES ${Number(previewYes) / 1e6} (ожидание 2.96) · NO ${Number(previewNo) / 1e6} (ожидание 0)`);

  // 6. Claim
  const before = await pub.readContract({ address: USDC, abi: erc20, functionName: "balanceOf", args: [deployer.address] });
  const claimHash = await send(wDeployer, { address: factory, abi: factoryAbi, functionName: "claim",
    args: [marketId], maxFeePerGas: 30_000_000_000n, maxPriorityFeePerGas: 0n });
  const after = await pub.readContract({ address: USDC, abi: erc20, functionName: "balanceOf", args: [deployer.address] });
  log(`\n6. CLAIM  получил ${Number(after - before) / 1e6} USDC  tx=${claimHash}`);

  // 7. Комиссия и закрытие
  const feeHash = await send(wDeployer, { address: factory, abi: factoryAbi, functionName: "withdrawFees",
    args: [marketId], maxFeePerGas: 30_000_000_000n, maxPriorityFeePerGas: 0n });
  log(`7. FEE    tx=${feeHash}`);
  const closeHash = await send(wDeployer, { address: factory, abi: factoryAbi, functionName: "closeClaims",
    args: [marketId], maxFeePerGas: 30_000_000_000n, maxPriorityFeePerGas: 0n });
  log(`8. CLOSE  tx=${closeHash}`);

  const rest = await pub.readContract({ address: USDC, abi: erc20, functionName: "balanceOf", args: [factory] });
  log(`\nитог: на контракте осталось ${Number(rest) / 1e6} USDC (ожидание 0.00)`);
  log(`factory=${factory} marketId=${marketId}`);
}

main().catch((e) => { console.error("ОШИБКА:", e.shortMessage || e.message); process.exitCode = 1; });
