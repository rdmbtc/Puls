# PULS mainnet contract review — 2026-12-12

Scope: new `PulsMarketFactory` and internal `PulsMarket` library, Solidity
0.8.34, optimizer 200, Osaka. This is a source review and executable validation,
not a third-party audit. Legacy LMSR, agent contracts and backend are excluded
from mainnet approval. Checklist source: `/opt/puls-memory/PLAN_TO_MAINNET.md`, §5.

**Contract checklist: 20/20 closed. Deployment: BLOCKED by insufficient funds.**
Application migration remains open: Hermes must integrate the new factory API
and configure the future address; frontend market UX still uses legacy testnet
LMSR. No live mainnet e2e or verified mainnet deployment is claimed.

| # | Status | Evidence and behavior |
| --- | --- | --- |
| 1 | fixed | `PulsMarketFactory.sol:144` nonReentrant claim, effects before transfer; adversarial cross-market callback rejected. |
| 2 | fixed | `claimed[marketId][msg.sender]=true` before SafeERC20, duplicate claim rejects; failed transfer rolls back flag. |
| 3 | fixed | Per-market `poolYes/poolNo` only. `balanceOf` delta validates token intake, never determines odds/payouts. Donation/cross-market tests pass. |
| 4 | fixed | `PulsMarket.sol:33,39` Math.mulDiv, losing-pool fee rounded down once then full-precision proportional payout. Tested product >uint256 and fuzz conservation. |
| 5 | fixed | `closeClaims:166` requires resolved plus every eligible claim processed. `sweepDust:177` owner only, claimsClosed, exact market accounting. No expiry/confiscation. |
| 6 | fixed | OpenZeppelin5.5.0 SafeERC20 for every token movement. False-return and no-return token tests pass. |
| 7 | OK | `bet:105` rejects `block.timestamp >= deadline`; deadline is uint64 Unix seconds, creation requires future time. |
| 8 | OK | `bet` rejects resolved market independently of deadline. |
| 9 | OK | `resolveMarket:128` rejects resolved and sets flag before outcome/fee computation; no external transfer. |
| 10 | fixed | `PulsMarket.oneSided:27` explicitly refunds own YES+NO stake 1:1 for either outcome; empty market closes without division. |
| 11 | OK | Bet amount zero rejects before accounting/transfer. |
| 12 | OK | `_market:247` checks marketId < marketCount on every per-market API, including views, claim and settlement. |
| 13 | fixed | Resolver role separate from owner; `setResolver:210` validates recipient and emits ResolverUpdated. Owner can appoint self, but not implicitly resolve. |
| 14 | fixed | immutable MAX_FEE=500; default fee200bps; setFee capped; each market snapshots fee so existing participants cannot be repriced. |
| 15 | fixed | Pausable gates create/bet/resolve; claim, fee withdrawal and dust closure remain callable while paused. |
| 16 | fixed | MarketCreated,Bet,Resolved,Claimed,FeeUpdated plus ResolverUpdated,ClaimsClosed,DustSwept,FeesWithdrawn and inherited ownership/pause events. |
| 17 | OK | Contract decimals()==6 enforced; canonical mainnet fork confirms native18/token6 same balance. No native funding used for pools; no payable market functions. |
| 18 | fixed | Mainnet script derives fee cap from live gasPrice with minimum50gwei; never below Arc20gwei floor. Sign only after fresh estimate+20% gas margin and funds script exit0. No live below-floor tx attempted. |
| 19 | fixed | `_requireAllowed:254` rejects zero and queries canonical `isBlacklisted(address)`, fails closed. Incoming/outgoing participants, factory, treasury checked. Canonical query verified live; blocked mock retry and actual Arc native-zero rejection tests pass. Receipt uncertainty handled by no-auto-retry deployment. |
| 20 | OK | Official circlefin Arc Foundryv0.8.0-4 SHA verified, `--network arc`, Osaka. Complete suite110/110 with mainnet fork5/5 and three fuzz functions ×1024. Arc build exit0. |

Additional UI provenance check: the current external-wallet bridge verifies
testnet RPC chain5042002 and market address membership in the pinned legacy
factory's allMarkets() **before** approval/buy/sell/claim. Numeric IDs, arbitrary
spenders, zero, malformed RPC and wrong chain fail closed. New mainnet identity
must bind configured chain5042 + trusted new factory + uint256 marketId, and
must never pass that ID into the legacy address API. This migration is not
enabled before a funded deployment and Hermes API changes.

Validation logs: `arc-full-suite.log`, `arc-fork.log`, `arc-factory-gas.log`,
`arc-build.log`, `check-funds.log`, `preflight.log`. Full ordinary Arc run:
110 passed,0 failed,0 skipped. Optional **whole-suite gas instrumentation**
failed3 legacy CPMM nonce-prediction harness tests (107passed); those same tests
pass in the normal run. Dedicated new-factory fork gas report5/5 passes. This
instrumentation limitation remains documented in `../ARC_VALIDATION.md`.

Runtime bytecode8567bytes, creation9667bytes; below EIP170 limit. Measured fork
createMarket98,890–121,214gas; guarded bet~142k, claim~140k, above the old
90k/70k estimates. Factory deployment~2.01M in instrumented local report; live
transaction cost must be estimated after funding. No liquidity provision.

Open operational items: native funds0.001265USDC versus checker minimum0.095;
SUI/WAL0; mainnet factory not deployed; 37 market inputs not supplied; Hermes
new-API integration; frontend pool multipliers and sell removal; live e2e after
funding. No keys or keystores were read, copied, committed or stored in memory.
The authorized SSH key was used by ssh/scp without printing its contents.

Residual assumptions: trusted resolver may misresolve/delay; owner may pause
and change resolver/future fees; Circle may block factory or user; blocked
eligible claimant can delay dust closure indefinitely; immutable treasury may
lose fee access; donations intentionally remain locked. Claim rights never
expire. These limitations do not allow the owner to take unpaid principal.
