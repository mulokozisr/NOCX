# 6. Security Design

## 6.1 Trust boundaries

```mermaid
flowchart LR
  subgraph Internet
    U[Browsers]
    A[Collector / provisioner agents]
    R[Routers]
  end
  CF[Cloudflare<br/>TLS + proxy]
  subgraph VPS
    NG[nginx :443<br/>real IP only from CF ranges]
    N[Node :3000 loopback<br/>header stripping]
    W[Worker: rate limit, CSP,<br/>auth, RBAC, audit]
    DB[(SQLite 600 nocx:nocx)]
    ETC[/etc/nocx secrets<br/>root:nocx 750/]
  end
  BK[(Backup host<br/>restic, encrypted)]
  U & A & R --> CF --> NG --> N --> W --> DB
  ETC -. EnvironmentFile .-> N
  DB -. hourly snapshot .-> BK
```

| Boundary | Control |
|---|---|
| Internet → VPS | Cloudflare in front. nginx only trusts `CF-Connecting-IP` from Cloudflare's published ranges (`cloudflare-realip.conf`) |
| nginx → Node | Node listens on loopback only. nginx overwrites `X-Nocx-Client-IP` with the verified client address. Node drops every client-supplied IP and identity header and accepts only the expected `Host` |
| Node → worker | Body capped at 2 MB, request timeout 30 s |
| Worker → DB | Parameterised statements only (`prepare().bind()`). Foreign keys and triggers enforce invariants |
| Secrets → app | `/etc/nocx/runtime.env` (systemd `EnvironmentFile`). Nothing secret is in the repository or the database |

## 6.2 Controls by layer

### Transport and browser

- HTTPS only: nginx redirects 80 → 443 (only ACME is served on 80). TLS 1.2 and
  1.3, HSTS for 1 year with includeSubDomains.
- A CSP of `default-src 'self'` that forbids framing, objects, form posts to
  other origins and connections to other origins.
- `X-Frame-Options: DENY`, `nosniff`, a strict referrer policy, and a
  permissions policy that turns off camera, microphone and geolocation.
- `Cache-Control: no-store` on every API and authenticated page.

### Identity

- scrypt password hashing (N=16384, r=8, p=5) with constant-time compare and
  equal timing for unknown users.
- `__Host-` session cookie: Secure, HttpOnly, SameSite=Strict, 8 h absolute and
  30 min idle. Only SHA-256 hashes of tokens are stored.
- Changing a password rotates the credential version and revokes every other
  session.
- A temporary password (`must_change_password`) blocks every API until it's
  changed.
- Brute-force limits on login (20 per IP and 10 per username per 15 min),
  password change and owner setup.
- Owner bootstrap is time-limited and works once, with a setup code from
  runtime secrets.

### Authorization

- Nine permissions, seven roles (backend doc §3.5), checked on every request.
  The module permission map is shared by the UI and the API.
- Site scoping for field and support staff: read-only, a fixed list of routes,
  and row-level SQL filters.
- Every authorization decision, allowed or denied, is written to `audit_events`.
- Sensitive exports need an unrestricted Owner or Administrator, password
  re-entry, and a fresh session check inside the same transaction.

### CSRF

State-changing requests that carry the cookie must send an `Origin` equal to the
app origin **and** `Content-Type: application/json`. A cross-site form can't do
both. `SameSite=Strict` is a second layer. The smoke test checks that a POST
from `https://evil.example` is rejected with `403`.

### Machine-to-machine

- Collector tokens are per collector, stored as SHA-256, can expire, and can be
  rotated from the UI. A shared legacy token is still accepted when a collector
  has no credential row.
- Provisioner tokens and single-use router bootstrap tokens are stored as hashes.
- Agents only make outbound calls and refuse HTTP redirects. The installer reads
  secrets from `/dev/tty`, so they never appear in shell arguments or history.
- SNMPv3 is read-only (`write-access=no`), limited to the NOC-X server's /32 over
  the tunnel, with SHA1 auth and AES privacy. Credentials are derived per device
  and never stored in the DB.
- Router-facing scripts are built only from validated values: private IPv4,
  32-byte base64 key, `host:port`.

### Network-change safety

The platform is designed **not** to change customer networks unless that's been
explicitly authorized:

- The direct router installer endpoint is disabled.
- Automation runbooks, changes, major incidents, field work and communications
  all carry `network_writes_enabled` / `external_*_enabled` flags that are off by
  default.
- Governed onboarding records `snmp_set_allowed=0` and `snmp_get_only=1` at
  every poll stage.

### Data protection

- DB file mode 600, owned by the `nocx` system user (no login shell). The
  systemd unit has `ProtectSystem=strict`, `ProtectHome`, `NoNewPrivileges`, an
  empty capability set and write access only to `/var/lib/nocx`.
- Backups are restic-encrypted and stored off-server. The backup password is
  excluded from the backup set.
- Each snapshot passes `PRAGMA integrity_check` and `foreign_key_check` before
  upload, and a manifest of table counts is stored with it.

## 6.3 Secrets inventory

| Secret | Location | Used by |
|---|---|---|
| `NOCX_COLLECTOR_TOKEN` | `/etc/nocx/runtime.env` | Legacy shared collector auth, and the internal header rewrite |
| `NOCX_WG_SNMP_KEY` | `/etc/nocx/runtime.env` | HMAC key for per-device SNMPv3 credentials |
| `NOCX_WG_SNMP_LEGACY_IDS` / `_B64` | `/etc/nocx/runtime.env` | Preserved credentials for 3 earlier MikroTik enrollments |
| `NOCX_OWNER_SETUP_TOKEN` / `_EXPIRES` | Runtime env (only while bootstrapping) | `/owner-setup` |
| Backup password, SSH key, SSH config, known hosts | `/etc/nocx/backup-*` | restic over SFTP |
| TLS key | `/etc/letsencrypt/live/<production-domain>/` | nginx |
| `prerenderSecret` | `dist/server/vinext-server.json` (redacted) | Build only; not read in production |

## 6.4 Security tests in the repository

| Test | Verifies |
|---|---|
| `runtime/adapter.test.mjs` | Immutable binding, atomic batch rollback, FK enforcement, safe integer range |
| `runtime/smoke.test.mjs` | On a copy of the production DB: unauthenticated redirect/401, login sets a Secure HttpOnly cookie, authenticated reads, collector auth accepts the right token and rejects a wrong one, cross-origin POST → 403, DB integrity and FK check |
| `tests/wireguard-snmp-migration.test.mjs` | Preserved SNMP credentials stay exact, new credentials are independent and stable, malformed migration config fails closed, unsafe IDs are rejected |
