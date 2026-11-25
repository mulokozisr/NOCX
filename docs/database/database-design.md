# 5. Database Design

## 5.1 Overview

| Property | Value |
|---|---|
| Engine | SQLite 3 through `node:sqlite` (D1-compatible adapter). Built for Cloudflare D1 originally |
| File | `/var/lib/nocx/nocx.sqlite` (owner `nocx`, mode 600) |
| Mode | WAL, `synchronous=FULL`, `foreign_keys=ON`, `busy_timeout=5000` |
| Schema management | Drizzle Kit migrations, `dist/.openai/drizzle/0000 … 0089` (90 files) |
| Size of schema | 135 tables · 322 explicit indexes · 412 triggers |
| Keys | Application-generated `TEXT` primary keys (UUIDs or semantic prefixes) |
| Time | ISO-8601 `TEXT` (default `CURRENT_TIMESTAMP`). The export lock uses Unix epoch integers |
| JSON | Stored as `TEXT` (`roles.permissions`, `*.evidence`, `*.metadata`, `*.snapshot`, `allowed_operations`, …) and read with `json_each` where needed |
| Booleans | `INTEGER` 0/1. Safety and capability flags default to `0` |

The complete column-level reference is in the [data dictionary](data-dictionary.md).

## 5.2 Domain map

The 135 tables fall into nine domains:

```mermaid
flowchart TB
  subgraph IAM["Identity, access & audit (12)"]
    roles --- operators --- local_credentials
    operators --- local_sessions
    operators --- operator_site_access
    audit_events
  end
  subgraph CSS["Customers, sites & services (10)"]
    customers --- network_sites --- customer_services
    customer_services --- service_dependencies
  end
  subgraph INV["Network inventory & topology (6)"]
    devices --- topology_dependencies
    devices --- network_circuits
  end
  subgraph TEL["Collectors & telemetry (11)"]
    collectors --- availability_samples
    collectors --- metric_samples --- metric_rollups
    network_monitoring_registrations
  end
  subgraph WG["WireGuard & router onboarding (15)"]
    wireguard_provisioners --- wireguard_enrollments
    device_intake_batches --- device_intake_candidates
    credential_references
  end
  subgraph ITSM["Incident, problem & service mgmt (17)"]
    incidents --- major_incident_records
    incidents --- problem_records
    incidents --- incident_reviews
  end
  subgraph OPS["Operations workflow (12)"]
    shift_handovers
    field_work_orders
    change_requests
    knowledge_articles
  end
  subgraph GOV["Commissioning & governed onboarding (45)"]
    device_onboarding_waves --- device_onboarding_windows
  end
  subgraph ASR["Platform assurance (7)"]
    backup_runs --- restore_exercises
    readiness_decisions
  end
  network_sites --- devices
  devices --- availability_samples
  devices --- incidents
  service_dependencies --- devices
  wireguard_enrollments --- devices
  device_intake_candidates --- GOV
```

## 5.3 Core entity-relationship model

### Identity and access

```mermaid
erDiagram
  roles ||--o{ operators : "role_id"
  operators ||--o| local_credentials : "operator_id (PK)"
  operators ||--o{ local_sessions : "operator_id"
  operators ||--o{ operator_sessions : "operator_id (legacy)"
  operators ||--o{ operator_site_access : "operator_id"
  network_sites ||--o{ operator_site_access : "site_id"
  customers ||--o{ customer_memberships : "customer_id"

  roles { text id PK  text name UK  text permissions "JSON array" }
  operators { text id PK  text email UK  text display_name  text role_id FK  text status  text site_scope_mode "all|assigned"  text access_revision }
  local_credentials { text operator_id PK  text username UK "NOCASE"  text password_hash "scrypt-v1$salt$hash"  int must_change_password  int version }
  local_sessions { text id PK  text operator_id FK  text token_hash UK "SHA-256"  int credential_version  text expires_at  text last_seen_at  text revoked_at }
  operator_site_access { text operator_id PK  text site_id PK  text granted_by }
  audit_events { text id PK  text actor_email  text action  text resource_type  text resource_id  text outcome  text request_id  text metadata }
```

- `local_sessions.credential_version` must equal `local_credentials.version`, so
  rotating a password ends every older session.
- `audit_events` has no foreign keys on purpose. It records actors by email and
  resources by type and id, so audit rows outlive the records they describe.

### Customers, sites, services and inventory

```mermaid
erDiagram
  customers ||--o{ customer_services : "customer_id"
  network_sites ||--o{ customer_services : "site_id"
  network_sites ||--o{ devices : "site_id"
  network_sites ||--o{ site_alert_contacts : ""
  network_sites ||--o{ site_escalation_rules : ""
  site_alert_contacts ||--o{ site_escalation_rules : "contact_id"
  network_sites ||--o{ site_maintenance_windows : ""
  devices ||--o{ site_assignment_history : ""
  network_sites ||--o{ site_assignment_history : ""
  customer_services ||--o{ service_dependencies : "service_id"
  devices ||--o{ service_dependencies : "device_id"
  customer_services ||--o{ service_mapping_history : "immutable"
  customer_services ||--o{ service_incident_impacts : ""
  incidents ||--o{ service_incident_impacts : ""
  devices ||--o{ topology_dependencies : "upstream / downstream"
  discovery_evidence ||--o{ topology_dependencies : "source_evidence_id"
  devices ||--o{ network_circuits : ""

  customers { text id PK  text account_number  text name  text service_status  text sla_tier }
  network_sites { text id PK  text name  text customer_id  text region  text status "active|archived"  text timezone }
  customer_services { text id PK  text customer_id FK  text site_id FK  text service_code  text plan_name  text access_type  text endpoint_ip  text lifecycle_state  int sla_target_bps }
  devices { text id PK  text hostname  text vendor  text model  text management_ip  text site "legacy name"  text site_id FK  text status  text source  text last_seen_at }
  service_dependencies { text id PK  text service_id FK  text device_id FK  text interface_name  text dependency_role  text status }
  service_incident_impacts { text id PK  text service_id FK  text incident_id FK  text impact_state  text impact_type  text started_at  text ended_at }
```

`network_sites.customer_id` has no declared FK, but trigger
`site_customer_requires_service_consistency` and the service triggers enforce the
relationship (§5.4). `devices.site` is a legacy text name kept next to
`site_id`, and separate triggers validate it.

### Telemetry

```mermaid
erDiagram
  collectors ||--o{ collector_credentials : ""
  collectors ||--o{ collector_leases : ""
  collectors ||--o{ collector_queue_checkpoints : ""
  collectors ||--o{ collector_failover_events : "from / to"
  collectors ||--o{ ingestion_receipts : ""
  collectors ||--o{ availability_samples : ""
  devices ||--o{ availability_samples : ""
  collectors ||--o{ metric_samples : ""
  devices ||--o{ metric_samples : ""
  devices ||--o{ metric_rollups : ""
  devices ||--o{ network_monitoring_registrations : ""
  collectors ||--o{ network_monitoring_registrations : ""
  devices ||--o{ cudy_monitoring_registrations : ""

  collectors { text id PK  text name  text region  text status  text last_seen_at  text version }
  collector_credentials { text id PK  text collector_id FK  text token_hash  text token_prefix  text status  text expires_at }
  availability_samples { text id PK  text collector_id FK  text device_id FK  text observed_at  int online  int latency_ms  int packet_loss_pct  int handshake_age_seconds }
  metric_samples { text id PK  text collector_id FK  text device_id FK  text metric_key  text observed_at  real value  text unit  text quality  text profile_version }
  metric_rollups { text id PK  text device_id FK  text metric_key  text bucket "hourly|daily"  text bucket_start  int sample_count  real minimum  real maximum  real average }
  network_monitoring_registrations { text id PK  text device_id FK  text collector_id FK  text management_address  text monitoring_profile  text snmp_mode  text status  int availability_intake_enabled  int metric_intake_enabled  int snmp_get_only  int network_writes_enabled }
```

`metric_rollups` is unique on `(device_id, metric_key, bucket, bucket_start)`,
which is what lets rollup runs upsert safely.

### WireGuard onboarding

```mermaid
erDiagram
  collectors ||--o{ wireguard_provisioners : "collector_id"
  wireguard_provisioners ||--o{ wireguard_enrollments : "provisioner_id"
  wireguard_provisioners ||--o{ wireguard_peer_inventory : "ON DELETE CASCADE"
  network_sites ||--o{ wireguard_enrollments : "site_id"
  device_intake_candidates ||--o{ mikrotik_installer_tokens : ""
  mikrotik_installer_tokens ||--o{ mikrotik_installation_evidence : ""

  wireguard_provisioners { text id PK  text token_hash  text collector_id FK  text last_seen_at }
  wireguard_enrollments { text id PK  text hostname  text vendor "Cudy|MikroTik"  text model  text site_id FK  text provisioner_id FK  text public_key UK  text status  text device_id UK  text address  text server_public_key  text endpoint  text expires_at  int online  int handshake_age_seconds  text router_token_hash  text router_token_expires_at }
  wireguard_peer_inventory { text provisioner_id PK  text public_key PK  text address  text observed_at }
  wireguard_mutation_guards { text id PK  int allowed "CHECK = 1" }
```

Partial unique indexes keep enrollments consistent:

- `wireguard_enrollment_name_active`: hostname (case-insensitive) is unique
  among enrollments that aren't revoked.
- `wireguard_enrollment_address_active`: a tunnel address belongs to at most one
  enrollment that isn't revoked.
- `wireguard_router_token_hash_unique`: a router token is unique while set.
- `network_monitoring_address_unique`: a management address is unique among
  registrations that aren't disabled.

`wireguard_mutation_guards` is a compare-and-swap device, not a data table. A
batch first inserts a guard row whose `allowed` value is `1` only if the
enrollment still has the expected `status` and `updated_at`. If not, it's `0`,
which breaks `CHECK(allowed=1)` and rolls back the whole batch. The last
statement in the batch deletes the guard row.

### Incident, problem and service management

```mermaid
erDiagram
  devices ||--o{ incidents : "device_id"
  operators ||--o{ incidents : "owner_id"
  incidents ||--o{ incident_notes : ""
  incidents ||--o{ notifications : ""
  incidents ||--o{ incident_acknowledgements : ""
  notifications ||--o{ incident_acknowledgements : ""
  incidents ||--o{ incident_escalations : ""
  incidents ||--o{ major_incident_records : ""
  major_incident_records ||--o{ major_incident_events : ""
  major_incident_records ||--o{ service_communication_records : ""
  service_communication_records ||--o{ service_communication_events : ""
  major_incident_records ||--o{ restoration_validations : ""
  restoration_validations ||--o{ restoration_evidence : ""
  incidents ||--o{ incident_reviews : ""
  incident_reviews ||--o{ corrective_actions : ""
  problem_records ||--o{ problem_incident_links : ""
  incidents ||--o{ problem_incident_links : ""
  problem_records ||--o{ problem_events : ""
  problem_records ||--o{ known_error_records : ""
  incidents ||--o{ platform_health_checks : ""

  incidents { text id PK  text title  text severity  text status  text owner_id FK  int affected_customers  text opened_at  text resolved_at  text device_id FK  text interface_name }
  major_incident_records { text id PK  text major_number  text incident_id FK  text status  text commander_email  text technical_lead_email  text communications_lead_email  int update_cadence_minutes }
  problem_records { text id PK  text problem_number  text status  text root_cause  text workaround  text permanent_fix }
```

### Operations workflow

```mermaid
erDiagram
  operators ||--o{ duty_assignments : ""
  shift_handovers ||--o{ handover_items : ""
  shift_handovers ||--o{ handover_notes : ""
  operators ||--o{ field_work_orders : "assigned_operator_id"
  field_work_orders ||--o{ field_work_events : ""
  knowledge_articles ||--o{ knowledge_revisions : ""
  change_requests ||--o{ change_events : ""
  change_requests ||--o{ automation_runbooks : "source_change_id"
  automation_runbooks ||--o{ automation_runbook_events : ""
  devices ||--o{ commissioning_plans : ""
  commissioning_plans ||--o{ commissioning_evidence : ""
  commissioning_plans ||--o{ commissioning_decisions : ""
```

## 5.4 Integrity mechanisms

The database enforces most of its invariants itself instead of trusting the
application:

| Mechanism | Examples |
|---|---|
| **Foreign keys** (enforced on every connection) | Nearly every child table; checked by `PRAGMA foreign_key_check` in backups and the smoke test |
| **Business-rule triggers** | `devices_active_site_*`: a device can only be placed at an active site. `site_archive_requires_empty`: a site with devices or active services can't be archived. `site_customer_requires_service_consistency`: services must be remapped before a site changes customer. `services_active_site_*`: an active service's site must be active *and* owned by the service's customer. `devices_legacy_active_site_*`: the same check for the legacy text `site` column |
| **Immutable history** | `service_mapping_history_no_update` / `_no_delete` |
| **Export write fence** | `nocx_export_{i,u,d}_<table>` on all 134 other tables: every write aborts with `NOCX_EXPORT_PAUSED` while `nocx_migration_lock` holds an unexpired lease (`id` is fixed to 1 by `CHECK(id=1)`) |
| **Partial unique indexes** | Active WireGuard hostname/address/token, active monitoring address (above) |
| **Capability flags** | Governed-onboarding, discovery and telemetry rows carry explicit flags (`network_writes_enabled`, `snmp_set_allowed`, `device_contact_authorized`, `credential_values_stored`, …), defaulting to `0`. **The application enforces these, not the database:** no CHECK constraint stops a row from claiming `1`. They record what the platform was allowed to do at each step |
| **Deduplication** | `availability_sample_dedupe (collector_id, device_id, observed_at)` and `metric_sample_dedupe (collector_id, device_id, metric_key, observed_at)` make re-sent samples harmless |
| **Digest chaining** | Each governed-onboarding record stores the digest of its predecessor (`*_digest` columns), so the chain shows tampering or reordering |
| **CHECK constraints** (5 in total) | `operators.site_scope_mode IN ('all','assigned')`, `customer_memberships.status IN ('active','revoked')`, `wireguard_enrollments.vendor IN ('Cudy','MikroTik')`, `wireguard_mutation_guards.allowed=1`, `nocx_migration_lock.id=1`. Every other status column is free text, validated in application code |

## 5.5 Governed onboarding chain (45 tables)

The commissioning domain is an **append-only evidence ledger**. Every arrow below
is a foreign key. Every table records who decided, when, the predecessor digest,
and the capability flags granted at that point. Rows are never updated into a
new state: each new state is a new row.

```mermaid
flowchart TD
  W[device_onboarding_waves] --> WIN[device_onboarding_windows]
  WIN --> PRE[device_onboarding_preflight_evidence]
  WIN --> REL[device_onboarding_release_decisions]
  REL --> AR[activation_requests] --> AV[activation_reviews]
  AV --> PR[permit_requests] --> PD[permit_decisions]
  PD --> PRV[permit_revocations]
  PD --> RP[runtime_permits]
  RP --> PC[permit_consumptions] --> ER[execution_receipts]
  RP --> VD[verification_decisions]
  CAND[device_intake_candidates] --> VD
  VD --> ENR[enrollment_requests] --> ENV[enrollment_reviews]
  ENV --> CR[creation_requests] --> CD[creation_decisions] --> CE[creation_executions]
  CE --> DEV[(devices)]
  CE --> MAR[monitoring_activation_requests] --> MAV[monitoring_activation_reviews]
  MAV --> MZR[monitoring_authorization_requests] --> MZD[monitoring_authorization_decisions]
  MZD --> REG[monitoring_registrations] --> CLM[monitoring_collector_claims]
  CLM --> PQ[monitoring_poll_requests] --> PQD[monitoring_poll_decisions] --> PP[monitoring_poll_permits]
  PP --> ACK[poll_permit_acknowledgements] --> PFA[poll_preflight_attestations]
  PFA --> XR[poll_execution_requests] --> XD[poll_execution_decisions]
  XD --> PPC[poll_permit_consumptions] --> XS[poll_execution_starts]
  XS --> OR[poll_operation_receipts]
  XS --> CMP[poll_completion_decisions]
  CMP --> RAR[recurring_monitoring_activation_requests] --> RAV[recurring_..._reviews] --> RAD[recurring_..._decisions]
  RAD --> SCH[recurring_monitoring_schedules] --> SCL[recurring_monitoring_schedule_claims] --> PGE[recurring_monitoring_program_evidence]
```

(The `device_onboarding_` prefix is left off inside the diagram.)

Related tables: `commissioning_plans/evidence/decisions` (burn-in and approval of
one device), `commissioning_rehearsals` (rehearsals on synthetic data that write
no production telemetry), `device_intake_batches/candidates` (CSV intake), and
the discovery tables for MikroTik and Cudy.

## 5.6 Indexing strategy

- Every FK column used for lookups has an index (for example
  `operators_role_idx`, `local_sessions_operator_idx`).
- Time-series tables are indexed by `(device_id, observed_at)`,
  `(device_id, metric_key, observed_at)` and `(collector_id, observed_at)` to serve
  "latest N samples" queries, such as the three-sample incident rule.
  `metric_quality_time_idx (quality, observed_at)` serves the rollup job.
- `incidents_status_severity_idx` serves the open-incident queues.
- `local_sessions_expiry_idx` supports expiry sweeps.
- Partial unique indexes enforce "one active X" rules without blocking
  historical rows (§5.3).

## 5.7 Data lifecycle

| Data | Lifecycle |
|---|---|
| `availability_samples`, `metric_samples` | Raw samples. Retention is configured in `retention_policies` (`raw_days`, `hourly_days`, `daily_days` per data class) and shown in Data Lifecycle. No automatic purge of raw samples was found in the scheduled task |
| `metric_rollups` | Hourly and daily aggregates, rebuilt every hour by `scheduled()` |
| `api_rate_limit_counters` | Purged after 48 h by `scheduled()` |
| `local_sessions` | Expire after 8 h or 30 min idle; rows are kept |
| `audit_events`, `*_events`, governed ledger | Append-only and kept indefinitely |
| Backups | Hourly restic snapshots: 24 hourly, 30 daily, 8 weekly, 6 monthly (`nocx-backup.py`) |

## 5.8 Migration history

- 90 SQL files. `meta/_journal.json` lists 85 of them, up to
  `0084_wireguard_onboarding`.
- `0004_access_enforcement.sql` and `0085`–`0089` aren't in the journal. They
  were applied by hand (0085/0086 are targeted data repairs that release
  specific revoked WireGuard addresses, each logged as an audit event). There
  are Drizzle snapshots only up to `0079`.
- Two migrations share the number `0004` (`0004_access_enforcement`,
  `0004_useful_post`).
- Seed data inside migrations creates the seven roles and the pre-seeded
  Platform Owner operator record. `platform_settings`, `retention_policies` and
  `rate_limit_policies` start empty and are filled at runtime.

**Implication:** running `drizzle-kit migrate` against this journal alone would
**not** reproduce the production schema. To rebuild a database, apply every
`.sql` file in filename order, as was done to produce the data dictionary. It
would help to have a single ordered migration runner (see the design review).

## 5.9 Rebuilding the schema locally

```sh
python3 - <<'EOF'
import sqlite3, glob
db = sqlite3.connect('schema.sqlite')
for f in sorted(glob.glob('dist/.openai/drizzle/*.sql')):
    for stmt in open(f).read().split('--> statement-breakpoint'):
        if stmt.strip():
            db.executescript(stmt)
db.commit()
EOF
```

All 90 files apply cleanly to an empty database and produce 135 tables.
