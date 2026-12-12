import fs from 'node:fs';
import assert from 'node:assert/strict';
import { createPublicClient, defineChain, http, parseAbi, decodeEventLog, decodeFunctionData } from 'viem';

// Read-only chain verification. No wallet, signer, environment secrets or broadcasts.
const reportPath = '/opt/puls-contracts/reports/mainnet-e2e.json';
const original = fs.readFileSync(reportPath, 'utf8');
const report = JSON.parse(original);
const deployment = JSON.parse(fs.readFileSync('/opt/puls-contracts/reports/mainnet-deployment.json', 'utf8'));
const factory = '0x0a8deb889ba2d2b371db96b8b2ba6aed1c50ac5d';
const usdc = '0x3600000000000000000000000000000000000000';
const operator = '0xD138925168aD03fEe0Cca73cD949F1077C82c093';
const chain = defineChain({ id: 5042, name: 'Arc Mainnet',
  nativeCurrency: { name: 'USDC', symbol: 'USDC', decimals: 18 },
  rpcUrls: { default: { http: ['https://rpc.mainnet.arc.io'] } } });
const p = createPublicClient({ chain, transport: http(chain.rpcUrls.default.http[0], { timeout: 20000, retryCount: 1 }) });
const abi = JSON.parse(fs.readFileSync('/opt/puls-contracts/out/PulsMarketFactory.sol/PulsMarketFactory.json', 'utf8')).abi;
const tokenAbi = parseAbi([
  'function approve(address,uint256) returns(bool)',
  'function balanceOf(address) view returns(uint256)',
  'function allowance(address,address) view returns(uint256)',
  'function decimals() view returns(uint8)',
  'event Transfer(address indexed from,address indexed to,uint256 value)',
  'event Approval(address indexed owner,address indexed spender,uint256 value)',
]);
const eqAddress = (actual, expected) => assert.equal(actual.toLowerCase(), expected.toLowerCase());
const stringify = value => JSON.stringify(value, (_, v) => typeof v === 'bigint' ? v.toString() : v, 2) + '\n';
const read = (functionName, args = [], blockNumber) => p.readContract({ address: factory, abi, functionName, args, blockNumber });
const decodeLogs = (receipt, address, eventAbi) => receipt.logs
  .filter(log => log.address.toLowerCase() === address.toLowerCase())
  .flatMap(log => { try { return [decodeEventLog({ abi: eventAbi, data: log.data, topics: log.topics })]; } catch { return []; } });
const event = (receipt, name) => {
  const events = decodeLogs(receipt, factory, abi).filter(e => e.eventName === name);
  assert.equal(events.length, 1, `Expected one ${name} event`);
  assert.equal(events[0].args.marketId, 0n);
  return events[0].args;
};
const transfer = (receipt, from, to, amount) => {
  const events = decodeLogs(receipt, usdc, tokenAbi).filter(e => e.eventName === 'Transfer' &&
    e.args.from.toLowerCase() === from.toLowerCase() && e.args.to.toLowerCase() === to.toLowerCase());
  assert.equal(events.length, 1, 'Expected one matching USDC transfer');
  assert.equal(events[0].args.value, amount);
};

assert.equal(report.status, 'verified', 'Existing execution must already be complete');
assert.equal(report.chainId, 5042);
eqAddress(report.factory, factory);
assert.equal(report.marketId, 0);
assert.equal(await p.getChainId(), 5042);
assert.notEqual(await p.getCode({ address: factory }), '0x');
eqAddress(deployment.address, factory);
const deploymentReceipt = await p.getTransactionReceipt({ hash: deployment.hash });
assert.equal(deploymentReceipt.status, 'success');
eqAddress(deploymentReceipt.contractAddress, factory);
eqAddress(deploymentReceipt.from, operator);
eqAddress(await read('usdc'), usdc);
eqAddress(await read('owner'), operator);
eqAddress(await read('resolver'), operator);
eqAddress(await read('treasury'), operator);
assert.equal(await p.readContract({ address: usdc, abi: tokenAbi, functionName: 'decimals' }), 6);

const expectedFunctions = ['createMarket', 'approve', 'bet', 'bet', 'resolveMarket', 'claim', 'withdrawFees', 'closeClaims'];
assert.deepEqual(report.txs.map(t => t.functionName), expectedFunctions);
const receipts = [];
const transactions = [];
for (let i = 0; i < report.txs.length; ++i) {
  const { hash, functionName } = report.txs[i];
  const [rc, tx] = await Promise.all([p.getTransactionReceipt({ hash }), p.getTransaction({ hash })]);
  assert.equal(rc.status, 'success', functionName);
  eqAddress(rc.from, operator);
  eqAddress(rc.to, functionName === 'approve' ? usdc : factory);
  assert.equal(tx.value, 0n);
  if (i) {
    const prev = receipts[i - 1];
    assert.ok(rc.blockNumber > prev.blockNumber ||
      (rc.blockNumber === prev.blockNumber && rc.transactionIndex > prev.transactionIndex), 'Transaction order');
    assert.ok(tx.nonce > transactions[i - 1].nonce, 'Nonce order');
  }
  const decoded = decodeFunctionData({ abi: functionName === 'approve' ? tokenAbi : abi, data: tx.input });
  assert.equal(decoded.functionName, functionName);
  const expectedArgs = [null, [factory, 30000n], [0n, true, 10000n], [0n, false, 20000n],
    [0n, true], [0n], [0n], [0n]][i];
  if (expectedArgs) assert.deepEqual(decoded.args.map(v => typeof v === 'string' ? v.toLowerCase() : v), expectedArgs);
  else {
    assert.ok(decoded.args[0].startsWith('INTERNAL SMOKE TEST ONLY'));
    assert.equal(decoded.args[1], BigInt(report.deadline));
  }
  receipts.push(rc);
  transactions.push(tx);
}
const created = event(receipts[0], 'MarketCreated');
assert.ok(created.question.startsWith('INTERNAL SMOKE TEST ONLY'));
assert.equal(created.deadline, BigInt(report.deadline));
assert.equal(created.feeBps, 200);
const creationBlock = await p.getBlock({ blockNumber: receipts[0].blockNumber });
const deadlineDelta = created.deadline - creationBlock.timestamp;
assert.ok(deadlineDelta > 0n && deadlineDelta <= 100n, 'Deadline within +100 sec');
const [yes, no] = [event(receipts[2], 'Bet'), event(receipts[3], 'Bet')];
for (const bet of [yes, no]) eqAddress(bet.user, operator);
assert.equal(yes.side, true); assert.equal(yes.amount, 10000n);
assert.equal(no.side, false); assert.equal(no.amount, 20000n);
transfer(receipts[2], operator, factory, 10000n);
transfer(receipts[3], operator, factory, 20000n);
const approvalEvents = decodeLogs(receipts[1], usdc, tokenAbi).filter(e => e.eventName === 'Approval');
assert.ok(approvalEvents.some(e => e.args.owner.toLowerCase() === operator.toLowerCase() &&
  e.args.spender.toLowerCase() === factory && e.args.value === 30000n));
const resolved = event(receipts[4], 'Resolved');
assert.equal(resolved.outcome, true); assert.equal(resolved.refund, false); assert.equal(resolved.feeAmount, 400n);
const resolutionBlock = await p.getBlock({ blockNumber: receipts[4].blockNumber });
assert.ok(resolutionBlock.timestamp >= created.deadline);
const claimedEvent = event(receipts[5], 'Claimed');
eqAddress(claimedEvent.user, operator); assert.equal(claimedEvent.payout, 29600n);
transfer(receipts[5], factory, operator, 29600n);
const feeEvent = event(receipts[6], 'FeesWithdrawn');
eqAddress(feeEvent.treasury, operator); assert.equal(feeEvent.amount, 400n);
transfer(receipts[6], factory, operator, 400n);
event(receipts[7], 'ClaimsClosed');

// Historical calls prove the preview and quote before funds were claimed.
assert.equal(await read('marketCount', [], creationBlock.number - 1n), 0n);
const quoteYes = await read('multiplierBps', [0n, true], receipts[3].blockNumber);
const quoteNo = await read('multiplierBps', [0n, false], receipts[3].blockNumber);
const previewBeforeClaim = await read('previewClaim', [0n, operator], receipts[4].blockNumber);
const previewAfterClaim = await read('previewClaim', [0n, operator], receipts[5].blockNumber);
assert.equal(quoteYes, 29600n); assert.equal(quoteNo, 14900n);
assert.equal(previewBeforeClaim, 29600n); assert.equal(previewAfterClaim, 0n);

// Pin all final checks to one block for a consistent current state.
const latest = await p.getBlock();
const at = latest.number;
const [market, factoryBalance, allowance, claimed, preview, count] = await Promise.all([
  read('getMarket', [0n], at),
  p.readContract({ address: usdc, abi: tokenAbi, functionName: 'balanceOf', args: [factory], blockNumber: at }),
  p.readContract({ address: usdc, abi: tokenAbi, functionName: 'allowance', args: [operator, factory], blockNumber: at }),
  read('claimed', [0n, operator], at),
  read('previewClaim', [0n, operator], at),
  read('marketCount', [], at),
]);
assert.ok(market.question.startsWith('INTERNAL SMOKE TEST ONLY'));
assert.equal(market.resolved, true); assert.equal(market.outcome, true);
assert.equal(market.claimsClosed, true); assert.equal(market.feeClaimed, true);
assert.equal(market.poolYes, 10000n); assert.equal(market.poolNo, 20000n);
assert.equal(market.totalClaimed, 29600n); assert.equal(market.feeAmount, 400n);
assert.equal(market.eligibleClaims, 1n); assert.equal(market.processedClaims, 1n);
assert.equal(factoryBalance, 0n); assert.equal(allowance, 0n);
assert.equal(claimed, true); assert.equal(preview, 0n);
assert.ok(count >= 1n);

report.status = 'verified';
report.verification = {
  verifiedAt: new Date().toISOString(), mode: 'read-only verification of completed market 0 execution',
  scriptAttempt: { command: 'node /opt/puls-e2e/mainnet-smoke.mjs',
    exitCode: 1, error: 'Existing e2e report; inspect before any retry', additionalTransactionsSent: 0 },
  blockNumber: at, blockHash: latest.hash, operator, usdc, marketCount: count,
  deploymentHash: deployment.hash, deploymentReceiptStatus: deploymentReceipt.status,
  question: market.question, deadline: market.deadline, deadlineDeltaFromCreationSeconds: deadlineDelta,
  yesBetRaw: yes.amount, noBetRaw: no.amount,
  multiplierBpsYes: quoteYes, multiplierYes: '2.96', multiplierBpsNo: quoteNo,
  previewBeforeClaimRaw: previewBeforeClaim, previewAfterClaimRaw: previewAfterClaim,
  payoutRaw: claimedEvent.payout, payoutUSDC: '0.0296', feeRaw: feeEvent.amount, feeUSDC: '0.0004',
  factoryBalanceRaw: factoryBalance, allowanceRaw: allowance, claimed, postClaimPreviewRaw: preview,
  resolved: market.resolved, outcomeYes: market.outcome, claimsClosed: market.claimsClosed,
  feeClaimed: market.feeClaimed, eligibleClaims: market.eligibleClaims, processedClaims: market.processedClaims,
  receiptChecks: receipts.map((rc, i) => ({ functionName: report.txs[i].functionName, hash: rc.transactionHash,
    status: rc.status, blockNumber: rc.blockNumber, gasUsed: rc.gasUsed })),
  lastOperation: 'closeClaims', lastTransactionHash: receipts[7].transactionHash,
};
// Keep the original execution evidence and atomically enrich the requested report.
const backupPath = reportPath + '.before-reverification.json';
if (!fs.existsSync(backupPath)) fs.copyFileSync(reportPath, backupPath, fs.constants.COPYFILE_EXCL);
const temporaryPath = reportPath + '.verification-tmp';
fs.writeFileSync(temporaryPath, stringify(report));
fs.renameSync(temporaryPath, reportPath);
console.log('VERIFIED: receipts, transfers, historical preview and all final state checks passed');
console.log('Report: ' + reportPath);
console.log('Last transaction: ' + receipts[7].transactionHash);
