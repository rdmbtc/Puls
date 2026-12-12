import fs from 'node:fs';
import path from 'node:path';
import { createWalletClient, http } from 'viem';
import { privateKeyToAccount } from 'viem/accounts';
import { ARC, root, preflight } from './mainnetPreflight.mjs';

async function main() {
  const broadcast = process.argv.includes('--broadcast');
  // This section contains public state only. Signer/provider errors below are
  // deliberately never serialized, since they can contain signing requests.
  let p;
  try { p = await preflight(); }
  catch (error) {
    if (error?.constructor === Error) console.error(error.message);
    throw error;
  }
  if (!broadcast) return; // Default run is read-only and never loads a private key.
  const key = process.env.DEPLOYER_PRIVATE_KEY;
  if (!key || !/^0x[0-9a-fA-F]{64}$/.test(key)) throw new Error('Set DEPLOYER_PRIVATE_KEY in the process environment.');
  const account = privateKeyToAccount(key);
  if (account.address.toLowerCase() !== p.deployer.toLowerCase()) throw new Error('Signer does not match checked deployer.');
  const wallet = createWalletClient({ account, chain: ARC, transport: http(process.env.ARC_MAINNET_RPC || ARC.rpcUrls.default.http[0], { retryCount: 0 }) });
  const hash = await wallet.deployContract({ abi: p.artifact.abi, bytecode: p.bytecode, args: p.args,
    gas: p.gas, maxFeePerGas: p.maxFeePerGas, maxPriorityFeePerGas: p.maxPriorityFeePerGas });
  // Persist the hash before receipt polling. Never auto-retry a missing receipt.
  const reportPath = path.join(root, 'reports/mainnet-deployment.json');
  const report = { chainId: 5042, hash, deployer: account.address, status: 'pending', timestamp: new Date().toISOString() };
  fs.writeFileSync(reportPath, JSON.stringify(report, null, 2) + '\n');
  console.log(`Transaction: ${hash}`);
  const receipt = await p.client.waitForTransactionReceipt({ hash, timeout: 120000 });
  if (receipt.status !== 'success' || !receipt.contractAddress) throw new Error('Deployment failed; inspect the saved hash before retrying.');
  const address = receipt.contractAddress;
  const code = await p.client.getCode({ address });
  if (!code || code === '0x') throw new Error('Deployment returned empty runtime code.');
  // Immutables are patched into runtime, so verify configuration with calls.
  const config = {};
  for (const functionName of ['usdc', 'treasury', 'resolver', 'owner', 'feeBps', 'MAX_FEE', 'marketCount']) {
    const value = await p.client.readContract({ address, abi: p.artifact.abi, functionName });
    config[functionName] = typeof value === 'bigint' ? value.toString() : value;
  }
  if (config.usdc.toLowerCase() !== p.args[0].toLowerCase() ||
      config.treasury.toLowerCase() !== p.args[1].toLowerCase() ||
      config.resolver.toLowerCase() !== p.args[2].toLowerCase() ||
      config.owner.toLowerCase() !== account.address.toLowerCase() ||
      String(config.feeBps) !== '200' || String(config.MAX_FEE) !== '500' || String(config.marketCount) !== '0') {
    throw new Error('Deployed configuration mismatch.');
  }
  Object.assign(report, { address, status: 'verified', blockNumber: receipt.blockNumber.toString(),
    gasUsed: receipt.gasUsed.toString(), config });
  fs.writeFileSync(reportPath, JSON.stringify(report, null, 2) + '\n');
  console.log(`Factory verified: ${address}`);
}

main().catch(() => {
  // Provider errors may contain serialized signing requests: keep logs secret-free.
  console.error('Deployment stopped. Check the public preflight output and reports/mainnet-deployment.json. No automatic retry.');
  process.exitCode = 1;
});
