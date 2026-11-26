# 8. Design Review: Strengths, Risks and Recommendations

This is a system designer's assessment of NOC-X as deployed. Every finding comes
from the artifacts in this repository.

## 8.1 Strengths

1. **Defence in depth at the edge.** Header stripping in Node, Cloudflare-only
   real-IP in nginx, per-prefix rate limits that fail closed, a strict CSP and
   HSTS, and `no-store` on authenticated content.
2. **Sound authentication.** scrypt, `__Host-` SameSite=Strict cookies, hashed
   session tokens, credential-version invalidation, idle and absolute expiry,
   timing-safe login, and brute-force limits.
3. **Authorization that is audited and shared with the UI.** One permission map
   (`role-access.ts`) drives the UI and the API. Every decision is audited. Site
   scoping is applied as row filters in SQL.
4. **The database enforces its own invariants.** Triggers for site and service
   consistency, partial unique indexes for "one active X", immutable history,
   and an export write fence.
5. **Atomic compare-and-swap writes.** Guarded `batch()` statements
   (`changes()=1`, `wireguard_mutation_guards`) prevent lost updates without
   long-held locks.
6. **Safety in the protocols.** Outbound-only agents, read-only SNMPv3 limited
   to one host, validated router scripts, a disabled legacy installer, and
   explicit network-write flags across workflows.
7. **Operational hygiene.** Immutable releases with symlink rollback, a hardened
   systemd unit, validated encrypted off-site backups every hour, and a smoke
   test run against a copy of production.

## 8.2 Risks and recommendations

Ordered by impact.

| # | Finding | Impact | Recommendation |
|---|---|---|---|
| R1 | **The application source isn't in version control here.** Only compiled `dist/` exists ("the page source the redesign was built from isn't on the server"). | High: no reviewable diffs, no rebuild, and every change requires the original build environment | Put the full source tree (`app/`, `lib/`, `db/`, `worker/`, build config) in this repository and build `dist/` in CI |
| R2 | **Single VPS, single SQLite file.** No replica or failover. | High: a host loss means downtime until restore (RPO ≤ 1 h, RTO manual) | Write down and rehearse an RTO. Consider continuous WAL replication (for example Litestream) to bring RPO down to seconds, and a warm standby VPS |
| R3 | **The migration journal doesn't match the files.** `_journal.json` stops at 0084, 0085–0089 and one of the two `0004` files were applied by hand, and snapshots stop at 0079. | Medium–High: `drizzle-kit migrate` can't rebuild production, and the next generated migration may diverge | Regenerate the journal and snapshots to match the files, renumber the duplicate `0004`, and add a CI job that applies every migration to an empty DB and diffs the result against `PRAGMA` output from production |
| R4 | **Raw telemetry isn't purged automatically.** `retention_policies` exists, but `scheduled()` only builds rollups and clears rate counters. | Medium: `availability_samples` and `metric_samples` grow without limit, which slows queries, backups and full exports | Add a retention step to `scheduled()` that deletes raw samples older than `raw_days` in batches, and periodically run `PRAGMA incremental_vacuum` or `VACUUM` |
| R5 | **Rate-limit counters and every authorization audit row are written to the same SQLite file as the business data.** Each API request writes at least two rows (counter, audit). | Medium: write amplification and WAL growth, and audit volume grows fast at a 15–30 s polling cadence | Keep per-request rate limiting in memory (one process) or put it in a separate DB file. Consider auditing only denials and state-changing allows, or batching read-allow audits |
| R6 | **Polling instead of push.** About 20 modules poll every 15–30 s per open tab. | Medium: load grows with the number of open consoles × modules | Fine at current scale. If staff numbers grow, add an SSE stream for the operations snapshot and notifications, or an ETag/`If-None-Match` short-circuit |
| R7 | **Legacy shared collector token.** It's accepted whenever a collector has no credential row, and the edge rewrites the per-collector token to the shared one before the route handlers run. | Medium: one shared secret can impersonate any collector without a credential row, and route handlers can't tell collectors apart by token | Give every collector its own credential, then remove the fallback. Pass the authenticated collector ID to the handlers instead of rewriting `Authorization` |
| R8 | **Status fields are mostly unconstrained text.** Only five CHECK constraints exist, and safety flags (`network_writes_enabled`, `snmp_set_allowed`) are enforced only by application code. | Medium: a bug or a manual SQL edit could write invalid states or turn a safety flag on without anything catching it | Add `CHECK(status IN (...))` to the core state machines (incidents, enrollments, registrations, changes), and `CHECK(network_writes_enabled=0)` wherever writes must never be on |
| R9 | **The governed onboarding chain is very complex** (45 tables, about 27 actions on one endpoint) and sits alongside a much simpler WireGuard self-service path that creates devices directly. | Medium: two onboarding models to maintain and teach; the simple path skips the evidence chain | Decide which path is canonical. If self-service is the everyday path, record a short evidence trail for it too, and consider folding the chain into a generic `onboarding_steps(step_type, predecessor_id, digest, flags JSON)` ledger |
| R10 | **Hard-coded identities and values.** The owner bootstrap is tied to one operator id; the WireGuard tunnel subnet `10.66.66.0/24` and the production domain are fixed in code and config. | Low–Medium: harder to stand up staging or a second tenant | Move these into `platform_settings` or environment configuration |
| R11 | **CSP allows `'unsafe-inline'` scripts.** | Low–Medium: weaker XSS protection | Use nonce-based CSP for the RSC inline payloads when the framework supports it |
| R12 | **Runtime comment says Caddy, deployment uses nginx** (`server.mjs`: "Caddy overwrites this dedicated header"). nginx does set `X-Nocx-Client-IP`, so behaviour is correct. | Low: misleading for maintainers | Fix the comment |
| R13 | **The customer portal is dead code in production.** Routes, tables and UI exist but return 410 or redirect. | Low: more surface area to maintain | Keep it behind a single feature flag and document it, or remove it until it's scheduled |
| R14 | **Local tests need Node 24.** This environment has Node 22, where the adapter test fails, as the deploy README says. | Low | Add an `.nvmrc` / `engines` field and a CI job using Node 24 |

## 8.3 Suggested target architecture (evolutionary)

```mermaid
flowchart LR
  subgraph Today
    A1[Node + worker bundle] --> B1[(SQLite)]
  end
  subgraph Next["Next step (same footprint)"]
    A2[Node + worker bundle] --> B2[(SQLite<br/>business data)]
    A2 --> C2[(SQLite or memory<br/>rate limits)]
    B2 -->|Litestream WAL stream| D2[(Object storage)]
    A2 -->|SSE| UI2[Console]
  end
  subgraph Later["If scale or tenants grow"]
    A3[Stateless app nodes ×N] --> B3[(Managed Postgres<br/>or D1)]
    A3 --> Q3[[Telemetry ingest queue]]
    Q3 --> TS[(Time-series store<br/>for raw samples)]
  end
  Today --> Next --> Later
```

The code already isolates the database behind the D1 interface and keeps
time-series data in its own tables (`availability_samples`, `metric_samples`,
`metric_rollups`). Moving raw telemetry to a dedicated store later wouldn't
touch the ITSM and identity domains.
