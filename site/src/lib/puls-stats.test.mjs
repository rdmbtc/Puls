import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import ts from "typescript";

const source = readFileSync(new URL("./puls-data.ts", import.meta.url), "utf8");
const compiled = ts.transpileModule(source, {
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
}).outputText;
const instantiate = new Function("require", "exports", "fetch", compiled);

function mockStatsApi(payload, status = 200) {
  const exports = {};
  instantiate(() => ({}), exports, async (url) => {
    assert.match(url, /\/api\/stats$/);
    return Response.json(payload, { status });
  });
  return exports;
}

test("protocol activity keeps reported zeros and excludes seed trades", async () => {
  const { fetchPulsStats, formatPulsStatsUpdatedAt } = mockStatsApi({
    trades: 100,
    volumeUsdc: 79.92,
    totalTradesOnChain: 102,
    totalVolumeUsdc: 81.92,
    agentTrades: 100,
    humanTrades: 0,
    marketsDeployed: 0,
    marketsResolved: 0,
    users: 0,
    agents: 6,
    nanopayments: { count: 0, volumeUsdc: 0 },
    updatedAt: "2026-12-13T10:05:39.614786750+00:00",
  });
  const stats = await fetchPulsStats();
  assert.equal(stats.source, "live");
  assert.equal(stats.totalTrades, 100);
  assert.equal(stats.totalVolumeUsdc, 79.92);
  assert.equal(stats.agentTrades, 100);
  assert.equal(stats.humanTrades, 0);
  assert.equal(stats.marketsLive, 0);
  assert.equal(stats.marketsResolved, 0);
  assert.equal(stats.usersOnboarded, 0);
  assert.equal(stats.nanopaymentsCount, 0);
  assert.equal(stats.nanopaymentsVolumeUsdc, 0);
  assert.equal(stats.updatedAt, "2026-12-13T10:05:39.614786750+00:00");
  assert.equal(
    formatPulsStatsUpdatedAt(stats.updatedAt),
    "Updated Dec 13, 2026, 10:05 AM UTC",
  );
});

test("partial live activity keeps missing values distinct from zero", async () => {
  const { fetchPulsStats } = mockStatsApi({
    totalTrades: "12",
    humanTrades: null,
    agents: false,
    nanopaymentsCount: "",
    x402Count: "0",
  });
  const stats = await fetchPulsStats();
  assert.equal(stats.source, "live");
  assert.equal(stats.totalTrades, 12);
  assert.equal(stats.nanopaymentsCount, 0);
  assert.equal(stats.humanTrades, undefined);
  assert.equal(stats.agentsCount, undefined);
  assert.equal(stats.marketsLive, undefined);
  assert.equal(stats.totalVolumeUsdc, undefined);
});

test("an empty or failed response uses the explicitly historical snapshot", async () => {
  for (const [payload, status] of [[{}, 200], [null, 200], [{ trades: 0 }, 503]]) {
    const { fetchPulsStats, BASELINE_STATS } = mockStatsApi(payload, status);
    assert.deepEqual(await fetchPulsStats(), BASELINE_STATS);
    assert.equal(BASELINE_STATS.source, "baseline");
  }
});

test("networked stats keep testnet agents and mainnet activity independent, including zero", async () => {
  const { fetchPulsStats } = mockStatsApi({
    agents: 8,
    marketsDeployed: 900,
    totalProofs: 800,
    nanopayments: { count: 700 },
    networks: {
      testnet: { arcChainId: 5042002, agents: 0, pariMarkets: 10 },
      mainnet: { arcChainId: 5042, agents: 11, pariMarkets: 1, walrusProofs: 2, nanopayments: { count: 3 } },
    },
  });
  const stats = await fetchPulsStats();
  assert.equal(stats.testnetAgentsCount, 0);
  assert.equal(stats.mainnetPariMarketsCount, 1);
  assert.equal(stats.mainnetWalrusProofsCount, 2);
  assert.equal(stats.mainnetX402Count, 3);
});

test("missing or conflicting chain data cannot promote legacy activity to live counts", async () => {
  for (const networks of [undefined, {
    testnet: { arcChainId: 5042, agents: 7 },
    mainnet: { arcChainId: 5042002, pariMarkets: 2, walrusProofs: 9, nanopayments: { count: 8 } },
  }]) {
    const { fetchPulsStats } = mockStatsApi({ agents: 8, marketsDeployed: 5, totalProofs: 10, networks });
    const stats = await fetchPulsStats();
    assert.equal(stats.testnetAgentsCount, undefined);
    assert.equal(stats.mainnetPariMarketsCount, undefined);
    assert.equal(stats.mainnetWalrusProofsCount, undefined);
    assert.equal(stats.mainnetX402Count, undefined);
  }
});

test("roster drops off-network agents and clears on zero or failed requests", async () => {
  const arc = { network: "testnet", arcChainId: 5042002 };
  const agents = [{ ...arc, key: "atlas" }, { ...arc, key: "vega", arcChainId: 5042 }];
  const responses = [
    Response.json({ ...arc, enabled: true, count: 2, agents }),
    Response.json({ ...arc, enabled: false, count: 0, agents }),
    Response.json({ ...arc, network: "mainnet", enabled: true, count: 1, agents }),
    new Response("unavailable", { status: 503 }),
  ];
  const api = {};
  instantiate(() => ({}), api, async () => responses.shift());
  assert.deepEqual((await api.fetchAgentRoster()).agents.map((agent) => agent.key), ["atlas"]);
  for (const source of ["live", "baseline", "baseline"]) {
    const roster = await api.fetchAgentRoster();
    assert.deepEqual(roster, { enabled: false, count: 0, agents: [], source });
  }
});
