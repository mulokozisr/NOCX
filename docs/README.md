# NOC-X System Documentation

NOC-X is a network operations center (NOC) platform for an ISP or managed-network
operator. Staff use it to monitor routers and customer services, handle incidents,
onboard new devices over WireGuard, and keep audit evidence for every operational
decision. It runs in production on a public HTTPS domain, referred to in these
documents as `<production-domain>`.

This documentation describes the system as deployed (release `20261124-redesign`).
The page and API source isn't in this repository, only the compiled build
(`dist/`), so everything here was worked out from that build. The sources were:

- the server bundle `dist/server/index.js`, which isn't minified and keeps
  `//#region <source-file>` markers for every original source file,
- the SSR bundle `dist/server/ssr/` (the client components),
- the 90 Drizzle SQL migrations in `dist/.openai/drizzle/`,
- the runtime, deployment and agent files (`runtime/`, `deploy/`, `dist/client/*.py`).

Where a statement is an inference rather than something read directly from code,
the text says so.

## Documents

| # | Document | What it covers |
|---|---|---|
| 1 | [System overview](01-system-overview.md) | Purpose, context, architecture, technology stack, main data flows |
| 2 | [Frontend design](02-frontend-design.md) | Pages, the operator console's workspace navigation, modules, data fetching, technician PWA |
| 3 | [Backend design](03-backend-design.md) | Request pipeline, authentication, RBAC and site scoping, collector and provisioner protocols, background jobs, domain logic |
| 4 | [API reference](04-api-reference.md) | All 78 HTTP endpoints, with methods, callers and required permissions |
| 5 | [Database design](database/database-design.md) | Domain model, ER diagrams, integrity rules, triggers, migrations, retention |
| 5a | [Data dictionary](database/data-dictionary.md) | Every table and column (generated from the migrations) |
| 6 | [Security design](06-security-design.md) | Trust boundaries, controls by layer, secrets handling |
| 7 | [Deployment and operations](07-deployment-and-operations.md) | VPS layout, systemd, nginx, backups, release and rollback |
| 8 | [Design review](08-design-review.md) | Strengths, risks and recommendations |

## System at a glance

| Aspect | Summary |
|---|---|
| Users | NOC staff in 7 roles (Platform Owner to Support Agent); field technicians on a mobile PWA. The customer portal exists in the code but is switched off. |
| Frontend | React app on the App Router (vinext, a Vite implementation of Next.js). A single-page operator console with 56 modules in 7 workspaces, plus 10 standalone pages |
| Backend | 78 route handlers inside one Cloudflare-Worker-style `fetch` handler, run on Node 24 by a small HTTP adapter |
| Database | SQLite (WAL mode) behind a D1-compatible adapter. 135 tables, 322 indexes, 412 triggers. Drizzle ORM plus raw SQL |
| Field agents | Python collectors (ICMP and SNMP polling, discovery) and a WireGuard provisioning agent, all making outbound HTTPS calls only |
| Hosting | One VPS: Cloudflare → nginx (TLS) → Node on `127.0.0.1:3000` → SQLite file |
| Backups | Hourly restic snapshots, encrypted and sent off-server over SFTP; weekly check and prune |
