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
