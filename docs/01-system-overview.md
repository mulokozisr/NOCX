# 1. System Overview

## 1.1 Purpose

NOC-X is the operations system for a network of customer-premises routers
(MikroTik and Cudy) across many sites. It answers three questions for the NOC:

1. **Is the network healthy right now?** Live availability, latency, packet loss,
   CPU, memory and interface traffic for every monitored device.
2. **Who is affected, and what are we doing about it?** Incidents are opened
   automatically from availability evidence and linked to customer services
   through service dependencies. They can then move into major-incident command,
   customer communications, restoration validation, post-incident review and
   problem management.
3. **Can we prove every change was authorized?** Device onboarding, monitoring
   activation, changes and credential rotation each go through explicit
   request → review → decision records. Every authorization check is written to an
   audit log.

## 1.2 Actors and external systems

```mermaid
flowchart LR
  subgraph People
    OWN[Platform Owner / Administrator]
    NOC[NOC Operator / Supervisor / Network Engineer]
    FT[Field Technician]
    SUP[Support Agent]
  end
  subgraph NOCX["NOC-X (VPS)"]
    APP[Web application<br/>UI + REST API]
    DB[(SQLite)]
  end
  subgraph Field["Customer & edge network"]
    COL[Collector agent<br/>cudy-discovery-agent.py]
    WGA[WireGuard provisioning agent<br/>nocx-wireguard-agent.py]
    RTR[MikroTik / Cudy routers]
  end
  CF[Cloudflare edge]
  BK[(Off-site backup host<br/>restic over SFTP)]

  OWN & NOC & SUP -->|HTTPS browser| CF --> APP
  FT -->|HTTPS PWA /technician| CF
  COL -->|HTTPS bearer token<br/>/api/collector/v1/*| CF
  WGA -->|HTTPS bearer token<br/>/api/provisioner/v1/jobs| CF
  RTR -->|one-time bootstrap token<br/>/api/router/v1/wireguard-bootstrap/:id| CF
  COL -->|ICMP / SNMP GET| RTR
  WGA -->|SNMPv3 GET over WireGuard| RTR
  RTR -. WireGuard tunnel .- WGA
  APP --- DB
  DB -->|hourly snapshot| BK
```

| Actor | How they connect | Authentication |
|---|---|---|
| Staff (browser) | Operator console at `/` and the admin pages | Username and password, then an `__Host-nocx_session` cookie |
| Field technician | `/technician` PWA, read-only | Same session cookie |
| Collector agent | Pulls targets and pushes samples under `/api/collector/v1/*` | Bearer token plus `X-Collector-Id`, per-collector hashed credential |
| WireGuard provisioner | Polls jobs and reports peers and metrics at `/api/provisioner/v1/jobs` | Bearer token, hashed in `wireguard_provisioners.token_hash` |
| Router (MikroTik) | Fetches its RouterOS bootstrap script | Single-use router token, hashed in `wireguard_enrollments.router_token_hash` |
| Customer | `/customer` portal | **Disabled.** Requests are redirected to `/login`, and the API returns `410 Gone` |

## 1.3 Logical architecture

```mermaid
flowchart TB
  subgraph Browser
    SPA[Operator console<br/>app/page.tsx]
    PAGES[Auth & admin pages<br/>/login /staff /roles ...]
    PWA[Technician PWA + service worker]
  end

  subgraph Node["Node 24 process (runtime/server.mjs)"]
    HTTP[HTTP adapter<br/>header hygiene, 2 MB body cap,<br/>static assets, /_health]
    subgraph Worker["Worker bundle (dist/server/index.js)"]
      EDGE[worker/index.ts<br/>rate limit · security headers ·<br/>auth gates · collector auth]
      ROUTER[App Router<br/>RSC pages + 78 route handlers]
      LIB[Domain libs<br/>access-control, site-scope,<br/>wireguard-*, metric-contract,<br/>incident-recovery, exports]
      ORM[Drizzle ORM / raw SQL]
      CRON["scheduled()<br/>rollups + counter cleanup"]
    end
    ADAPTER[SqliteD1 adapter<br/>node:sqlite]
  end
  FILE[(/var/lib/nocx/nocx.sqlite<br/>WAL)]

  SPA & PAGES & PWA -->|fetch JSON| HTTP --> EDGE --> ROUTER --> LIB --> ORM --> ADAPTER --> FILE
  HTTP -->|hourly timer| CRON --> ORM
```

The application was first built for **Cloudflare Workers with D1**:
`dist/server/wrangler.json` declares a D1 binding named `DB` and
`compatibility_flags: ["nodejs_compat"]`. In production the same worker bundle
runs on a VPS. `runtime/server.mjs` gives it the Worker interface
(`fetch(request, env, ctx)` and `scheduled()`), and `runtime/sqlite-d1.mjs` stands
in for the D1 binding over a local SQLite file. The application code didn't need
any changes for this.

## 1.4 Technology stack

| Layer | Technology | Evidence |
|---|---|---|
| UI framework | React with Server Components, App Router conventions (`app/**/page.tsx`, `route.ts`, `layout.tsx`) | Region markers in the bundles |
| Meta-framework / build | **vinext** (Vite-based Next.js implementation) with `@vitejs/plugin-rsc` | `vinext-server.json`, `__vite_rsc_assets_manifest.js`, `__VINEXT_LAZY_CHUNKS__` |
| Styling | Plain CSS per module (`app/*.css`), Inter variable font, light/dark theme | `dist/client/assets/*.css`, `inter-*.woff2`, `theme-toggle.tsx` |
| Icons | Lucide icon set (inferred from chunk names such as `circle-alert`, `radio-tower`) | `dist/client/assets/` |
| ORM | Drizzle ORM (`drizzle-orm/d1`) plus hand-written SQL for performance- and integrity-critical paths | `db/schema.ts`, `db/index.ts` regions, `dist/.openai/drizzle/` |
| Database | SQLite through `node:sqlite` `DatabaseSync` | `runtime/sqlite-d1.mjs` |
| Runtime | Node.js 24.22.2 (pinned) | `deploy/systemd/nocx.service` |
| Reverse proxy / TLS | nginx with Let's Encrypt, behind Cloudflare | `deploy/nginx/` |
| Backups | restic over SFTP, scheduled by systemd timers | `deploy/scripts/nocx-backup.py`, `deploy/systemd/` |
| Field agents | Python 3.10+ standard library only; `wg`, `ip`, `ping` and `snmpget` on the host | `dist/client/*.py`, `nocx-wireguard-install.sh` |

## 1.5 Key data flows

### Monitoring loop (availability → incident → customer impact)

```mermaid
sequenceDiagram
  autonumber
  participant C as Collector agent
  participant API as /api/collector/v1
  participant DB as SQLite
  participant UI as Operator console
  C->>API: GET device-targets (Bearer + X-Collector-Id)
  API-->>C: targets [{deviceId, address, profile...}]
  loop every poll cycle
    C->>C: ICMP ping / SNMP GET
    C->>API: POST availability {deviceId, observedAt, online, latencyMs, packetLossPct}
    API->>DB: insert availability_samples, update devices/collectors
    alt 3 consecutive offline samples within 180 s
      API->>DB: insert incidents + notifications
      API->>DB: upsert service_incident_impacts (via service_dependencies)
    else online sample after open incident
      API->>DB: resolve incident, close impacts
    end
    C->>API: POST metrics {schemaVersion:"1.0", samples[≤100]}
    API->>DB: insert metric_samples + ingestion_receipts
  end
  UI->>API: GET /api/platform/operations (every 15 s)
  API-->>UI: devices, health, counts, checkedAt
```

### WireGuard self-service onboarding

```mermaid
sequenceDiagram
  autonumber
  participant Op as Operator (VPN Access / Device Onboarding)
  participant API as NOC-X API
  participant P as Provisioning agent (VPS hub)
  participant R as MikroTik router
  Op->>API: POST /api/platform/wireguard-onboarding (hostname, vendor, site, router public key)
  API->>API: wireguard_enrollments status=queued
  P->>API: GET /api/provisioner/v1/jobs
  API-->>P: queued jobs + reserved addresses
  P->>P: allocate tunnel IP, add peer to wg interface
  P->>API: POST action=provisioned {address, serverPublicKey, endpoint}
  API->>API: create devices row + network_monitoring_registrations (pending), status=waiting_router
  R->>API: GET /api/router/v1/wireguard-bootstrap/:id (router token)
  API-->>R: RouterOS script (address, peer, route, ICMP + SNMPv3 rules)
  P->>API: POST action=observe {handshakeAgeSeconds, online}
  API->>API: handshake ≤ 180 s ⇒ status=monitoring_active, registration enabled
  P->>API: POST action=metrics (SNMPv3 samples, ≤20)
```

## 1.6 Scale and limits built into the code

| Limit | Value | Where |
|---|---|---|
| Request body (adapter) | 2 MB | `runtime/server.mjs` |
| Availability payload | 2 KB | `availability/route.ts` |
| Metric batch | 100 samples per request (the agent sends 20) | `metrics/route.ts` |
| Provisioner job list | 500 active enrollments per hub | `provisioner/v1/jobs` |
| API rate | 120 req/min per client IP (`/api/platform`, `/api`); 600 req/min (`/api/collector`, `/api/provisioner`) | `worker/index.ts` |
| Session | 8 h absolute, 30 min idle | `lib/local-auth.ts` |
| Freshness | Device evidence older than 180 s is shown as `unknown` | `live-operations.ts`, `availability-incident.ts` |
| Database export | 1 MB per table and 100 000 rows (essential export); 24 h lease (full export) | `lib/essential-export.ts`, `lib/full-export.ts` |
