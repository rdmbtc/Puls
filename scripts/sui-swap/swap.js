#!/usr/bin/env node
/**
 * Свап SUI → WAL на mainnet через агрегатор Cetus.
 *
 *   node swap.js quote  0.5     — только котировка, ничего не тратит
 *   node swap.js swap   0.5     — реальный свап 0.5 SUI в WAL
 *   node swap.js swap   0.5 --slippage 1.5
 *
 * Ключ берётся из /opt/puls-backend/.env (MORSE_PRIVATE_KEY), адрес — из того же файла.
 */
const fs = require("fs");
const path = require("path");
const { Transaction } = require("@mysten/sui/transactions");
const { SuiGrpcClient } = require("@mysten/sui/grpc");
const { Ed25519Keypair } = require("@mysten/sui/keypairs/ed25519");
const { AggregatorClient, Env } = require("@cetusprotocol/aggregator-sdk");

const SUI = "0x0000000000000000000000000000000000000000000000000000000000000002::sui::SUI";
const WAL = "0x356a26eb9e012a68958082340d4c4116e7f55615cf27affcff209cf0ae544f59::wal::WAL";
const RPC = "https://fullnode.mainnet.sui.io:443";
const ENV_FILE = "/opt/puls-backend/.env";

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

/** Приватный ключ в формате suiprivkey1… → Ed25519Keypair (формат bech32, как у Sui CLI). */
function keypairFromBech32(s) {
  const CHARSET = "qpzry9x8gf2tvdw0s3jn54khce6mua7l";
  const data = s.slice("suiprivkey1".length);
  const bytes = [];
  for (const ch of data) {
    const v = CHARSET.indexOf(ch);
    if (v < 0) continue;
    bytes.push(v);
  }
  // отбрасываем 6 символов контрольной суммы, распаковываем 5→8 бит
  const payload = bytes.slice(0, -6);
  let acc = 0, bits = 0;
  const out = [];
  for (const v of payload) {
    acc = (acc << 5) | v;
    bits += 5;
    while (bits >= 8) {
      bits -= 8;
      out.push((acc >> bits) & 0xff);
    }
  }
  const flag = out[0];
  const priv = Uint8Array.from(out.slice(1, 33));
  if (flag !== 0) throw new Error(`неподдерживаемый флаг ключа: ${flag}`);
  return Ed25519Keypair.fromSecretKey(priv);
}

async function main() {
  const mode = process.argv[2] || "quote";
  const amountSui = Number(process.argv[3] || "0.5");
  const slipIdx = process.argv.indexOf("--slippage");
  const slippage = slipIdx > 0 ? Number(process.argv[slipIdx + 1]) : 1.0;

  const env = readEnv(ENV_FILE);
  const kp = keypairFromBech32(env.MORSE_PRIVATE_KEY);
  const address = kp.toSuiAddress();
  const GAS_RESERVE = 50_000_000n; // 0.05 SUI на газ, не трогаем
  let amountMist = BigInt(Math.round(amountSui * 1e9));

  const client = new SuiGrpcClient({ network: "mainnet", baseUrl: RPC });
  const agg = new AggregatorClient({ client, signer: address, env: Env.Mainnet });

  // Баланс
  const bal = await client.getBalance({ owner: address, coinType: SUI });
  const suiMist = BigInt(bal.balance.balance || "0");
  const suiBal = Number(suiMist) / 1e9;
  const walBalRes = await client.getBalance({ owner: address, coinType: WAL });
  const walBal = Number(walBalRes.balance.balance || "0") / 1e9;
  console.log(`адрес   ${address}`);
  console.log(`баланс  ${suiBal.toFixed(4)} SUI · ${walBal.toFixed(4)} WAL`);

  if (mode !== "build" && suiMist > GAS_RESERVE && amountMist > suiMist - GAS_RESERVE) {
    amountMist = suiMist - GAS_RESERVE;
    console.log(`сумма уменьшена до ${Number(amountMist) / 1e9} SUI — резерв 0.05 SUI на газ`);
  }

  if (mode !== "build" && suiMist < amountMist) {
    console.log(`\nНЕДОСТАТОЧНО: нужно ${amountSui} SUI, есть ${suiBal.toFixed(4)}`);
    process.exit(2);
  }

  const router = await agg.findRouters({
    from: SUI, target: WAL, amount: amountMist, byAmountIn: true, depth: 3,
  });
  if (!router) {
    console.log("агрегатор не нашёл маршрут");
    process.exit(3);
  }
  const out = Number(router.amountOut) / 1e9;
  const price = amountSui / out;
  console.log(`\nмаршрут ${router.paths?.length || 1} путей`);
  console.log(`  ${amountSui} SUI → ${out.toFixed(4)} WAL`);
  console.log(`  цена ${price.toFixed(6)} SUI/WAL · слippage ${slippage}%`);

  if (mode === "quote") {
    console.log("\n(котировка, транзакция не отправлялась)");
    return;
  }

  const txb = new Transaction();
  txb.setSender(address);
  const [coin] = txb.splitCoins(txb.gas, [amountMist]);
  const outCoin = await agg.routerSwap({
    router, inputCoin: coin, slippage: slippage / 100, txb,
  });
  txb.transferObjects([outCoin], address);

  if (mode === "build") {
    const kind = await agg.buildTransactionKind(txb, address);
    console.log(`\nтранзакция собрана: ${kind.length} байт, ${txb.getData().commands.length} команд`);
    console.log("(build, ничего не отправлено)");
    return;
  }

  // Сначала симуляция — деньги не тратятся, видно, пройдёт ли
  const sim = await client.simulateTransaction({ transaction: txb, include: { effects: true } });
  const simStatus = sim.$kind === "Transaction" ? sim.Transaction?.status?.success
    : sim.FailedTransaction?.status?.success;
  if (!simStatus) {
    console.log("\nСИМУЛЯЦИЯ УПАЛА:");
    console.log(JSON.stringify(sim.FailedTransaction?.status?.error || sim, null, 1).slice(0, 600));
    process.exit(4);
  }
  console.log("\nсимуляция прошла");

  const res = await agg.sendTransaction(txb, kp);
  const digest = res.Transaction?.digest || res.FailedTransaction?.digest;
  console.log(`\nОТПРАВЛЕНО tx ${digest}`);
  console.log(`  https://suiscan.xyz/mainnet/tx/${digest}`);

  await new Promise((r) => setTimeout(r, 4000));
  const after = await client.getBalance({ owner: address, coinType: WAL });
  console.log(`  WAL теперь: ${(Number(after.balance.balance || "0") / 1e9).toFixed(4)}`);
}

main().catch((e) => {
  console.error("ОШИБКА:", e.message || e);
  process.exit(1);
});
