# 4. API Reference

All endpoints return JSON unless noted. Errors use `{"error": "<message>"}` and
standard status codes: `400` invalid input, `401` not authenticated, `403`
forbidden or bad origin, `409` precondition changed, `410` disabled, `413` too
large, `422` validation failed, `429` rate limited, `503` temporarily unavailable.

State-changing staff requests need the session cookie, `Origin:
https://<production-domain>` and `Content-Type: application/json`. Most write
endpoints take a JSON body with an `action` field (see backend doc §3.8).

**Columns.** *Write perm* is the permission `authorizeRequest` checks for
POST/PATCH. *Read perm* is `platform.read` plus the module requirement from
`lib/role-access.ts`. *Scoped* means assigned-site users may call GET.

## 4.1 Authentication (`/api/auth`)

| Endpoint | Methods | Description |
|---|---|---|
| `/api/auth/login` | POST | `{username, password}` → sets the session cookie. Returns `{ok, mustChangePassword}`. Rate limited per IP and per username |
| `/api/auth/logout` | POST | Revokes the session and clears the cookie |
| `/api/auth/session` | GET | `{authenticated, username, displayName, role, mustChangePassword}` |
| `/api/auth/change-password` | POST | `{currentPassword, newPassword}`. Rotates the credential version, revokes other sessions and issues a new cookie |
| `/api/auth/owner-setup` | GET, POST | GET: setup availability. POST `{setupCode, username, password}` creates the owner credential once |

## 4.2 Platform API (`/api/platform`): staff session

| Resource | Methods | Read perm (module) | Write perm | Scoped | Purpose |
|---|---|---|---|---|---|
| `access` | GET | platform.read | — | ✔ | Current identity, permissions, site scope |
| `role-definitions` | GET | platform.read | — | ✔ | Role catalogue |
| `staff` | GET, POST | users.manage | users.manage | | List, create and update staff |
| `customer-access` | GET, POST | users.manage | users.manage | | **410 at the edge** (customer portal deferred) |
| `operations` | GET | platform.read | — | ✔ | Live snapshot: devices, health reasons, interfaces, counts, `checkedAt` |
| `onboarding-summary` | GET | platform.read | — | | Onboarding pipeline summary |
| `search` | GET | platform.read | — | ✔ | Global search |
| `device-statistics` | GET | devices.read | — | ✔ | Per-device statistics from samples and rollups |
| `device-edit` | GET, POST | platform.admin | platform.admin | | Edit device attributes |
| `device-fleet-onboarding` | GET, POST | devices.read | platform.admin | | Fleet onboarding status; `rotate_collector_token`, `update_device_site` |
| `device-intake` | GET, PATCH, POST | platform.admin | platform.admin | | Governed onboarding chain (about 27 actions) |
| `mikrotik-onboarding` | GET, POST | platform.admin | platform.admin | | MikroTik onboarding status and actions |
| `mikrotik-discovery` | GET, POST | platform.admin | platform.admin | | SNMP range discovery and candidate approval |
| `cudy-pilot` | GET, POST | platform.admin | platform.admin | | Cudy range discovery and registration |
| `wireguard-onboarding` | GET, POST | platform.admin | platform.admin | | Hubs, enrollments, router bootstrap, admin VPN clients, revocation |
| `discovery-evidence` | GET, POST | platform.admin | platform.admin | | Discovery scopes, evidence, topology dependencies |
| `commissioning` | GET, PATCH, POST | platform.admin | platform.admin | | Commissioning plans, burn-in, approval |
| `commissioning-rehearsals` | GET, POST | platform.admin | platform.admin | | Rehearsals with synthetic data |
| `credentials` | GET, POST | platform.admin | platform.admin | | Credential references, rotation and validation evidence (never secret values) |
| `integrations` | GET | platform.admin | — | | Collectors, data sources, monitoring profiles |
| `automation` | GET, PATCH, POST | platform.admin | platform.admin | | Runbooks (network writes disabled) |
| `sites` | GET, POST | platform.read | platform.admin | ✔ | Sites, contacts, escalation rules, maintenance windows, device assignment |
| `site-reports` | GET | platform.read | — | ✔ | Availability and quality by site |
| `customer-directory` | GET, POST | platform.read | platform.admin | ✔ | Customers |
| `customer-services` | GET, POST | platform.read | platform.admin | ✔ | Customer services and lifecycle |
| `service-mappings` | GET, PATCH, POST | platform.read | platform.admin | ✔ | Service ↔ device dependencies, archive |
| `incident-workflow` | GET, POST | platform.read | incidents.manage | ✔ | Incidents, notes, acknowledge, resolve |
| `correlation` | GET | incidents.manage / platform.admin | — | | Event correlation |
| `major-incidents` | GET, PATCH, POST | incidents.manage / platform.admin | platform.admin | | Major incident command |
| `service-communications` | GET, PATCH, POST | incidents.manage / platform.admin | platform.admin | | Customer communications (external delivery disabled) |
| `restoration` | GET, PATCH, POST | incidents.manage / platform.admin | platform.admin | | Restoration validation and evidence |
| `reviews` | GET, PATCH, POST | incidents.manage / platform.admin | platform.admin | | Post-incident reviews and corrective actions |
| `problems` | GET, PATCH, POST | incidents.manage / platform.admin | platform.admin | | Problem records and known errors |
| `handovers` | GET, PATCH, POST | incidents.manage / platform.admin | platform.admin | | Shift handovers |
| `on-call` | GET, PATCH, POST | incidents.manage / platform.admin | platform.admin | | Duty schedule and escalations |
| `knowledge` | GET, PATCH, POST | platform.read | platform.admin | | Knowledge articles and revisions |
| `field-work` | GET, PATCH, POST | telemetry.read | platform.admin | | Field work orders |
| `changes` | GET, PATCH, POST | changes.approve / platform.admin | platform.admin | | Change requests and maintenance |
| `telemetry-evidence` | GET | telemetry.read | — | | Raw telemetry explorer |
| `baseline-evidence` | GET | telemetry.read | — | | Performance baselines |
| `alert-policies` | GET | telemetry.read | — | | Alert policies |
| `assets` | GET | telemetry.read | — | | Asset and firmware lifecycle |
| `ipam` | GET | telemetry.read | — | | IP address management |
| `circuits` | GET, PATCH, POST | telemetry.read | platform.admin | | Provider circuits (`verify`) |
| `security` | GET | audit.read | — | | Audit and security events |
| `status` | GET | audit.read | — | | Platform status |
| `resilience` | GET | audit.read | — | | Backup, restore and failure exercises |
| `readiness` | GET | audit.read | — | | Production readiness gates |
| `release-assurance` | GET | audit.read | — | | Release evidence |
| `data-lifecycle` | GET | audit.read | — | | Retention policies |
| `migration-export` | POST | Owner/Admin, unrestricted scope, password re-entry | | | Essential SQL export |
| `migration-transfer` | GET, POST | Owner/Admin, unrestricted scope, password re-entry | | | Full chunked export (`start`/`next`/`ack`/`finish`/`cancel`) |

Note: for many write operations the handler first checks `platform.read`, then
checks the stronger permission (`platform.admin`, `incidents.manage`) for the
specific action. The table shows the stronger one.

## 4.3 Notifications

| Endpoint | Methods | Description |
|---|---|---|
| `/api/notifications` | GET | Notification feed (`platform.read`, scoped) |
| | PATCH | Mark all as read |
| | POST | Acknowledge the incident behind a notification (`incidents.manage`). Writes `incident_acknowledgements` and audit |

## 4.4 Collector API (`/api/collector/v1`): `Authorization: Bearer` + `X-Collector-Id`

| Endpoint | Methods | Description |
|---|---|---|
| `device-targets` | GET | Devices to poll |
| `monitoring-targets` | GET, POST | Monitoring registrations |
| `cudy-targets` | GET | Cudy WireGuard targets |
| `availability` | POST | `{deviceId, collectorId, observedAt, online, latencyMs, packetLossPct, handshakeAgeSeconds, collectorVersion}` |
| `metrics` | POST | `{collectorId, schemaVersion:"1.0", samples:[{deviceId, metricKey, observedAt, value, unit, ...}]}`, at most 100 samples |
| `cudy-discovery-jobs` | GET, POST | Discovery feed and results `{scopeId, results}` |
| `mikrotik-discovery-jobs` | GET, POST | Same, for MikroTik over SNMP |
| `onboarding-permits` | GET | Runtime permits for governed onboarding |
| `onboarding-executions` | POST | Execution receipts |
| `monitoring-poll-permits` | GET, POST | Bounded-poll permits / acknowledgements |
| `monitoring-poll-preflight` | POST | Preflight attestation |
| `monitoring-poll-execution-requests` | POST | Request to execute |
| `monitoring-poll-permit-consumptions` | POST | Consume the permit |
| `monitoring-poll-execution-starts` | POST | Execution started |
| `monitoring-poll-operation-receipts` | POST | Per-operation results (digests only; no raw payloads or secrets) |
| `mikrotik` | GET, POST | MikroTik pilot (operator session with `platform.read`, used by the MikroTik Pilot UI) |

## 4.5 Provisioner and router API

| Endpoint | Methods | Auth | Description |
|---|---|---|---|
| `/api/provisioner/v1/jobs` | GET | Hub bearer token | Active enrollments, reserved addresses, SNMPv3 credentials for active MikroTiks |
| | POST | Hub bearer token | `action` = `sync_inventory`, `provisioned`, `observe`, `metrics`, `failed`, `revoked` |
| `/api/router/v1/wireguard-bootstrap/:id` | GET, POST | Router bootstrap token | GET returns a `text/plain` RouterOS script, or `202 WAIT` |
| `/api/router/v1/:deviceId/scripts/install` | GET | — | **Disabled.** Always returns an error |

## 4.6 Customer API

| Endpoint | Status |
|---|---|
| `/api/customer/overview` | Implemented (`customer-scope.ts`, `customer_memberships`), but the edge returns **410 Gone** |

## 4.7 Infrastructure

| Endpoint | Description |
|---|---|
| `/_health` | `{"status":"ok"}`, answered by the Node adapter without touching the worker or DB |
| `/_vinext/image` | Image optimisation route |
