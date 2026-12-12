import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import vm from "node:vm";
import ts from "typescript";

function compile(relativePath, dependencies) {
  const javascript = ts.transpileModule(readFileSync(new URL(relativePath, import.meta.url), "utf8"), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
  }).outputText;
  const compiled = { exports: {} };
  const wrapper = vm.runInThisContext(`(function(require, module, exports) { ${javascript}\n})`);
  wrapper((name) => {
    assert.ok(name in dependencies, `Unexpected import: ${name}`);
    return dependencies[name];
  }, compiled, compiled.exports);
  return compiled.exports;
}

const data = compile("../lib/puls-data.ts", { react: {} });
function deferred() {
  let resolve;
  const promise = new Promise((done) => { resolve = done; });
  return { promise, resolve };
}

function harness() {
  const hooks = [];
  const effects = [];
  let cursor = 0;
  const stats = deferred();
  const run = deferred();
  const blob = deferred();
  const initialStats = data.BASELINE_MEMORY_EVAL_STATS;
  const evaluation = (id, timestamp) => ({
    ...initialStats.latestAbEval, timestamp,
    evalProof: { ...initialStats.latestAbEval.evalProof, walrusBlobId: id, sha256Hash: "hash" },
  });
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
        if (!(index in hooks)) {
          hooks[index] = true;
          effects.push(callback);
        }
      },
    },
    "react/jsx-runtime": { jsx: (type, props) => ({ type, props }), jsxs: (type, props) => ({ type, props }) },
    "lucide-react": new Proxy({}, { get: (_target, name) => name }),
    "@/lib/puls-data": data,
    "@/components/walrus-crypto": {
      fetchWalrusBlobBytes: () => blob.promise,
      computeSha256Hex: async () => "hash",
      normalizeHexHash: (hash) => hash,
      checkArcRegistryAnchored: async () => ({ status: "anchored", anchored: true }),
      checkArcTransactionConfirmed: async () => ({ status: "confirmed", receiptStatus: "0x1" }),
      isArcProofConfirmed: (matched, registry, transaction) => matched === true && registry?.anchored === true && transaction?.receiptStatus === "0x1",
      shortMiddle: (value) => value,
    },
  };
  const { WalrusMemoryEvalSection } = compile("./WalrusMemoryEvalSection.tsx", dependencies);
  globalThis.window = { setTimeout: () => 1, clearTimeout() {}, setInterval: () => 1, clearInterval() {} };
  globalThis.fetch = (url) => url.endsWith("/run") ? run.promise : stats.promise;
  return {
    stats, run, blob, evaluation,
    render() {
      cursor = 0;
      const tree = WalrusMemoryEvalSection({ initialStats: { ...initialStats, latestAbEval: evaluation("oldblob", 1) } });
      while (effects.length) effects.shift()();
      return tree;
    },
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
  const result = elements(tree, (node) => node.type === "button" && text(node).includes(label))[0];
  assert.ok(result, `Missing button ${label}`);
  return result;
}

const originalFetch = globalThis.fetch;
const originalWindow = globalThis.window;
test.afterEach(() => { globalThis.fetch = originalFetch; globalThis.window = originalWindow; });

test("a stats refresh cannot display an old receipt confirmation under the new blob", async () => {
  const app = harness();
  const oldVerification = button(app.render(), "Verify Eval Receipt").props.onClick();
  app.stats.resolve(Response.json({ latestAbEval: app.evaluation("newblob", 2) }));
  await new Promise(setImmediate);
  app.blob.resolve({ bytes: new ArrayBuffer(1), byteLength: 1 });
  await oldVerification;
  const final = text(app.render());
  assert.match(final, /Blob: newblob/);
  assert.doesNotMatch(final, /HASH MATCH|Arc Testnet confirmed/);
});

test("starting a new run invalidates in-flight confirmation before replacing its receipt", async () => {
  const app = harness();
  const oldVerification = button(app.render(), "Verify Eval Receipt").props.onClick();
  const run = button(app.render(), "Run Live Memory").props.onClick();
  assert.equal(button(app.render(), "Verify Eval Receipt").props.disabled, true);
  app.run.resolve(Response.json({ ok: true, eval: app.evaluation("newblob", 2) }));
  await run;
  app.blob.resolve({ bytes: new ArrayBuffer(1), byteLength: 1 });
  await oldVerification;
  const final = text(app.render());
  assert.match(final, /Blob: newblob/);
  assert.doesNotMatch(final, /HASH MATCH|Arc Testnet confirmed/);
});
