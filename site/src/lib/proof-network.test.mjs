import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import test from "node:test";
import ts from "typescript";

function loadTypescript(relativePath, dependencies = {}) {
  const source = readFileSync(new URL(relativePath, import.meta.url), "utf8");
  const javascript = ts.transpileModule(source, {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText;
  const compiled = { exports: {} };
  const require = (name) => {
    if (!(name in dependencies)) throw new Error(`Unexpected dependency ${name}`);
    return dependencies[name];
  };
  new Function("require", "module", "exports", javascript)(require, compiled, compiled.exports);
  return compiled.exports;
}

const data = loadTypescript("./puls-data.ts", { react: {} });
const originalFetch = globalThis.fetch;
test.afterEach(() => { globalThis.fetch = originalFetch; });

test("historical receipts keep both testnet networks and explorer URLs", () => {
  for (const proof of data.BASELINE_PROOFS) {
    assert.equal(data.getProofStorageNetwork(proof), "testnet");
    assert.equal(data.getProofNetworkLabel(proof), "Sui Testnet + Walrus Testnet");
    assert.match(data.getProofWalrusUrl(proof), /^https:\/\/aggregator\.walrus-testnet\./);
    assert.equal(data.getProofSuiTxUrl(proof), `https://suiscan.xyz/testnet/tx/${proof.suiTxDigest}`);
  }
});

test("current mainnet metadata is independent for Sui and Walrus", () => {
  const record = { blobId: "sampleblob", suiTxDigest: "digest", suiNetwork: "mainnet", walrusNetwork: "mainnet" };
  assert.equal(data.getProofNetworkLabel(record), "Sui Mainnet + Walrus Mainnet");
  assert.equal(data.getProofSuiTxUrl(record), "https://suiscan.xyz/mainnet/tx/digest");
  assert.equal(data.getProofWalrusUrl(record), "https://aggregator.walrus-mainnet.walrus.space/v1/blobs/sampleblob");
  const mixed = { ...record, walrusViewUrl: "https://aggregator.walrus-testnet.walrus.space/v1/blobs/sampleblob" };
  assert.equal(data.getProofNetworkLabel(mixed), "Sui Mainnet + Walrus Testnet");
});

test("Walrus mainnet URL never establishes the Sui network", () => {
  const record = { blobId: "sampleblob", suiTxDigest: "digest", walrusViewUrl: "https://aggregator.walrus-mainnet.walrus.space/v1/blobs/sampleblob" };
  assert.equal(data.getProofSuiTxUrl(record), undefined);
  assert.equal(data.getProofNetworkLabel(record), "Sui network not recorded + Walrus Mainnet");
  assert.equal(data.getProofSuiTxUrl({ ...record, suiscanTxUrl: "https://suiscan.xyz/mainnet/tx/other" }), undefined);
  assert.equal(data.getProofSuiTxUrl({ ...record, suiscanTxUrl: "https://suiscan.xyz/testnet/tx/digest" }), "https://suiscan.xyz/testnet/tx/digest");
  assert.equal(data.getProofStorageNetwork({ blobId: "sampleblob" }), undefined);
  assert.equal(data.getProofWalrusUrl({ blobId: "sampleblob" }), "/api/walrus/blob/sampleblob");
});

const { GET } = loadTypescript("../app/api/walrus/blob/[blobId]/route.ts", {
  "next/server": { NextResponse: Response },
});

test("Next blob proxy honors explicit networks and retains unknown historical fallback", async () => {
  const requests = [];
  globalThis.fetch = async (url) => {
    requests.push(url);
    return new Response("bytes", { status: url.includes("testnet") ? 200 : 404 });
  };
  const context = { params: Promise.resolve({ blobId: "sampleblob" }) };
  const explicit = await GET(new Request("https://example.com/api/walrus/blob/sampleblob?network=testnet"), context);
  assert.equal(explicit.status, 200);
  assert.equal(explicit.headers.get("x-walrus-network"), "testnet");
  assert.equal(requests.length, 1);
  assert.match(requests[0], /walrus-testnet/);
  requests.length = 0;
  const unknown = await GET(new Request("https://example.com/api/walrus/blob/sampleblob"), context);
  assert.equal(unknown.status, 200);
  assert.equal(unknown.headers.get("x-walrus-network"), "testnet");
  assert.equal(requests.length, 3);
  requests.length = 0;
  const invalid = await GET(new Request("https://example.com/api/walrus/blob/sampleblob?network=wrong"), context);
  assert.equal(invalid.status, 400);
  assert.equal(requests.length, 0);
});

const require = createRequire(import.meta.url);
const vercelProxy = require("../../../api/walrus/blob/[blobId].js");

test("Flutter blob proxy selects mainnet or historical testnet explicitly", async () => {
  for (const network of ["mainnet", "testnet"]) {
    const requests = [];
    globalThis.fetch = async (url) => { requests.push(url); return new Response("bytes"); };
    const headers = {};
    const response = { setHeader(key, value) { headers[key] = value; }, end(body) { this.body = body; } };
    await vercelProxy({ method: "GET", query: { blobId: "sampleblob", network } }, response);
    assert.equal(response.statusCode, 200);
    assert.equal(headers["X-Walrus-Network"], network);
    assert.match(requests[0], new RegExp(`walrus-${network}`));
    assert.equal(requests.length, 1);
  }
});
