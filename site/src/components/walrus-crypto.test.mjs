import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { webcrypto } from "node:crypto";
import test from "node:test";
import ts from "typescript";

const source = readFileSync(new URL("./walrus-crypto.ts", import.meta.url), "utf8");
const javascript = ts.transpileModule(source, {
  compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022 },
}).outputText;
const { checkArcRegistryAnchored, checkArcTransactionConfirmed, computeSha256Hex, isArcProofConfirmed, tamperSingleByte } =
  await import(`data:text/javascript;base64,${Buffer.from(javascript).toString("base64")}`);

const transactionHash = `0x${"a".repeat(64)}`;
const registryAddress = "0x50cbe4a7803797fec7e6a3542f38de2ed5bb81f6";
const anchored = { status: "anchored", anchored: true };
const confirmed = { status: "confirmed", receiptStatus: "0x1" };
const successReceipt = { status: "0x1", transactionHash, to: registryAddress };
globalThis.window = { setTimeout, clearTimeout, crypto: webcrypto };

function mockRpc(receipt, options = {}) {
  globalThis.fetch = async (_url, request) => {
    const { method } = JSON.parse(request.body);
    if (options.throw) throw new Error("RPC offline");
    if (options.httpError) return new Response("offline", { status: 503 });
    if (method === "eth_chainId") return Response.json({ result: options.chainId ?? `0x${(5042).toString(16)}` });
    if (method === "eth_getTransactionReceipt") return Response.json(options.rpcError ? { error: { message: "upstream unavailable" } } : { result: receipt });
    throw new Error(`Unexpected RPC method ${method}`);
  };
}

test("Arc confirmation requires hash match, registry match, and a successful transaction", () => {
  assert.equal(isArcProofConfirmed(true, anchored, confirmed), true);
  assert.equal(isArcProofConfirmed(false, anchored, confirmed), false);
  assert.equal(isArcProofConfirmed(true, { status: "unavailable", anchored: null }, confirmed), false);
  assert.equal(isArcProofConfirmed(true, { status: "not_anchored", anchored: false }, confirmed), false);
  for (const status of ["pending", "failed", "unavailable"]) {
    assert.equal(isArcProofConfirmed(true, anchored, { status }), false);
  }
  assert.equal(isArcProofConfirmed(true, anchored, { status: "confirmed" }), false);
});

test("Arc receipt accepts exact successful status for the recorded registry transaction", async () => {
  mockRpc(successReceipt);
  assert.deepEqual(await checkArcTransactionConfirmed(transactionHash), {
    status: "confirmed", transactionHash, receiptStatus: "0x1",
  });
});

test("reverted, pending, malformed, mismatched, and missing receipts never confirm", async () => {
  for (const [receipt, expected] of [
    [{ ...successReceipt, status: "0x0" }, "failed"],
    [null, "pending"],
    [{ ...successReceipt, status: "0x01" }, "unavailable"],
    [{ ...successReceipt, status: undefined }, "unavailable"],
    [{ ...successReceipt, transactionHash: `0x${"b".repeat(64)}` }, "unavailable"],
    [{ ...successReceipt, to: `0x${"b".repeat(40)}` }, "unavailable"],
    ["0x1", "unavailable"],
  ]) {
    mockRpc(receipt);
    const result = await checkArcTransactionConfirmed(transactionHash);
    assert.equal(result.status, expected);
    assert.equal(isArcProofConfirmed(true, anchored, result), false);
  }
  assert.equal((await checkArcTransactionConfirmed(null)).status, "unavailable");
});

test("network errors, RPC errors, and an Arc Testnet proxy cannot confirm Mainnet records", async () => {
  for (const options of [{ throw: true }, { httpError: true }, { rpcError: true }, { chainId: `0x${(5042002).toString(16)}` }]) {
    mockRpc(successReceipt, options);
    const result = await checkArcTransactionConfirmed(transactionHash);
    assert.equal(result.status, "unavailable");
    assert.equal(isArcProofConfirmed(true, anchored, result), false);
  }
});

test("registry lookup accepts only a valid ABI boolean and RPC errors stay unavailable", async () => {
  for (const [result, expected] of [
    [`0x${"0".repeat(63)}1`, "anchored"],
    [`0x${"0".repeat(64)}`, "not_anchored"],
    ["0x1", "unavailable"],
    [`0x${"0".repeat(63)}2`, "unavailable"],
    ["0x", "unavailable"],
  ]) {
    globalThis.fetch = async (_url, request) => Response.json({ result: JSON.parse(request.body).method === "eth_chainId" ? "0x13b2" : result });
    assert.equal((await checkArcRegistryAnchored("1", `0x${"c".repeat(64)}`)).status, expected);
  }
  globalThis.fetch = async () => Response.json({ error: { message: "offline" } });
  assert.equal((await checkArcRegistryAnchored("1", `0x${"c".repeat(64)}`)).status, "unavailable");
});

test("tamper and restore keep local hash comparison independent of unavailable Arc RPC", async () => {
  const original = new TextEncoder().encode('{"side":"YES","reasoning":"test receipt"}').buffer;
  const expected = await computeSha256Hex(original);
  const tampered = tamperSingleByte(original);
  assert.notEqual(await computeSha256Hex(tampered.tamperedBytes), expected);
  assert.equal(await computeSha256Hex(original), expected);
  assert.equal(isArcProofConfirmed(true, { status: "unavailable", anchored: null }, { status: "unavailable" }), false);
});


test("historical Arc checks require an explicit matching chain and endpoint", async () => {
  const calls = [];
  globalThis.fetch = async (url, request) => {
    calls.push(url);
    const { method } = JSON.parse(request.body);
    return Response.json({ result: method === "eth_chainId" ? `0x${(5042002).toString(16)}` : successReceipt });
  };
  const result = await checkArcTransactionConfirmed(transactionHash, registryAddress, { chainId: 5042002, rpcUrl: "https://example.com/testnet" });
  assert.equal(result.status, "confirmed");
  assert.deepEqual(calls, ["https://example.com/testnet", "https://example.com/testnet"]);
});

test("registry lookup checks chain identity before querying the contract", async () => {
  const methods = [];
  globalThis.fetch = async (_url, request) => {
    methods.push(JSON.parse(request.body).method);
    return Response.json({ result: `0x${(5042002).toString(16)}` });
  };
  assert.equal((await checkArcRegistryAnchored("1", `0x${"c".repeat(64)}`)).status, "unavailable");
  assert.deepEqual(methods, ["eth_chainId"]);
});
