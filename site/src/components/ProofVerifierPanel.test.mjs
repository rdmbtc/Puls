import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import vm from "node:vm";
import ts from "typescript";

const source = readFileSync(new URL("./ProofVerifierPanel.tsx", import.meta.url), "utf8");
const javascript = ts.transpileModule(source, {
  compilerOptions: { module: ts.ModuleKind.CommonJS, jsx: ts.JsxEmit.ReactJSX, target: ts.ScriptTarget.ES2022 },
}).outputText;

function deferred() {
  let resolve;
  let reject;
  const promise = new Promise((done, fail) => { resolve = done; reject = fail; });
  return { promise, resolve, reject };
}

function harness(options = {}) {
  const hooks = [];
  let cursor = 0;
  let pendingRestore;
  let pendingFetch;
  const arcCalls = [];
  const effects = [];
  const network = options.network ?? "mainnet";
  const testnet = network === "testnet";
  const anchored = { status: "anchored", anchored: true, rpcLatencyMs: 1 };
  const unavailable = { status: "unavailable", anchored: null, rpcLatencyMs: 1 };
  const proofs = ["a", "b"].map((id) => ({
    id, blobId: `blob-${id}`, actor: `Agent ${id}`, marketId: id, marketSlug: id,
    sha256Hash: `hash-${id}`, side: "YES", amountUsdc: "1", timestamp: id,
    txHash: "", anchorTxHash: options.missingTx ? null : `anchor-${id}`, walrusViewUrl: `/blob-${id}`,
  }));
  const jsx = (type, props) => ({ type, props: props ?? {} });
  const dependencies = {
    react: {
      useState(initial) {
        const index = cursor++;
        if (!(index in hooks)) hooks[index] = initial;
        return [hooks[index], (next) => { hooks[index] = typeof next === "function" ? next(hooks[index]) : next; }];
      },
      useRef(initial) {
        const index = cursor++;
        if (!(index in hooks)) hooks[index] = { current: initial };
        return hooks[index];
      },
      useCallback: (callback) => callback,
      useEffect(callback) {
        const index = cursor++;
        if (!(index in hooks)) { hooks[index] = true; effects.push(callback); }
      },
    },
    "react/jsx-runtime": { jsx, jsxs: jsx },
    "lucide-react": new Proxy({}, { get: (_target, name) => name }),
    "@/components/DemoVideoModal": { DemoVideoModal: "DemoVideoModal" },
    "@/lib/puls-data": {
      cleanAgentDisplayName: (name) => name,
      getAgentAvatarSrc: () => undefined,
      getProofArcNetwork: () => options.unknownNetwork ? undefined : network,
      getProofArcNetworkLabel: () => testnet ? "Arc Testnet (5042002)" : "Arc Mainnet (5042)",
      getProofArcTxUrl: () => undefined,
      getProofArcVerificationContext: () => options.unknownNetwork ? undefined : ({ chainId: testnet ? 5042002 : 5042, rpcUrl: "https://example.com", registryAddress: "registry" }),
      getProofNetworkLabel: () => "Sui Mainnet + Walrus Mainnet",
      getProofStorageNetwork: () => "mainnet",
      getProofSuiTxUrl: () => undefined,
      getProofWalrusUrl: (proof) => `/blob/${proof.blobId}`,
      PULS_WALRUS_REGISTRY_ADDRESS: "registry",
    },
    "@/components/walrus-crypto": {
      normalizeHexHash: (hash) => hash,
      shortMiddle: (value) => value,
      fetchWalrusBlobBytes: async (blobId) => {
        if (pendingFetch && blobId === "blob-a") return pendingFetch.promise;
        return { bytes: blobId, byteLength: 6 };
      },
      computeSha256Hex: async (bytes) => bytes.replace("blob-", "hash-"),
      decodeBlobPayload: (bytes) => ({ prettyJson: bytes, parsed: null }),
      tamperSingleByte: () => ({ tamperedBytes: "tampered", byteOffset: 0, originalChar: "a", tamperedChar: "b" }),
      checkArcRegistryAnchored: async (marketId, hash, registry, context) => {
        arcCalls.push({ marketId, registry, context });
        if (pendingRestore && hash === "hash-a") return pendingRestore.promise;
        if (marketId === "b") return unavailable;
        return hash === "tampered" || options.notAnchored ? { status: "not_anchored", anchored: false } : anchored;
      },
      checkArcTransactionConfirmed: async (transactionHash) => {
        if (!transactionHash) return { status: "not_recorded", error: "No Arc anchor transaction recorded" };
        if (options.transactionRpcUnavailable) return { status: "unavailable", error: "Arc receipt RPC unavailable" };
        return { status: "confirmed", receiptStatus: "0x1" };
      },
      isArcProofConfirmed: (matched, registry, transaction) => matched === true && registry?.anchored === true && transaction?.receiptStatus === "0x1",
    },
  };
  const compiledModule = { exports: {} };
  const wrapper = vm.runInThisContext(`(function(require, module, exports) { ${javascript}\n})`);
  wrapper((name) => {
    assert.ok(name in dependencies, `Unexpected import: ${name}`);
    return dependencies[name];
  }, compiledModule, compiledModule.exports);
  const render = () => {
    cursor = 0;
    globalThis.window = { location: { href: `https://example.com/?proof=${options.linkedBlob ?? "blob-a"}#proofs` }, addEventListener() {}, removeEventListener() {} };
    const tree = compiledModule.exports.ProofVerifierPanel({ network, initialFeed: { proofs, totalProofs: 2, registryAddress: "registry" } });
    while (effects.length) effects.shift()();
    return tree;
  };
  return {
    render, arcCalls,
    holdRestore() { pendingRestore = deferred(); return pendingRestore; },
    holdFetch() { pendingFetch = deferred(); return pendingFetch; },
  };
}

function elements(node, predicate) {
  if (Array.isArray(node)) return node.flatMap((item) => elements(item, predicate));
  if (!node || typeof node !== "object") return [];
  return [...(predicate(node) ? [node] : []), ...elements(node.props?.children, predicate)];
}

function text(node) {
  if (Array.isArray(node)) return node.map(text).join("");
  if (node === null || node === undefined || typeof node === "boolean") return "";
  return typeof node === "object" ? text(node.props?.children) : String(node);
}

function button(tree, label) {
  const result = elements(tree, (node) => node.type === "button" && text(node) === label)[0];
  assert.ok(result, `Missing button ${label}`);
  return result;
}

async function verifyRow(app, index) {
  const row = elements(app.render(), (node) => node.type === "tr")[index + 1];
  const pending = button(row, "Verify").props.onClick({ stopPropagation() {} });
  await pending;
  // Row event handlers intentionally return void. Flush their asynchronous work.
  await new Promise(setImmediate);
}

test("a late restore for receipt A cannot confirm or overwrite receipt B", async () => {
  const app = harness();
  await verifyRow(app, 0);
  await button(app.render(), "Simulate 1-Byte Tamper").props.onClick();
  await new Promise(setImmediate);
  const restore = app.holdRestore();
  button(app.render(), "Restore Original Bytes").props.onClick();
  await new Promise(setImmediate);
  await verifyRow(app, 1);
  assert.match(text(app.render()), /HASH MATCH/);
  assert.doesNotMatch(text(app.render()), /Arc confirmed/);
  restore.resolve({ status: "anchored", anchored: true, rpcLatencyMs: 1 });
  await new Promise(setImmediate);
  const final = text(app.render());
  assert.match(final, /hash-b/);
  assert.doesNotMatch(final, /hash-a|Arc confirmed/);
  assert.match(final, /Not confirmed · Arc RPC unavailable/);
  assert.doesNotMatch(final, /isAnchored\(\)/);
});

test("a stale verification failure cannot clear the newer receipt result", async () => {
  const app = harness();
  const oldFetch = app.holdFetch();
  await verifyRow(app, 0);
  await verifyRow(app, 1);
  oldFetch.reject(new Error("old A fetch failed"));
  await new Promise(setImmediate);
  const final = text(app.render());
  assert.match(final, /HASH MATCH/);
  assert.match(final, /hash-b/);
  assert.doesNotMatch(final, /old A fetch failed/);
});


test("verification passes the receipt chain to Arc checks", async () => {
  const app = harness();
  await verifyRow(app, 0);
  assert.match(text(app.render()), /Mainnet verification/);
  assert.equal(app.arcCalls[0].context.chainId, 5042);
  assert.equal(app.arcCalls[0].registry, "registry");
});

test("testnet proof selection, demo and shared link keep the testnet network", async (t) => {
  const app = harness({ network: "testnet" });
  const tree = app.render();
  assert.match(text(tree), /Testnet verification/);
  assert.match(text(tree), /Arc Testnet \(5042002\)/);
  assert.doesNotMatch(text(tree), /Mainnet receipts|Mainnet factory|Inspect Mainnet Factory|Mainnet verification/);
  assert.equal(elements(tree, (node) => node.type === "DemoVideoModal")[0].props.network, "testnet");
  button(tree, "Verify latest proof").props.onClick();
  await new Promise(setImmediate);
  assert.equal(app.arcCalls[0].context.chainId, 5042002);
  let link;
  const originalNavigator = Object.getOwnPropertyDescriptor(globalThis, "navigator");
  Object.defineProperty(globalThis, "navigator", {
    configurable: true, value: { clipboard: { writeText: (url) => { link = new URL(url); } } },
  });
  t.after(() => {
    if (originalNavigator) Object.defineProperty(globalThis, "navigator", originalNavigator);
    else delete globalThis.navigator;
  });
  button(app.render(), "Copy proof link").props.onClick();
  assert.equal(link.searchParams.get("network"), "testnet");
  assert.equal(link.searchParams.get("proof"), "blob-a");
});

test("unavailable Walrus bytes leave no verification result", async () => {
  const app = harness();
  const fetch = app.holdFetch();
  await verifyRow(app, 0);
  fetch.reject(new Error("Walrus offline"));
  await new Promise(setImmediate);
  const result = text(app.render());
  assert.match(result, /Walrus offline/);
  assert.doesNotMatch(result, /HASH MATCH|isAnchored\(\)|Confirmed on chain/);
  assert.equal(app.arcCalls.length, 0);
});

test("missing Arc network keeps a local hash match independent and unconfirmed", async () => {
  const app = harness({ unknownNetwork: true });
  await verifyRow(app, 0);
  const result = text(app.render());
  assert.match(result, /HASH MATCH/);
  assert.match(result, /Network or registry missing/);
  assert.match(result, /Not confirmed · Arc network or registry not recorded/);
  assert.doesNotMatch(result, /Arc confirmed|Confirmed on chain|RPC unavailable/);
  assert.equal(app.arcCalls.length, 0);
});

test("an anchor found without a recorded transaction is distinct from an RPC outage", async () => {
  const app = harness({ missingTx: true });
  await verifyRow(app, 0);
  const result = text(app.render());
  assert.match(result, /SHA-256 matches/);
  assert.match(result, /Anchor found · tx not recorded/);
  assert.match(result, /Not confirmed · anchor transaction not recorded in the feed/);
  assert.doesNotMatch(result, /RPC unavailable|Arc confirmed|Confirmed on chain/);
});

test("a missing transaction does not imply that an unanchored hash was found", async () => {
  const app = harness({ missingTx: true, notAnchored: true });
  await verifyRow(app, 0);
  const result = text(app.render());
  assert.match(result, /SHA-256 matches/);
  assert.match(result, /Not confirmed/);
  assert.doesNotMatch(result, /Anchor found|RPC unavailable|Arc confirmed|Confirmed on chain/);
});

test("a receipt RPC failure stays unavailable even when the registry anchor exists", async () => {
  const app = harness({ transactionRpcUnavailable: true });
  await verifyRow(app, 0);
  const result = text(app.render());
  assert.match(result, /SHA-256 matches/);
  assert.match(result, /RPC unavailable/);
  assert.doesNotMatch(result, /isAnchored\(\) = false/);
  assert.doesNotMatch(result, /Anchor found|Arc confirmed|Confirmed on chain/);
});

test("a shared receipt absent from the current feed is reported explicitly", () => {
  const app = harness({ linkedBlob: "expired" });
  app.render();
  assert.match(text(app.render()), /shared receipt is no longer in the recent feed/);
});

test("completed stages remain separate while the Arc check is pending", async () => {
  const app = harness();
  const chain = app.holdRestore();
  await verifyRow(app, 0);
  const during = text(app.render());
  assert.match(during, /6 bytes read/);
  assert.match(during, /SHA-256 matches/);
  assert.match(during, /Checking chain/);
  assert.doesNotMatch(during, /Confirmed on chain|Arc confirmed/);
  chain.resolve({ status: "anchored", anchored: true, rpcLatencyMs: 1 });
  await new Promise(setImmediate);
  assert.match(text(app.render()), /Confirmed on chain/);
});

test("selecting an unchecked receipt clears the visible success stages", async () => {
  const app = harness();
  await verifyRow(app, 0);
  assert.match(text(app.render()), /Confirmed on chain/);
  const otherRow = elements(app.render(), (node) => node.type === "tr")[2];
  otherRow.props.onClick();
  const selected = text(app.render());
  assert.match(selected, /Ready to read/);
  assert.match(selected, /Not checked/);
  assert.doesNotMatch(selected, /Confirmed on chain|SHA-256 matches|6 bytes read/);
});
