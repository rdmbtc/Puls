import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import vm from "node:vm";
import { createHash } from "node:crypto";
import ts from "typescript";
import { describeReceiptQuestion } from "../lib/receipt-question.ts";

const source = readFileSync(new URL("./MainnetProofJourney.tsx", import.meta.url), "utf8");
const javascript = ts.transpileModule(source, {
  compilerOptions: { module: ts.ModuleKind.CommonJS, jsx: ts.JsxEmit.ReactJSX, target: ts.ScriptTarget.ES2022 },
}).outputText;
const cryptoJavascript = ts.transpileModule(readFileSync(new URL("./walrus-crypto.ts", import.meta.url), "utf8"), {
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
}).outputText;
const cryptoModule = { exports: {} };
vm.runInThisContext(`(function(module, exports) { ${cryptoJavascript}\n})`)(cryptoModule, cryptoModule.exports);
const digest = (bytes) => `0x${createHash("sha256").update(new Uint8Array(bytes)).digest("hex")}`;
const payload = (id) => new TextEncoder().encode(`{"side":"YES","agentKey":"${id}","reasoning":"A real receipt"}`).buffer;
const hashFor = (id) => digest(payload(id));

function deferred() {
  let resolve;
  const promise = new Promise((done) => { resolve = done; });
  return { promise, resolve };
}

function harness(options = {}) {
  const mainHooks = [];
  const childHooks = new Map();
  const effects = [];
  let hooks = mainHooks;
  let cursor = 0;
  let heldHash;
  let heldMutation;
  const fetchedBytes = [];
  const proofs = ["a", "b"].map((id) => ({
    id, blobId: `blob-${id}`, actor: `Agent ${id}`, marketSlug: `market-${id}`,
    sha256Hash: hashFor(id), side: "SEALED", walrusViewUrl: `/blob-${id}`,
    anchorTxHash: `anchor-${id}`,
  }));
  const jsx = (type, props) => ({ type, props: props ?? {} });
  const dependencies = {
    "./MainnetProofJourney.module.css": new Proxy({}, { get: (_target, key) => String(key) }),
    react: {
      useState(initial) {
        const bucket = hooks;
        const index = cursor++;
        if (!(index in bucket)) bucket[index] = initial;
        return [bucket[index], (next) => { bucket[index] = typeof next === "function" ? next(bucket[index]) : next; }];
      },
      useRef(initial) {
        const index = cursor++;
        if (!(index in hooks)) hooks[index] = { current: initial };
        return hooks[index];
      },
      useEffect(callback) {
        const index = cursor++;
        if (!(index in hooks)) { hooks[index] = true; effects.push(callback); }
      },
    },
    "react/jsx-runtime": { jsx, jsxs: jsx, Fragment: "Fragment" },
    "motion/react": { AnimatePresence: "AnimatePresence", MotionConfig: "MotionConfig", motion: new Proxy({}, { get: (_target, name) => `motion.${name}` }) },
    "lucide-react": new Proxy({}, { get: (_target, name) => name }),
    "@/components/SmoothScrollProvider": { useLenisRef: () => null },
    "@/lib/receipt-question": { describeReceiptQuestion },
    "@/lib/puls-data": {
      cleanAgentDisplayName: (name) => name,
      getAgentAvatarSrc: () => undefined,
      getProofArcNetworkLabel: () => "Arc Testnet (5042002)",
      getProofArcTxUrl: (proof) => `https://testnet.arcscan.app/tx/${proof.anchorTxHash}`,
      getProofStorageNetwork: () => "mainnet",
      getProofSuiTxUrl: () => undefined,
      getProofWalrusUrl: (proof) => `/blob/${proof.blobId}`,
    },
    "@/components/walrus-crypto": {
      normalizeHexHash: (hash) => hash || "",
      shortMiddle: (value) => value,
      tamperSingleByte: cryptoModule.exports.tamperSingleByte,
      fetchWalrusBlobBytes: async (blobId) => {
        if (options.error) throw new Error("Walrus unavailable");
        const bytes = payload(blobId.replace("blob-", ""));
        fetchedBytes.push(bytes);
        return { bytes, byteLength: bytes.byteLength };
      },
      computeSha256Hex: async (bytes) => {
        if (heldHash && digest(bytes) === hashFor("a")) return heldHash.promise;
        if (heldMutation && ![hashFor("a"), hashFor("b")].includes(digest(bytes))) return heldMutation.promise;
        return options.mismatch ? `0x${"f".repeat(64)}` : digest(bytes);
      },
    },
  };
  const compiledModule = { exports: {} };
  const wrapper = vm.runInThisContext(`(function(require, module, exports) { ${javascript}\n})`);
  wrapper((name) => {
    assert.ok(name in dependencies, `Unexpected import: ${name}`);
    return dependencies[name];
  }, compiledModule, compiledModule.exports);
  function render() {
    hooks = mainHooks;
    cursor = 0;
    const tree = compiledModule.exports.MainnetProofJourney({ feed: { proofs: options.empty ? [] : proofs, source: "live" } });
    while (effects.length) effects.shift()();
    return tree;
  }
  function renderCopy(tree, label) {
    const child = elements(tree, (node) => typeof node.type === "function" && node.type.name === "CopyValue" && node.props.label === label)[0];
    assert.ok(child, `Missing copy control for ${label}`);
    const key = `${label}:${child.props.value}`;
    if (!childHooks.has(key)) childHooks.set(key, []);
    hooks = childHooks.get(key);
    cursor = 0;
    return child.type(child.props);
  }
  return {
    render, renderCopy, fetchedBytes,
    holdHash() { heldHash = deferred(); return heldHash; },
    holdMutation() { heldMutation = deferred(); return heldMutation; },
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
  if (typeof node === "object" && typeof node.type === "function" && node.type.name === "HashValue") return text(node.type(node.props));
  return typeof node === "object" ? text(node.props?.children) : String(node);
}

function button(tree, label) {
  const result = elements(tree, (node) => node.type === "button" && (text(node) === label || node.props["aria-label"] === label))[0];
  assert.ok(result, `Missing button ${label}`);
  return result;
}

async function check(app, label = "Check integrity") {
  button(app.render(), label).props.onClick();
  await new Promise(setImmediate);
}

test("a late hash result cannot replace the newly selected receipt", async () => {
  const app = harness();
  const oldHash = app.holdHash();
  await check(app);
  assert.match(text(app.render()), /Checking original bytes/);
  button(app.render(), "Next receipt").props.onClick();
  await check(app);
  const second = text(app.render());
  assert.match(second, /Agent b/);
  assert.match(second, /SHA-256 matches/);
  assert.ok(second.includes(hashFor("b").slice(2)));
  oldHash.resolve(hashFor("a"));
  await new Promise(setImmediate);
  assert.match(text(app.render()), /Agent b/);
  assert.ok(text(app.render()).includes(hashFor("b").slice(2)));
  assert.ok(!text(app.render()).includes(hashFor("a").slice(2)));
});

test("different downloaded bytes remain a mismatch after another integrity check", async () => {
  const app = harness({ mismatch: true });
  await check(app);
  assert.match(text(app.render()), /The bytes do not match/);
  assert.doesNotMatch(text(app.render()), /SHA-256 matches/);
  await check(app, "Check integrity again");
  assert.match(text(app.render()), /The bytes do not match/);
  assert.ok(text(app.render()).includes("f".repeat(64)));
});

test("a successful quick hash never claims an Arc confirmation", async () => {
  const app = harness();
  await check(app);
  const result = text(app.render());
  assert.match(result, /SHA-256 matches/);
  assert.match(result, /Arc confirmation is a separate check/);
  assert.match(result, /ArcTestnet \(5042002\)/);
  assert.doesNotMatch(result, /Arc confirmed|Confirmed on chain|Arc Mainnet/);
});

test("changing one byte calculates a different hash without mutating the downloaded receipt, then restores it", async () => {
  const app = harness();
  await check(app);
  const original = new Uint8Array(app.fetchedBytes[0]).slice();
  button(app.render(), "Change one byte").props.onClick();
  await new Promise(setImmediate);
  const altered = text(app.render());
  assert.match(altered, /One byte changed. A different fingerprint/);
  assert.doesNotMatch(altered, /SHA-256 matches/);
  assert.deepEqual(new Uint8Array(app.fetchedBytes[0]), original);
  assert.equal(app.fetchedBytes.length, 1);
  button(app.render(), "Restore original").props.onClick();
  await new Promise(setImmediate);
  assert.match(text(app.render()), /SHA-256 matches/);
  assert.equal(app.fetchedBytes.length, 1);
});

test("a late modified hash cannot replace a newly selected receipt", async () => {
  const app = harness();
  await check(app);
  const mutation = app.holdMutation();
  button(app.render(), "Change one byte").props.onClick();
  await new Promise(setImmediate);
  button(app.render(), "Next receipt").props.onClick();
  await check(app);
  mutation.resolve(`0x${"c".repeat(64)}`);
  await new Promise(setImmediate);
  assert.match(text(app.render()), /Agent b/);
  assert.match(text(app.render()), /SHA-256 matches/);
  assert.doesNotMatch(text(app.render()), /One byte changed/);
});

test("missing receipts and network failures never display successful verification", async () => {
  const empty = harness({ empty: true });
  assert.equal(button(empty.render(), "Check integrity").props.disabled, true);
  const offline = harness({ error: true });
  await check(offline);
  assert.match(text(offline.render()), /Could not complete the check/);
  assert.match(text(offline.render()), /Walrus unavailable/);
  assert.doesNotMatch(text(offline.render()), /SHA-256 matches|Change one byte/);
});

test("clipboard denial supplies an accessible recovery message", async () => {
  const originalNavigator = Object.getOwnPropertyDescriptor(globalThis, "navigator");
  Object.defineProperty(globalThis, "navigator", { configurable: true, value: { clipboard: { writeText: async () => { throw new Error("denied"); } } } });
  try {
    const app = harness();
    const copy = app.renderCopy(app.render(), "Blob ID");
    await button(copy, "Copy Blob ID").props.onClick();
    const result = app.renderCopy(app.render(), "Blob ID");
    const status = elements(result, (node) => node.props.role === "status")[0];
    assert.match(text(status), /Copy unavailable. Select the displayed value to copy it/);
    assert.equal(text(button(result, "Copy Blob ID")), "Copy");
  } finally {
    if (originalNavigator) Object.defineProperty(globalThis, "navigator", originalNavigator);
    else delete globalThis.navigator;
  }
});

test("receipt questions separate UTC snapshots with sub-millisecond precision", () => {
  const result = describeReceiptQuestion(
    "Will BTC close above $40,000 at 2026-12-14T01:47:37.123456789Z? Resolve from the first price after the deadline.",
  );

  assert.equal(result.title, "Will BTC close above $40,000?");
  assert.deepEqual(result.snapshot, {
    dateTime: "2026-12-14T01:47:37.123456789Z",
    label: "Dec 14, 2026 · 01:47:37 UTC",
  });
  assert.equal(result.rule, "Resolve from the first price after the deadline.");
});

test("an invalid snapshot date keeps the source question intact", () => {
  const question =
    "Will BTC close above $40,000 at 2026-02-30T01:47:37.000Z? Resolve from the first price after the deadline.";

  assert.deepEqual(describeReceiptQuestion(question), { title: question });
});
