/**
 * Деплой новой PulsMarketFactory на Arc TESTNET + наполнение маркетами.
 *
 *   node /opt/puls-e2e/deploy-testnet.mjs
 *
 * Стоит ноль (тестовый USDC). Нужен, чтобы фронт проверял multiplierBps и createMarkets
 * на живой сети, пока mainnet ждёт денег.
 */
import fs from "node:fs";
import path from "node:path";
import { createPublicClient, createWalletClient, http, defineChain, parseAbi } from "viem";
import { privateKeyToAccount } from "viem/accounts";

const CONTRACTS = "/opt/puls-contracts";
const RPC = "https://rpc.testnet.arc.io";
const USDC = "0x3600000000000000000000000000000000000000";
const OUT = "/opt/puls-e2e/testnet-factory.json";

function readEnv(f) {
  const o = {};
  for (const l of fs.readFileSync(f, "utf8").split("\n")) {
    const t = l.trim();
    if (!t || t.startsWith("#") || !t.includes("=")) continue;
    const i = t.indexOf("=");
    o[t.slice(0, i).trim()] = t.slice(i + 1).trim().replace(/^["']|["']$/g, "");
  }
  return o;
}

const env = readEnv("/opt/puls-backend/.env");
const acc = privateKeyToAccount(env.PRIVATE_KEY.startsWith("0x") ? env.PRIVATE_KEY : "0x" + env.PRIVATE_KEY);
const bettor = privateKeyToAccount(env.BUYER_PRIVATE_KEY.startsWith("0x") ? env.BUYER_PRIVATE_KEY : "0x" + env.BUYER_PRIVATE_KEY);

const arc = defineChain({
  id: 5042002, name: "Arc Testnet",
  nativeCurrency: { name: "USDC", symbol: "USDC", decimals: 18 },
  rpcUrls: { default: { http: [RPC] } },
});

const pub = createPublicClient({ chain: arc, transport: http(RPC, { retryCount: 2 }) });
const w = createWalletClient({ account: acc, chain: arc, transport: http(RPC) });
const wb = createWalletClient({ account: bettor, chain: arc, transport: http(RPC) });

const GAS = { maxFeePerGas: 30_000_000_000n, maxPriorityFeePerGas: 0n };
const artifact = JSON.parse(fs.readFileSync(path.join(CONTRACTS, "out/PulsMarketFactory.sol/PulsMarketFactory.json"), "utf8"));
const abi = artifact.abi;

const erc20 = parseAbi([
  "function balanceOf(address) view returns (uint256)",
  "function approve(address,uint256) returns (bool)",
  "function allowance(address,address) view returns (uint256)",
]);

const f = parseAbi([
  "function createMarket(string question, uint64 deadline) returns (uint256)",
  "function createMarkets(string[] questions, uint64[] deadlines) returns (uint256)",
  "function bet(uint256 marketId, bool side, uint256 amount)",
  "function multiplierBps(uint256 marketId, bool side) view returns (uint256)",
  "function marketCount() view returns (uint256)",
]);

const send = async (wallet, p) => {
  const h = await wallet.writeContract(p);
  const rc = await pub.waitForTransactionReceipt({ hash: h, timeout: 120_000 });
  if (rc.status !== "success") throw new Error(`tx failed ${h}`);
  return h;
};

async function main() {
  console.log(`deployer ${acc.address}`);

  const hash = await w.deployContract({
    abi, bytecode: artifact.bytecode.object,
    args: [USDC, acc.address, acc.address], ...GAS,
  });
  const rc = await pub.waitForTransactionReceipt({ hash, timeout: 180_000 });
  const factory = rc.contractAddress;
  console.log(`\nфабрика ${factory}`);
  console.log(`  tx ${hash}  gasUsed ${rc.gasUsed}`);

  // Проверяем, что новые методы есть
  const hasMultiplier = await pub.readContract({ address: factory, abi, functionName: "MAX_FEE" }).then(() => true).catch(() => false);
  console.log(`  MAX_FEE читается: ${hasMultiplier}`);

  const now = Math.floor(Date.now() / 1000);
  const qs = [
    "Will PULS settle on Arc mainnet by end of Q1 2027?",
    "Will Walrus mainnet hold our full memory history without loss?",
    "Will the pari-mutuel pool model beat LMSR on fill rate?",
  ];
  const ds = [now + 7 * 86400, now + 14 * 86400, now + 3 * 86400].map((x) => BigInt(x));

  const batchHash = await send(w, {
    address: factory, abi: f, functionName: "createMarkets", args: [qs, ds], ...GAS,
  });
  const count = await pub.readContract({ address: factory, abi: f, functionName: "marketCount" });
  console.log(`\nбатч: создано маркетов ${count}  tx ${batchHash}`);

  // Ставки: маркет 0 — 1.00 YES против 2.00 NO, как в эталоне
  for (const [wallet, side, amt, label] of [
    [w, true, 1_000_000n, "YES 1.00"],
    [wb, false, 2_000_000n, "NO  2.00"],
  ]) {
    const owner = wallet.account.address;
    const al = await pub.readContract({ address: USDC, abi: erc20, functionName: "allowance", args: [owner, factory] });
    if (al < amt) {
      await send(wallet, { address: USDC, abi: erc20, functionName: "approve", args: [factory, amt * 1000n], ...GAS });
    }
    const h = await send(wallet, { address: factory, abi: f, functionName: "bet", args: [0n, side, amt], ...GAS });
    console.log(`  ставка ${label}  tx ${h}`);
  }

  // Главная проверка: on-chain множители
  const yes = await pub.readContract({ address: factory, abi: f, functionName: "multiplierBps", args: [0n, true] });
  const no = await pub.readContract({ address: factory, abi: f, functionName: "multiplierBps", args: [0n, false] });
  console.log(`\nmultiplierBps(0, YES) = ${yes} → ×${(Number(yes) / 10000).toFixed(4)}  (ожидание 29600)`);
  console.log(`multiplierBps(0, NO ) = ${no} → ×${(Number(no) / 10000).toFixed(4)}  (ожидание 14900)`);

  fs.writeFileSync(OUT, JSON.stringify({
    network: "arc-testnet", chainId: 5042002, factory,
    deployTx: hash, batchTx: batchHash, marketCount: Number(count),
    multiplierYesBps: Number(yes), multiplierNoBps: Number(no),
    usdc: USDC, treasury: acc.address, resolver: acc.address,
    createdAt: new Date().toISOString(),
  }, null, 2) + "\n");
  console.log(`\nсохранено в ${OUT}`);
}

main().catch((e) => { console.error("ОШИБКА:", e.shortMessage || e.message); process.exitCode = 1; });
