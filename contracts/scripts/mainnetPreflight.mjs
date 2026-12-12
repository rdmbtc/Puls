import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { createPublicClient, defineChain, encodeDeployData, getAddress, http, parseAbi } from 'viem';

export const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
export const USDC = '0x3600000000000000000000000000000000000000';
export const DEPLOYER = '0xD138925168aD03fEe0Cca73cD949F1077C82c093';
export const ARC = defineChain({
  id: 5042, name: 'Arc Mainnet',
  nativeCurrency: { name: 'USDC', symbol: 'USDC', decimals: 18 },
  rpcUrls: { default: { http: ['https://rpc.mainnet.arc.io'] } },
});
export const tokenAbi = parseAbi([
  'function decimals() view returns (uint8)',
  'function isBlacklisted(address) view returns (bool)',
]);
export function sha256(file) {
  return createHash('sha256').update(fs.readFileSync(path.join(root, file))).digest('hex');
}

export function checkAudit() {
  const audit = JSON.parse(fs.readFileSync(path.join(root, 'reports/audit-gate.json'), 'utf8'));
  if (audit.status !== 'closed' || audit.checks.length !== 22 ||
      new Set(audit.checks.map(c => c.id)).size !== 22 ||
      !audit.checks.every(c => Number.isInteger(c.id) && c.id >= 1 && c.id <= 22 &&
        ['OK', 'fixed', 'not-applicable'].includes(c.status))) {
    throw new Error('Audit is open: see reports/task2/AUDIT_TASK2.md.');
  }
  if (audit.arcNetwork !== 'arc' || audit.evmVersion !== 'osaka') {
    throw new Error('Audit requires genuine arc-forge --network arc with Osaka.');
  }
  for (const [file, digest] of Object.entries(audit.sha256)) {
    if (sha256(file) !== digest) throw new Error(`Audit hash changed: ${file}`);
  }
  for (const required of ['src/PulsMarket.sol', 'src/PulsMarketFactory.sol', 'foundry.toml',
    'out/PulsMarketFactory.sol/PulsMarketFactory.json', 'scripts/deployMainnet.mjs',
    'scripts/mainnetPreflight.mjs', 'package-lock.json', 'abi/PulsMarketFactory.json',
    'test/PulsMarketFactoryBatch.t.sol', 'reports/task2/arc-forge.log',
    'reports/task2/arc-build.log']) {
    if (!audit.sha256[required]) throw new Error(`Missing audit hash: ${required}`);
  }
}

export function checkFunds() {
  // Execute on the VPS; the user's checker is authoritative and MUST exit 0.
  const checker = '/opt/puls-memory/check_funds.py';
  if (!fs.existsSync(checker)) throw new Error(`Run deployment on VPS: missing ${checker}`);
  try {
    process.stdout.write(execFileSync('python3', [checker], { encoding: 'utf8', timeout: 90000 }));
  } catch (error) {
    if (error.stdout) process.stdout.write(error.stdout);
    throw new Error('Funds checker failed; broadcasting is prohibited.');
  }
}

export async function preflight() {
  checkAudit();
  checkFunds();
  const deployer = getAddress(process.env.DEPLOYER_ADDRESS || DEPLOYER);
  if (deployer.toLowerCase() !== DEPLOYER.toLowerCase()) {
    throw new Error('Deployer must match the address checked by check_funds.py.');
  }
  const treasury = getAddress(process.env.TREASURY_ADDRESS || deployer);
  const resolver = getAddress(process.env.RESOLVER_ADDRESS || deployer);
  const client = createPublicClient({ chain: ARC, transport: http(process.env.ARC_MAINNET_RPC || ARC.rpcUrls.default.http[0], { timeout: 20000, retryCount: 1 }) });
  if (await client.getChainId() !== 5042) throw new Error('RPC chain ID must be 5042.');
  if (await client.readContract({ address: USDC, abi: tokenAbi, functionName: 'decimals' }) !== 6) {
    throw new Error('ERC-20 USDC decimals must be 6.');
  }
  for (const address of new Set([deployer, treasury, resolver])) {
    if (address === '0x0000000000000000000000000000000000000000' ||
        await client.readContract({ address: USDC, abi: tokenAbi, functionName: 'isBlacklisted', args: [address] })) {
      throw new Error(`Zero or blocked address: ${address}`);
    }
  }
  const artifact = JSON.parse(fs.readFileSync(path.join(root, 'out/PulsMarketFactory.sol/PulsMarketFactory.json'), 'utf8'));
  const bytecode = artifact.bytecode.object.startsWith('0x') ? artifact.bytecode.object : `0x${artifact.bytecode.object}`;
  const args = [USDC, treasury, resolver];
  const gasPrice = await client.getGasPrice();
  const priority = 1_000_000_000n;
  const maxFeePerGas = (gasPrice > 25_000_000_000n ? gasPrice : 25_000_000_000n) * 2n;
  const data = encodeDeployData({ abi: artifact.abi, bytecode, args });
  const estimate = await client.estimateGas({ account: deployer, data, maxFeePerGas, maxPriorityFeePerGas: priority });
  const gas = (estimate * 120n + 99n) / 100n;
  const balance = await client.getBalance({ address: deployer });
  if (balance < gas * maxFeePerGas) throw new Error('Insufficient native USDC for gas estimate plus 20% margin.');
  console.log(JSON.stringify({ chainId: 5042, deployer, treasury, resolver, usdc: USDC,
    tokenDecimals: 6, nativeDecimals: 18, estimateGas: estimate.toString(), gasLimit: gas.toString(),
    maxFeePerGas: maxFeePerGas.toString(), maxCostNativeUSDCWei: (gas * maxFeePerGas).toString(),
    broadcast: false }, null, 2));
  return { client, artifact, bytecode, args, deployer, gas, maxFeePerGas, maxPriorityFeePerGas: priority };
}
