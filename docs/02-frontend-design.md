# 2. Frontend Design

## 2.1 Structure

The frontend uses App Router conventions and is built with vinext (Vite plus React
Server Components). Server components render the HTML shell. Every interactive
screen is a client component (`registerClientReference` in the server bundle),
hydrated from chunks in `dist/client/assets/`.

```
app/
├── layout.tsx                  Root layout (fonts, theme, metadata)
├── page.tsx                    "/" — the operator console (single-page app)
├── workspace-navigation.ts     Workspace → module map, labels, descriptions
├── live-operations.ts          useLiveOperations() hook shared by live modules
├── operational-ui.tsx, summary-card.tsx, role-guide.tsx, theme-toggle.tsx
├── notification-center.tsx, global-search.tsx
├── <module>.tsx / <module>.css ~70 feature modules (see 2.4)
├── auth-form.tsx, auth-shell.tsx  Shared sign-in / setup form shell
├── login/ logout/ change-password/ owner-setup/   Authentication pages
├── staff/ roles/               Staff management and the role reference
├── migration/                  Database transfer / export page
├── technician/                 Field technician PWA (layout + page + css)
└── customer/ customer-access/  Customer portal (disabled at the edge)
lib/ (client-side)              role-access, site-scope-policy, staff-hierarchy,
                                operator-request-access, site-assignment-state,
                                wireguard-client, wireguard-policy, device-attention,
                                operational-evidence
```

## 2.2 Pages (routes that render HTML)

| Path | Purpose | Access gate (edge, `worker/index.ts`) |
|---|---|---|
| `/` | Operator console | Must change password → `/change-password`; no `platform.read` → `/login` |
| `/technician` | Mobile read-only field view (PWA) | Same as `/` |
| `/staff` | Create, suspend and reset staff accounts; assign roles and site scope | Same as `/`; the API also requires `users.manage` |
| `/roles` | The role catalogue with responsibilities and limits | Same as `/` |
| `/login` | Username and password sign-in | Public |
| `/logout` | Revokes the session and clears the cookie | Public |
| `/change-password` | Required after a temporary password; voluntary otherwise | Session |
| `/owner-setup` | One-time bootstrap of the Platform Owner credential with a setup code | Public, only while `NOCX_OWNER_SETUP_TOKEN` is set and not expired |
| `/migration` | Operator-driven database export and transfer | API requires `platform.admin` |
| `/customer`, `/customer-access` | Customer portal | **Disabled:** 302 redirect to `/login` |

## 2.3 The operator console (`/`)

### Layout and navigation

The console is a single client component with a sidebar, a top bar (global search,
notifications, theme toggle, identity) and one main panel. The active module is
held in React state and mirrored to the URL hash (`/#/devices`, `/#/incidents` and
so on), so browser back/forward and deep links work (`hashchange` and `popstate`
listeners, `history.pushState`).

Modules are grouped into **seven workspaces**. Each workspace has *core* modules,
which are always shown, and *tools*, which are shown when the user expands
"advanced navigation" or deep-links to one:

| Workspace | Core modules | Tools |
|---|---|---|
| **Overview** | Command Center, Fleet Workbench | — |
| **Network** | Devices, Sites, Monitoring, Topology, Performance, Device Onboarding, VPN Access | Assets, IPAM, Circuits, Firmware, Baselines, Telemetry Explorer, Discovery & Dependencies, Monitoring Profiles, MikroTik Onboarding |
| **Incidents** | Incidents, Alerts, On Call, Handover | Correlation, Major Incidents, Communications, Restoration, Problems |
| **Customers** | Customers, Field Work | — |
| **Changes** | Changes, Maintenance | Automation, Simulation Lab |
| **Reports** | Reports, Site Reports, Knowledge | Reviews |
| **Settings** | Administration, Collectors, Data Sources | Security, Platform, Provisioning, Monitoring Assurance, Alert Policies, Data Lifecycle, Platform Resilience, Production Readiness, Commissioning, Credential Assurance, Release Assurance, Commissioning Intake, Commissioning Rehearsal, Cudy Stability Pilot, MikroTik Pilot, Copilot |

Before switching modules, `navigate(label)` calls `canAccessModule(permissions,
slug, siteScope)`. A module the user's role can't open shows a notice ("Your role
cannot open this module.") instead of loading. The same permission map
(`lib/role-access.ts`) runs on the server, so hiding a module in the UI is a
convenience and not the security boundary.

The Command Center shows `OperationsCenter` to technical roles and
`FleetWorkbench` to everyone else, and adds a banner for assigned-site
(site-scoped) users.

### Public read-only mode

`/api/platform/access` reports `publicReadOnly: true` when the signed-in role is
named "Public viewer". None of the seeded roles has that name, so this path is
only active if such a role is added. In that mode the console wraps
`window.fetch`. Any non-GET call to `/api/*` is answered locally with a synthetic
`401`, and the user sees "Public access is read-only". The shell carries
`data-access-mode="public-read-only"` so styles can tell the two modes apart.

## 2.4 Module catalogue

Each module is a separate client component, lazily loaded, with its own CSS. The
table lists the API resources each one calls (taken from the bundle's `fetch`
calls).

| Module (UI label) | Component / file | API resources |
|---|---|---|
| Command Center | `operations-center.tsx` / `FleetWorkbench` | `operations`, `onboarding-summary` |
| Fleet Workbench | `fleet-workbench.tsx` | `operations` (via `useLiveOperations`) |
| Devices | `live-inventory.tsx`, `device-inventory-list.tsx`, `device-editor.tsx`, `device-statistics.tsx`, `device-site-assignment.tsx` | `operations`, `device-edit`, `device-statistics`, `sites` |
| Sites | `site-management.tsx` | `sites` |
| Site Reports | `site-reporting.tsx` | `site-reports` |
| Monitoring | `live-monitoring.tsx` | `operations` |
| Topology | `live-topology.tsx` | `operations` |
| Performance | `live-performance.tsx` | `operations` |
| Device Onboarding | `device-onboarding.tsx`, `wireguard-onboarding.tsx` | `wireguard-onboarding`, `device-fleet-onboarding`, `mikrotik-discovery`, `cudy-pilot` |
| VPN Access | `vpn-access.tsx` | `wireguard-onboarding` |
| Assets / Firmware | `assets.tsx`, `firmware.tsx` | `assets` |
| IPAM | `ipam.tsx` | `ipam` |
| Circuits | `circuits.tsx` | `circuits` |
| Baselines | `baseline-management.tsx` | `baseline-evidence` |
| Telemetry Explorer | `telemetry-explorer.tsx` | `telemetry-evidence` |
| Discovery & Dependencies | `discovery-dependencies.tsx` | `discovery-evidence` |
| Monitoring Profiles / Monitoring Assurance / Data Sources | `monitoring-profiles.tsx`, `monitoring-assurance.tsx`, `integrations.tsx` | `integrations` |
| MikroTik Onboarding | `mikrotik-onboarding.tsx` | `mikrotik-onboarding` |
| MikroTik Pilot | `mikrotik-pilot.tsx` | `/api/collector/v1/mikrotik` |
| Incidents / Alerts | `live-alerts-incidents.tsx`, `incident-actions.tsx` | `incident-workflow` |
| On Call | `on-call.tsx` | `on-call` |
| Handover | `handover.tsx` | `handovers` |
| Correlation | `event-correlation.tsx` | `correlation` |
| Major Incidents | `major-incidents.tsx` | `major-incidents` |
| Communications | `service-communications.tsx` | `service-communications` |
| Restoration | `restoration-assurance.tsx` | `restoration` |
| Problems | `problems.tsx` | `problems` |
| Reviews | `postmortems.tsx` | `reviews` |
| Customers | `customers.tsx`, `customer-directory.tsx`, `service-lifecycle.tsx`, `service-mapping-form.tsx`, `archived-services.tsx` | `customer-directory`, `customer-services`, `service-mappings` |
| Field Work | `field-work.tsx` | `field-work` |
| Changes / Maintenance | `changes.tsx`, `maintenance.tsx` | `changes` |
| Automation | `automation.tsx` | `automation` |
| Simulation Lab | `simulation-lab.tsx` | — (works on synthetic data) |
| Reports | `reports.tsx` | `operations`, `customer-services` |
| Knowledge | `knowledge.tsx` | `knowledge` |
| Administration | `administration.tsx`, `operator-access.tsx` | `access`, `integrations`, `security` |
| Collectors | `collector-management.tsx`, `collector-credentials.tsx` | `integrations`, `device-fleet-onboarding` |
| Security | `security.tsx` | `security` |
| Platform | `platform.tsx` | `status` |
| Provisioning | `provisioning.tsx` | `customer-services` |
| Alert Policies | `alert-policies.tsx` | `alert-policies` |
| Data Lifecycle | `data-lifecycle.tsx` | `data-lifecycle` |
| Platform Resilience | `platform-resilience.tsx` | `resilience` |
| Production Readiness | `production-readiness.tsx` | `readiness` |
| Commissioning | `device-commissioning.tsx` | `commissioning` |
| Commissioning Intake | `device-intake.tsx` | `device-intake` |
| Commissioning Rehearsal | `commissioning-rehearsal.tsx` | `commissioning-rehearsals` |
| Credential Assurance | `credential-assurance.tsx` | `credentials` |
| Release Assurance | `release-assurance.tsx` | `release-assurance` |
| Cudy Stability Pilot | `cudy-stability-pilot.tsx` | `cudy-pilot` |
| Copilot | `copilot.tsx` | `correlation`, `knowledge`, `reviews` |
| (shell) notifications, search | `notification-center.tsx`, `global-search.tsx` | `/api/notifications`, `search`, `access` |

"API resources" means `/api/platform/<resource>` unless a full path is given.

## 2.5 Data fetching and state

- **No client-side state library.** Each module keeps its own React state and
  fetches JSON from the REST API with `fetch(..., { cache: "no-store" })`.
- **Polling, not push.** The live hook `useLiveOperations()` refreshes
  `/api/platform/operations` every **15 s**. Most other modules reload every
  **30 s**. Polling skips cycles while `document.visibilityState === "hidden"`,
  and several modules have a pause control. There are no WebSockets or SSE.
- **Snapshot validation.** `useLiveOperations` rejects out-of-order or
  future-dated snapshots: `checkedAt` must not be more than 60 s ahead of the
  server `Date` header (5 min if that header is missing), and must not be older
  than the last accepted snapshot. Late responses from earlier requests are
  dropped by sequence number.
- **Client-side staleness.** Devices whose `lastSeenAt` is more than 180 s old
  are shown as `unknown`, with their metrics blanked, even if the server snapshot
  still says otherwise. Operators never see stale health as if it were current.
- **Theme.** Light and dark, stored in `localStorage["nocx-theme"]`.
- **Notifications.** `notification-center.tsx` polls `/api/notifications`
  (GET), marks items read (PATCH) and acknowledges incidents (POST).

## 2.6 Technician PWA (`/technician`)

- A separate layout (`app/technician/layout.tsx`) with the manifest
  `technician.webmanifest`: standalone display, portrait, start URL and scope
  `/technician`.
- Read-only. It uses `/api/platform/operations` and
  `/api/platform/device-fleet-onboarding`.
- The service worker `technician-sw.js` (cache `nocx-field-v2`) pre-caches the
  shell. Navigations are network-first with a cached fallback, so the last
  loaded view still opens without a signal. Scripts, styles, fonts and images
  are cache-first. Older `nocx-field-*` caches are deleted on activation.

## 2.7 Static and downloadable client assets

| File | Purpose |
|---|---|
| `assets/*.js`, `*.css`, `*.woff2` | Content-hashed bundles, served `immutable` for a year |
| `nocx-wireguard-install.sh` | Root installer for the WireGuard provisioning agent on a Linux hub. It downloads `nocx-wireguard-agent.py` from the same origin and refuses redirects |
| `nocx-wireguard-agent.py` | Outbound-only provisioning and SNMPv3 metrics agent (see backend doc §3.6) |
| `cudy-discovery-agent.py` | Collector agent: discovery jobs, availability and metric polling |
| `nocx-qrcode.js` | QR rendering for WireGuard client configs (VPN Access) |
| `technician-sw.js`, `technician.webmanifest`, `technician-icon.svg` | PWA |

## 2.8 Accessibility and UX conventions seen in the code

- A skip link to `#main-content`, and the `dialog-open` body class for modal focus
  handling.
- Every workspace module has a one-line description
  (`workspaceDescriptions`), shown as the page subtitle.
- Friendlier labels for a few modules ("Command Center" → "Overview",
  "Administration" → "Settings", "Device Onboarding" → "Add device").
- Error states use plain-language messages that come from the API's `error`
  field.
