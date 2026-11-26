# 3. Backend Design

## 3.1 Process model

```mermaid
flowchart LR
  NGINX[nginx :443<br/>TLS, 2 MB body,<br/>X-Nocx-Client-IP] --> NODE
  subgraph NODE["node runtime/server.mjs (user nocx, 127.0.0.1:3000)"]
    direction TB
    H[HTTP server<br/>timeouts 30 s / 15 s / 5 s] --> HC{/_health?}
    HC -- yes --> OK[200 status ok]
    HC -- no --> W["worker.fetch(request, env, ctx)"]
    W -- 404 on GET/HEAD --> A[Static assets<br/>dist/client]
    T[setInterval 1 h] --> S["worker.scheduled()"]
  end
  W & S --> D[(SqliteD1 → nocx.sqlite)]
```

One Node process serves the whole system. There are no queues, caches or
separate worker services. Everything runs per request against SQLite, plus one
hourly scheduled task.

### Runtime adapter (`runtime/server.mjs`)

| Responsibility | Behaviour |
|---|---|
| Host check | Only `Host: <production-domain>` or `127.0.0.1:3000` is accepted; anything else gets `421` |
| Header hygiene | Drops client-supplied `cf-connecting-ip`, `forwarded`, `x-forwarded-*`, `x-nocx-client-ip` and the `oai-authenticated-user-*` identity headers. It then sets `cf-connecting-ip` from nginx's `X-Nocx-Client-IP` if that is a valid IP, or else from the socket address |
| Body limit | Streams the body and returns `413` above 2 MB |
| Health | `GET /_health` → `{"status":"ok"}` with no DB access |
| Static files | Falls back to `dist/client` on a worker `404` for GET/HEAD, with path-traversal protection (`realpath` must stay under root). `/assets/*` gets an immutable cache header |
| Env bindings | `DB` (SqliteD1), `ASSETS`, `NOCX_COLLECTOR_TOKEN`, `NOCX_WG_SNMP_KEY` |
| Background work | `ctx.waitUntil` promises are tracked and drained on `SIGTERM` before the DB closes |
| Scheduler | Runs `worker.scheduled()` every hour, never overlapping with a previous run |

### D1 adapter (`runtime/sqlite-d1.mjs`)

It implements the D1 API used by the app and Drizzle: `prepare().bind().all/run/first/raw`
and `batch()`.

- `PRAGMA journal_mode=WAL; synchronous=FULL; busy_timeout=5000; foreign_keys=ON`.
- `batch()` runs inside `BEGIN IMMEDIATE … COMMIT`. There's no `await` between
  statements, so concurrent requests can't interleave inside a batch. **All
  multi-statement invariants in the app rely on `batch()` being atomic.**
- BigInts outside the safe integer range raise an error instead of losing
  precision. BLOBs come back as byte arrays. Double-quoted string literals and
  extensions are turned off.
- `meta.changes` is computed from `total_changes()`, which supports the app's
  frequent `... WHERE changes()=1` guard pattern (§3.9).

## 3.2 Source layout (from the bundle region markers)

```
worker/index.ts          Edge pipeline: rate limit, security headers, auth gates, collector auth, scheduled()
app/api/**/route.ts      78 route handlers (see API reference)
db/schema.ts             Drizzle table definitions
db/index.ts              getDb() / getBinding()
db/rollups.ts            Hourly and daily metric rollups
lib/local-auth.ts        Sessions, cookies, same-origin check, auth rate limits
lib/password-crypto.ts   scrypt hashing, password and username policy
lib/access-control.ts    authorizeRequest(): RBAC + audit of every decision
lib/role-access.ts       Module → permission map (shared with the UI)
lib/site-scope*.ts       Assigned-site row filtering
lib/collector-auth.ts    Per-collector token verification
lib/wireguard-policy.ts  Key, IP and endpoint validation, enrollment state machine
lib/wireguard-store.ts   Enrollment persistence helpers
lib/wireguard-snmp.ts    SNMPv3 credential derivation and RouterOS script
lib/metric-contract.ts   Allowed metric keys, units and ranges
lib/availability-incident.ts  Incident open/resolve decision from availability samples
lib/incident-recovery.ts Service impact propagation
lib/device-attention.ts, coverage-gaps.ts, device-statistics.ts, operational-evidence.ts,
lib/service-status-reason.ts, service-lifecycle.ts, site-placement.ts, device-edit.ts,
lib/customer-scope.ts    Domain logic for the matching modules
lib/essential-export.ts, full-export.ts   Database export and transfer
```

## 3.3 Request pipeline (`worker/index.ts`)

```mermaid
flowchart TD
  R[Request] --> RL{Rate limit<br/>by path prefix + client IP}
  RL -- over --> E429[429 + Retry-After]
  RL -- DB error --> E503[503 fail closed]
  RL --> IMG{/_vinext/image?} -- yes --> IO[Image optimizer]
  IMG --> CUST{/api/customer/* or<br/>/api/platform/customer-access?}
  CUST -- yes --> G410[410 Customer access deferred]
  CUST --> CP{/customer, /customer-access?} -- yes --> L302[302 /login]
  CP --> GATE{"/, /technician,<br/>/staff, /roles?"}
  GATE -- yes --> MCP{mustChangePassword?} -- yes --> CPW[302 /change-password]
  MCP -- no --> PR{platform.read?} -- no --> L302b[302 /login]
  GATE --> COL{/api/collector/*?}
  PR -- yes --> COL
  COL -- yes --> CA{Collector token valid?} -- no --> E401[401]
  CA -- yes --> RW[Rewrite Authorization to the shared runtime token]
  COL -- no --> APP
  RW --> APP[App Router dispatch<br/>page or route handler]
  APP --> SEC["secure(): security headers,<br/>rate headers, no-store"]
```

### Rate limits

Fixed one-minute windows are kept in `api_rate_limit_counters`. The key is a
SHA-256 of the prefix plus the client IP, and the count is an atomic upsert
`... ON CONFLICT DO UPDATE ... RETURNING`.

| Prefix | Limit / minute |
|---|---|
| `/api/provisioner/` | 600 |
| `/api/collector/` | 600 |
| `/api/platform/` | 120 |
| `/api/` (other) | 120 |

The authentication endpoints have extra limits on 15-minute windows: login per IP
20, login per username 10, password change 5 per operator, owner setup 5 per IP.
The scheduled task deletes counters older than 48 h.

### Security headers (every response)

`X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`,
`Referrer-Policy: strict-origin-when-cross-origin`, a restrictive
`Permissions-Policy`, HSTS (1 year, includeSubDomains), and a CSP of
`default-src 'self'` with `frame-ancestors 'none'`, `object-src 'none'` and
`connect-src 'self'`. Scripts and styles allow `'unsafe-inline'`, which RSC
hydration needs. API and authenticated pages also get `Cache-Control: no-store`.

## 3.4 Authentication

### Staff sessions (`lib/local-auth.ts`, `lib/password-crypto.ts`)

| Element | Design |
|---|---|
| Credential store | `local_credentials` (one row per operator). Usernames are lowercased, 3–40 chars of `[a-z0-9._-]`, unique with `COLLATE NOCASE` |
| Password hashing | `scrypt-v1$<salt>$<hash>`: N=16384, r=8, p=5, 32-byte key, 32-byte random salt, constant-time compare. Passwords must be 12–128 chars |
| User enumeration | An unknown user is still checked against a dummy hash, so response timing is the same either way |
| Session token | 32 random bytes (hex). Only its SHA-256 is stored, in `local_sessions.token_hash` |
| Cookie | `__Host-nocx_session`; `Secure; HttpOnly; SameSite=Strict; Path=/`; `Max-Age=28800` (8 h) |
| Expiry | 8 h absolute (`expires_at`) and 30 min idle (`last_seen_at` refreshed on each request) |
| Revocation | `revoked_at`; logout revokes the current session. A password change bumps `local_credentials.version`, and every session bound to an older `credential_version` stops working |
| Account state | Only `operators.status='active'` can authenticate. Suspending a user ends their sessions at the next request |
| Temporary passwords | `must_change_password=1` sends the user to `/change-password`, and every API returns `403` until it's changed |
| CSRF | Every state-changing request with a session cookie must have `Origin` equal to the app origin **and** `Content-Type: application/json` (`sameOrigin()`), on top of `SameSite=Strict` |
| Bootstrap | `/owner-setup` sets the password for the pre-seeded Platform Owner record, once only. It needs `NOCX_OWNER_SETUP_TOKEN`, and it has to be used before `NOCX_OWNER_SETUP_EXPIRES` |

Login, password change and owner setup each write the credential, session and
audit row in **one atomic batch**. Each statement is conditioned on the previous
one (`changes()=1`), so a concurrent suspension or role change makes the whole
operation fail with `409` and nothing is half-written.

### Machine identities

| Caller | Credential | Verification |
|---|---|---|
| Collector agents | `Authorization: Bearer <token>` + `X-Collector-Id` | `collector_credentials`: the latest row for that collector must be `active` and not expired, and SHA-256(token) must match `token_hash` (constant-time). If there's no row, the shared `NOCX_COLLECTOR_TOKEN` is accepted (legacy). After that, the edge rewrites `Authorization` to the shared token so the route handlers' own check passes |
| WireGuard provisioner | Bearer token | SHA-256 matched to `wireguard_provisioners.token_hash` |
| Router bootstrap | Single-use router token in the request | SHA-256 matched to `wireguard_enrollments.router_token_hash`, valid until `router_token_expires_at` |

Collector tokens are rotated from the UI
(`device-fleet-onboarding` `action=rotate_collector_token`). Only a hash and a
short `token_prefix` are stored.

## 3.5 Authorization

### Roles and permissions

There are nine permissions. Roles store a JSON array of them in
`roles.permissions`.

| Role (`roles.id`) | platform.read | platform.admin | users.manage | roles.manage | audit.read | devices.read | incidents.manage | changes.approve | telemetry.read |
|---|---|---|---|---|---|---|---|---|---|
| Platform Owner (`role-platform-owner`) | ✔ | ✔ | ✔ | ✔ | ✔ | ✔ | ✔ | ✔ | ✔ |
| Administrator (`role-administrator`) | ✔ | ✔ | ✔ | | ✔ | ✔ | ✔ | ✔ | ✔ |
| Supervisor (`role-supervisor`) | ✔ | | | | ✔ | ✔ | ✔ | ✔ | ✔ |
| Network Engineer (`role-network-engineer`) | ✔ | ✔ | | | | ✔ | ✔ | | ✔ |
| NOC Operator (`role-noc-operator`) | ✔ | | | | | ✔ | ✔ | | ✔ |
| Field Technician (`role-field-technician`) | ✔ | | | | | ✔ | | | ✔ |
| Support Agent (`role-support-agent`) | ✔ | | | | | ✔ | | | |

`lib/staff-hierarchy.ts` adds rules on top of this: owners manage administrators,
administrators manage everyone below them, and the owner's own identity can't be
changed through staff management.

### `authorizeRequest(request, permission)`

Every platform route handler calls it with the permission for the operation. It
checks, in order:

1. **CSRF** for non-GET requests that carry a cookie.
2. **Session** valid. If not: `401`.
3. **Temporary password** not pending. If it is: `403 mustChangePassword`.
4. **Site scope.** Assigned-site users may only use GET/HEAD, and only on a fixed
   allowlist of read routes (`access`, `role-definitions`, `operations`, `sites`,
   `site-reports`, `customer-directory`, `customer-services`,
   `service-mappings`, `search`, `incident-workflow`, `device-statistics`,
   `/api/notifications`).
5. **Permission** granted by the role. If not: `403 required: <permission>`.
6. **Module read permission.** On GET, `/api/platform/<module>` also needs one of
   the module's permissions from `apiReadPermissions` (for example `security` needs
   `audit.read`, `changes` needs `changes.approve` or `platform.admin`, and
   `field-work` needs `telemetry.read`).

**Every decision, allowed or denied, is written to `audit_events`** as
`authorize:<permission>`, with the reason and the path.

### Site scoping (`lib/site-scope-policy.ts`)

Operators have `site_scope_mode` set to `all` or `assigned`. Assigned operators
see only the sites in `operator_site_access`, and the read endpoints filter their
rows with prepared SQL fragments (`scopeResourceSql`):

| Resource | Visible when |
|---|---|
| site | Active site the operator is assigned to |
| device | Device whose `site_id` is an assigned active site |
| customer | Customer that owns an assigned site |
| service | Service whose site is assigned *and* owned by the service's customer |
| incident | Incident on an assigned device, **opened after the device's current site placement** (so a device's history at its previous site stays hidden) |
| collector | Collector that has reported samples for an assigned device |

The UI's `canAccessModule` uses the same `scopedReadRoutes` set, so the
navigation matches what the server allows.

## 3.6 Collector and agent protocols

### Collector API (`/api/collector/v1/*`)

| Endpoint | Method | Purpose |
|---|---|---|
| `device-targets` | GET | Devices this collector should poll (id, address, profile) |
| `monitoring-targets` | GET/POST | Registered monitoring targets / registration acknowledgements |
| `cudy-targets` | GET | Cudy devices to poll over WireGuard |
| `availability` | POST | One availability observation (≤ 2 KB) |
| `metrics` | POST | Batch of up to 100 metric samples, `schemaVersion` 1.0 |
| `cudy-discovery-jobs`, `mikrotik-discovery-jobs` | GET/POST | Pull approved discovery scopes; post fingerprint results |
| `mikrotik` | GET/POST | MikroTik pilot data (operator session, `platform.read`) |
| `onboarding-permits`, `onboarding-executions` | GET/POST | Pull runtime permits and post execution receipts (governed onboarding) |
| `monitoring-poll-permits` → `-preflight` → `-execution-requests` → `-permit-consumptions` → `-execution-starts` → `-operation-receipts` | POST (permits: GET/POST) | Collector side of the bounded first-poll handshake (§3.8) |

**Availability ingestion** (`availability/route.ts`):

1. Validate the shape. `observedAt` must be recent, latency 0–120 000 ms, loss
   0–100 %.
2. Insert into `availability_samples` and update `devices.status`/`last_seen_at`
   and `collectors.last_seen_at`.
3. Run `availabilityIncidentAction(observation, last3, activeIncident, now)`:
   - **open** if the last three samples are distinct, all offline and all within
     180 s, and no incident is active. This inserts an `incidents` row and a
     `notifications` row.
   - **resolve** if the newest sample is online and an active incident was opened
     before it.
   - Out-of-order or stale observations do nothing.
4. `incident-recovery.ts` finds affected customer services through
   `service_dependencies`, then upserts `service_incident_impacts` and sets
   `incidents.affected_customers`.

**Metric ingestion** (`metrics/route.ts`). Each sample is checked against
`lib/metric-contract.ts`, which fixes the keys, units and ranges, for example:

| Key | Unit | Range |
|---|---|---|
| `availability.online` | boolean | 0–1 |
| `network.latency.ms` | milliseconds | 0–120 000 |
| `network.packet_loss.pct` | percent | 0–100 |
| `device.cpu/memory/disk.utilization.pct` | percent | 0–100 |
| `device.uptime.seconds` | seconds | 0–3.16·10⁹ |
| `interface.utilization.pct` / `interface.rx.bps` / `interface.tx.bps` | percent / bps | 0–100 / 0–9·10¹² |
| `wireless.signal.dbm`, `wireless.noise.dbm` | dBm | −200–0 |

Accepted, rejected and duplicate counts go to `ingestion_receipts`.

### Collector agent (`cudy-discovery-agent.py`)

A Python service that only makes outbound calls. Each cycle it pulls discovery
jobs (it pings and fingerprints Cudy devices, and runs SNMP GETs to fingerprint
MikroTik devices), pulls `device-targets`, posts availability, and posts metrics
in batches of 20. It works out interface rates from counter deltas, and handles
counter discontinuities and device reboots.

### WireGuard provisioning agent (`nocx-wireguard-agent.py`, v1.2)

It runs as root on the WireGuard hub and has one endpoint,
`/api/provisioner/v1/jobs`:

| Step | Call | Server effect |
|---|---|---|
| Poll | `GET` | Updates `last_seen_at`. Returns up to 500 active jobs and every reserved address (device IPs, active registrations, enrollments, peer inventory). Active MikroTik jobs also get their SNMPv3 credentials |
| Inventory | `POST action=sync_inventory` | Replaces `wireguard_peer_inventory` for this hub |
| Provisioned | `POST action=provisioned` | Records address, server key and endpoint (immutable after this). Creates the `devices` row (`source='wireguard-self-service'`) and a `network_monitoring_registrations` row (`icmp-availability`, pending). Status → `waiting_router` |
| Observe | `POST action=observe` | Handshake age ≤ 180 s → `monitoring_active`, and the registration is enabled. Older observations are ignored (`last_observed_at` must increase) |
| Metrics | `POST action=metrics` | Up to 20 SNMPv3 samples for an active MikroTik. The registration switches to `mikrotik-snmp-v3` |
| Failed / Revoked | `POST action=failed` / `revoked` | `revoke_pending` → `revoked`. Disables registrations, clears the tunnel IP from the device, clears router tokens |

The agent writes its files atomically (`fsync` and `rename`) and queues metrics on
disk so it can replay them after an outage. It refuses HTTP redirects.

### Enrollment state machine

```mermaid
stateDiagram-v2
  [*] --> queued: operator creates enrollment
  queued --> waiting_router: provisioner action=provisioned
  queued --> revoke_pending: action=failed
  waiting_router --> vpn_connected: handshake seen (not yet fresh online)
  waiting_router --> monitoring_active: handshake ≤ 180 s
  vpn_connected --> monitoring_active: handshake ≤ 180 s
  monitoring_active --> revoke_pending: operator revoke
  waiting_router --> revoke_pending: operator revoke / expiry
  revoke_pending --> revoked: provisioner action=revoked
  revoked --> [*]
```

### Router bootstrap (`/api/router/v1/wireguard-bootstrap/:id`)

With a valid single-use token, a MikroTik router downloads an idempotent RouterOS
script. The script adds the tunnel address, the WireGuard peer
(`allowed-address=10.66.66.0/24`, keepalive 25 s), a route, an ICMP allow rule
for the server address, and a **read-only SNMPv3 community** (SHA1/AES) limited to
the server's /32. It also moves the NOC-X firewall rule to the top and locks down
the `public` community. All values are validated before they're put into the
script: private IPv4, a 32-byte WireGuard key, and a valid host:port. If metadata
isn't ready the server returns `202 WAIT`.

SNMPv3 credentials are never stored in the database
(`lib/wireguard-snmp.ts`). They are derived as HMAC-SHA256 of `NOCX_WG_SNMP_KEY`
over `nocx-snmp-v1:<enrollmentId>:auth|privacy`. Three routers enrolled before
this scheme keep their original credentials through `NOCX_WG_SNMP_LEGACY_*`. Any
inconsistency in that legacy configuration fails closed for all devices (see the
tests in `tests/wireguard-snmp-migration.test.mjs`).

The older direct installer `/api/router/v1/:deviceId/scripts/install` is
**disabled**. It returns an error and generates no script.

## 3.7 Background processing

`scheduled()` runs hourly:

1. `buildMetricRollups`: aggregates **valid** `metric_samples` for the previous
   full hour and the previous full day into `metric_rollups` (count, min, max,
   rounded average). It upserts on `(device_id, metric_key, bucket,
   bucket_start)`, so re-running it is safe.
2. Deletes `api_rate_limit_counters` older than 48 h.

Everything else (incident opening, impact propagation, enrollment progress)
happens while handling the request that reports it. Nothing else runs on a
timer.

## 3.8 Governed onboarding and change workflows

Many platform resources share one write pattern: `POST`/`PATCH` with a JSON body
whose `action` field names a state transition. Each transition writes the record
change, an event-log row and an audit row together.

| Resource | Actions |
|---|---|
| `changes` | approve, reject, record_dry_run, start, rollback, cancel |
| `sites` | create_site, update_site, archive_site, assign_devices, add/remove_alert_contact, add/remove_escalation_rule, create/cancel_maintenance_window |
| `incident-workflow` | acknowledge, resolve |
| `major-incidents` | set_status, add_event, transfer_role |
| `problems` | start_observation, save_analysis, publish_known_error, close_problem |
| `reviews` | start, save_review, approve_review, start_action, verify_action |
| `knowledge` | start_revision, save_revision, approve_revision |
| `field-work` | accept, complete, verify |
| `handovers` | ready, note, accept |
| `on-call` | schedule, acknowledge, resolve |
| `commissioning` | create_plan, record_burn_in, approve_onboarding |
| `mikrotik-discovery` / `cudy-pilot` | request range discovery, approve/reject or register candidates |
| `wireguard-onboarding` | configure_hub, create, create_mikrotik_bootstrap, reissue_mikrotik_bootstrap, create_admin_client, revoke, release_revoked_address |
| `staff` | create, update |
| `migration-transfer` | start, next, ack, finish, cancel |

### Device intake: the governed onboarding chain

`/api/platform/device-intake` drives the most heavily controlled path in the
system. A device found in a CSV intake goes through **about 40 separate,
append-only decision records** before it's polled on a schedule. Each record
stores the digest of the record before it, and the explicit capability flags
granted at that stage (`device_contact_authorized`, `credential_execution_authorized`,
`snmp_get_only`, `snmp_set_allowed`, `network_writes_enabled`, …):

```mermaid
flowchart LR
  A[Intake batch<br/>+ candidates] --> B[Onboarding wave<br/>+ window + preflight]
  B --> C[Release decision]
  C --> D[Activation request → review]
  D --> E[Execution permit request → decision<br/>→ runtime permit]
  E --> F[Collector: permit consumption<br/>→ execution receipts]
  F --> G[Read-only verification decision]
  G --> H[Inventory enrollment request → review]
  H --> I[Device creation request → decision<br/>→ execution: devices row]
  I --> J[Monitoring activation request → review]
  J --> K[Monitoring authorization request → decision<br/>→ registration]
  K --> L[Collector claim → poll request<br/>→ decision → poll permit]
  L --> M[Collector: acknowledge → preflight<br/>→ execution request → decision<br/>→ consumption → start → receipts]
  M --> N[Poll completion decision]
  N --> O[Recurring monitoring activation<br/>request → review → decision]
  O --> P[Recurring schedule → claims<br/>→ program evidence]
```

Every stage is authorized separately, and the flags show exactly what the
platform was allowed to do at that point. SNMP SET and network writes are
recorded as **not allowed** at every stage. The faster everyday path is WireGuard
self-service onboarding (§3.6), which creates the device and its monitoring
registration directly.

## 3.9 Data access conventions

- **Drizzle** handles most CRUD and reads (`getDb()`). **Raw SQL** is used where
  atomicity or performance matters: auth, exports, provisioning and site scoping.
- **Guarded batches.** Writes that depend on each other run in one
  `db.batch([...])`. Later statements are made conditional with `WHERE changes()=1`
  or `WHERE EXISTS(...)`, and the handler then checks every `meta.changes` and
  returns `409 Conflict` if any precondition changed. This gives
  compare-and-swap semantics without explicit locks.
- **Optimistic versioning.** `local_credentials.version`, `knowledge_articles.current_revision`
  and `incident_reviews.revision` are checked on write.
- **Idempotency.** Provisioner `provisioned` is idempotent when the payload
  matches and `409` when it differs. Rollups and impacts are upserts.
- **IDs** are application-generated text (UUIDs or prefixed keys such as
  `IMPACT-<incident>-<service>`, `rollup-hourly-...`, `registration-wg-<id>`).
- **Timestamps** are ISO-8601 text, compared with `julianday()` where ordering
  matters.

## 3.10 Database export and migration

Two export mechanisms exist, both limited to an unrestricted Owner or
Administrator who re-enters their password:

- **Essential export** (`migration-export`, `lib/essential-export.ts`): a
  one-shot SQL dump of the 27 configuration and identity tables (roles, operators,
  credentials, customers, sites, devices, services, collectors, WireGuard,
  registrations, escalation rules…), up to 1 MB per table and 100 000 rows.
  Text is hex-encoded so it survives the round trip byte for byte.
- **Full export** (`migration-transfer`, `lib/full-export.ts`): a resumable,
  chunked dump of every table. `start` takes a lease in `nocx_migration_lock`
  (24 h maximum, bound to the session and credential version). While the lease
  is held, **402 triggers (insert, update and delete on each of the other 134
  tables) abort every write with `NOCX_EXPORT_PAUSED`**, so the snapshot stays consistent. Each chunk is
  acknowledged with its sequence number and SHA. `finish` checks the whole
  checksum chain and confirms the schema hasn't changed, then releases the lock.
