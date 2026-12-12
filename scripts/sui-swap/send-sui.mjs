/**
 * Перевод SUI с mainnet-кошелька PULS на внешний адрес.
 *
 *   node send-sui.mjs <получатель> <сумма SUI> [--execute]
 *
 * Без --execute только симуляция: видно, сколько уйдёт на газ и пройдёт ли вообще.
 * Ключ берётся из /opt/puls-backend/.env (MORSE_PRIVATE_KEY), в вывод не попадает.
 */
import fs from "node:fs";
import { SuiGrpcClient } from "@mysten/sui/grpc";
import { Transaction } from "@mysten/sui/transactions";
import { Ed25519Keypair } from "@mysten/sui/keypairs/ed25519";
import { decodeSuiPrivateKey } from "@mysten/sui/cryptography";

const RPC = "https://fullnode.mainnet.sui.io:443";
const SUI = "0x2::sui::SUI";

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

function keypairFromBech32(s) {
  const CHARSET = "qpzry9x8gf2tvdw0s3jn54khce6mua7l";
  const data = s.slice("suiprivkey1".length);
  const bytes = [];
  for (const ch of data) {
    const v = CHARSET.indexOf(ch);
    if (v < 0) continue;
    bytes.push(v);
  }
  const payload = bytes.slice(0, -6);
  let acc = 0, bits = 0;
  const out = [];
  for (const v of payload) {
    acc = (acc << 5) | v;
    bits += 5;
    while (bits >= 8) { bits -= 8; out.push((acc >> bits) & 0xff); }
  }
  return Ed25519Keypair.fromSecretKey(Uint8Array.from(out.slice(1, 33)));
}

async function main() {
  const to = process.argv[2];
  const amountSui = Number(process.argv[3]);
  const execute = process.argv.includes("--execute");

  if (!/^0x[0-9a-fA-F]{64}$/.test(to || "")) throw new Error("адрес получателя не похож на Sui-адрес");
  if (!(amountSui > 0)) throw new Error("сумма должна быть больше нуля");

  const env = readEnv("/opt/puls-backend/.env");
  const decoded = decodeSuiPrivateKey(env.MORSE_PRIVATE_KEY);
  if (decoded.scheme !== 'ED25519') throw new Error('Unexpected key scheme');
  const kp = Ed25519Keypair.fromSecretKey(decoded.secretKey);
  const from = kp.toSuiAddress();
  if (from !== '0x29942f2e9ace38f52d24923402a89ff22ebcd107e818b5a25327cb62830f91ec') throw new Error('Unexpected source wallet');
  if (from.toLowerCase() === to.toLowerCase()) throw new Error("отправитель и получатель совпадают");

  const client = new SuiGrpcClient({ network: "mainnet", baseUrl: RPC });
  const bal = await client.getBalance({ owner: from, coinType: SUI });
  const balMist = BigInt(bal.balance.balance || "0");
  const amountText = process.argv[3];
  if (!/^\d+(\.\d{1,9})?$/.test(amountText || '')) throw new Error('Invalid SUI amount');
  const [whole, fraction = ''] = amountText.split('.');
  const amountMist = BigInt(whole) * 1_000_000_000n + BigInt(fraction.padEnd(9, '0'));
  if (amountMist + 10_000_000n + 1_500_000_000n > balMist) throw new Error('Would breach 1.5 SUI operating reserve');

  console.log(`откуда   ${from}`);
  console.log(`баланс   ${(Number(balMist) / 1e9).toFixed(6)} SUI`);
  console.log(`перевод  ${amountSui} SUI → ${to}`);
  if (amountMist >= balMist) throw new Error("сумма больше баланса — газ платить нечем");

  const tx = new Transaction();
  tx.setSender(from);
  // Explicit budget avoids reserving the entire changing address balance.
  tx.setGasBudget(10_000_000n);
  const [split] = tx.splitCoins(tx.gas, [amountMist]);
  tx.transferObjects([split], to);

  const sim = await client.simulateTransaction({ transaction: tx, include: { effects: true } });
  const failed = sim.FailedTransaction;
  if (sim.$kind !== 'Transaction' || !sim.Transaction?.status?.success) {
    console.error("СИМУЛЯЦИЯ НЕ ПРОШЛА:", JSON.stringify(failed.status?.error || failed).slice(0, 600));
    process.exitCode = 1;
    return;
  }
  // Форма effects в gRPC-клиенте отличается от JSON-RPC: пробуем оба места.
  const gu = sim.Transaction?.effects?.gasUsed || sim.Transaction?.gasUsed || sim.effects?.gasUsed;
  const net = gu
    ? BigInt(gu.computationCost) + BigInt(gu.storageCost) - BigInt(gu.storageRebate || 0)
    : null;
  console.log(`газ      ${net ? (Number(net) / 1e9).toFixed(6) : "?"} SUI`);
  console.log(`останется ${net ? (Number(balMist - amountMist - net) / 1e9).toFixed(6) : "?"} SUI`);

  if (!execute) {
    console.log("\nсимуляция пройдена. повтори с --execute, чтобы отправить");
    return;
  }

  const res = await client.signAndExecuteTransaction({ signer: kp, transaction: tx });
  const digest = res.Transaction?.digest || res.digest;
  const status = res.Transaction?.status?.success ?? res.effects?.status?.success;
  console.log(`\nОТПРАВЛЕНО digest ${digest}  status ${status}`);

  if (digest) {
    for (let i = 0; i < 10; i++) {
      const t = await client.getTransaction({ digest, include: { effects: true } });
      const ok = t.Transaction?.status?.success ?? t.effects?.status?.success;
      if (ok !== undefined) { console.log(`подтверждено: ${ok}`); break; }
      await new Promise((r) => setTimeout(r, 2000));
    }
    const after = await client.getBalance({ owner: from, coinType: SUI });
    const toBal = await client.getBalance({ owner: to, coinType: SUI });
    console.log(`баланс отправителя после ${(Number(after.balance.balance) / 1e9).toFixed(6)} SUI`);
    console.log(`баланс получателя      ${(Number(toBal.balance.balance) / 1e9).toFixed(6)} SUI`);
  }
}

main().catch((e) => { console.error("ОШИБКА:", e.message); process.exitCode = 1; });
