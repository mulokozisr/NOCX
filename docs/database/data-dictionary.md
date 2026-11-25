# NOC-X Data Dictionary

> Generated from the 90 Drizzle migrations in `dist/.openai/drizzle/`, applied in order to an empty SQLite database. This is the schema the production database has after the latest migration, `0089_full_export_maintenance`.

Totals: **135 tables**, 322 explicit indexes, 412 triggers.

Legend: **PK** primary key, **NN** NOT NULL. Types are SQLite storage types. Timestamps are ISO-8601 `text` unless a column says otherwise, and boolean flags are `integer` 0/1.

See [database-design.md](database-design.md) for the design narrative and entity-relationship diagrams.

## Contents

- [Identity, access and audit](#identity-access-and-audit) (12 tables)
- [Customers, sites and services](#customers-sites-and-services) (10 tables)
- [Network inventory and topology](#network-inventory-and-topology) (6 tables)
- [Collectors and telemetry](#collectors-and-telemetry) (11 tables)
- [WireGuard and router onboarding](#wireguard-and-router-onboarding) (15 tables)
- [Incident, problem and service management](#incident-problem-and-service-management) (17 tables)
- [Operations workflow](#operations-workflow) (12 tables)
- [Commissioning and governed onboarding](#commissioning-and-governed-onboarding) (45 tables)
- [Platform assurance and resilience](#platform-assurance-and-resilience) (7 tables)

## Identity, access and audit

### `roles`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `name` | TEXT | NN |  |
| `permissions` | TEXT | NN, default `'[]'` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `roles_name_unique`

### `operators`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `email` | TEXT | NN |  |
| `display_name` | TEXT | NN |  |
| `role_id` | TEXT |  | `roles.id` |
| `status` | TEXT | NN, default `'active'` |  |
| `last_seen_at` | TEXT |  |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `site_scope_mode` | TEXT | NN, default `'all'` |  |
| `access_revision` | TEXT | NN, default `''` |  |

Unique indexes: `operators_email_unique`

Indexes: `operators_role_idx`

### `local_credentials`

| Column | Type | Constraints | References |
|---|---|---|---|
| `operator_id` | TEXT | PK, NN | `operators.id` |
| `username` | TEXT | NN |  |
| `password_hash` | TEXT | NN |  |
| `must_change_password` | INTEGER | NN, default `1` |  |
| `version` | INTEGER | NN, default `1` |  |
| `updated_at` | TEXT | NN |  |

### `local_sessions`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `operator_id` | TEXT | NN | `operators.id` |
| `token_hash` | TEXT | NN |  |
| `credential_version` | INTEGER | NN |  |
| `created_at` | TEXT | NN |  |
| `last_seen_at` | TEXT | NN |  |
| `expires_at` | TEXT | NN |  |
| `revoked_at` | TEXT |  |  |

Indexes: `local_sessions_expiry_idx`, `local_sessions_operator_idx`

### `operator_sessions`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `operator_id` | TEXT | NN | `operators.id` |
| `authenticated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `last_seen_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `expires_at` | TEXT | NN |  |
| `revoked_at` | TEXT |  |  |
| `auth_source` | TEXT | NN, default `'chatgpt'` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `operator_sessions_expiry_idx`, `operator_sessions_operator_idx`

### `operator_site_access`

| Column | Type | Constraints | References |
|---|---|---|---|
| `operator_id` | TEXT | PK, NN | `operators.id` |
| `site_id` | TEXT | PK, NN | `network_sites.id` |
| `granted_by` | TEXT | NN |  |
| `created_at` | TEXT | NN |  |

Indexes: `operator_site_access_site_idx`

### `customer_memberships`

| Column | Type | Constraints | References |
|---|---|---|---|
| `subject_id` | TEXT | PK, NN |  |
| `customer_id` | TEXT | NN | `customers.id` |
| `status` | TEXT | NN, default `'active'` |  |
| `granted_by` | TEXT | NN |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `customer_memberships_customer_idx`

### `audit_events`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `actor_email` | TEXT | NN |  |
| `action` | TEXT | NN |  |
| `resource_type` | TEXT | NN |  |
| `resource_id` | TEXT |  |  |
| `outcome` | TEXT | NN |  |
| `request_id` | TEXT |  |  |
| `metadata` | TEXT | NN, default `'{}'` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `audit_created_idx`, `audit_actor_idx`

### `api_rate_limit_counters`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `bucket_key` | TEXT | NN |  |
| `window_started_at` | INTEGER | NN |  |
| `request_count` | INTEGER | NN, default `1` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `api_rate_limit_bucket_idx`, `api_rate_limit_window_idx`

### `rate_limit_policies`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `boundary` | TEXT | NN |  |
| `window_seconds` | INTEGER | NN |  |
| `request_limit` | INTEGER | NN |  |
| `block_seconds` | INTEGER | NN, default `0` |  |
| `status` | TEXT | NN, default `'draft'` |  |
| `approved_by` | TEXT |  |  |
| `approved_at` | TEXT |  |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `rate_limit_boundary_unique`

Indexes: `rate_limit_status_idx`

### `nocx_migration_lock`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | INTEGER | PK |  |
| `export_id` | TEXT | NN |  |
| `token_hash` | TEXT | NN |  |
| `operator_id` | TEXT | NN |  |
| `session_id` | TEXT | NN |  |
| `credential_version` | INTEGER | NN |  |
| `started_at` | INTEGER | NN |  |
| `expires_at` | INTEGER | NN |  |
| `plan_json` | TEXT |  |  |
| `cursor_json` | TEXT |  |  |

### `platform_settings`

| Column | Type | Constraints | References |
|---|---|---|---|
| `key` | TEXT | PK, NN |  |
| `value` | TEXT | NN |  |
| `updated_by` | TEXT | NN |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

## Customers, sites and services

### `customers`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `account_number` | TEXT | NN |  |
| `name` | TEXT | NN |  |
| `service_status` | TEXT | NN, default `'pending'` |  |
| `sla_tier` | TEXT |  |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `customers_account_unique`

Indexes: `customers_status_idx`

### `network_sites`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `name` | TEXT | NN |  |
| `customer_id` | TEXT |  |  |
| `region` | TEXT |  |  |
| `address` | TEXT |  |  |
| `contact_name` | TEXT |  |  |
| `contact_phone` | TEXT |  |  |
| `timezone` | TEXT | NN, default `'Africa/Dar_es_Salaam'` |  |
| `status` | TEXT | NN, default `'active'` |  |
| `archived_at` | TEXT |  |  |
| `created_by` | TEXT | NN |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `network_sites_name_unique`

Indexes: `network_sites_status_idx`, `network_sites_customer_idx`

### `customer_services`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `customer_id` | TEXT | NN | `customers.id` |
| `service_code` | TEXT | NN |  |
| `plan_name` | TEXT | NN |  |
| `access_type` | TEXT | NN |  |
| `site` | TEXT | NN |  |
| `region` | TEXT |  |  |
| `endpoint_ip` | TEXT |  |  |
| `cpe_label` | TEXT |  |  |
| `lifecycle_state` | TEXT | NN, default `'active'` |  |
| `sla_target_bps` | INTEGER | NN, default `9950` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `site_id` | TEXT |  | `network_sites.id` |

Unique indexes: `customer_services_code_unique`

Indexes: `customer_services_site_idx`, `customer_services_state_idx`, `customer_services_customer_idx`

### `service_dependencies`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `service_id` | TEXT | NN | `customer_services.id` |
| `device_id` | TEXT | NN | `devices.id` |
| `interface_name` | TEXT | NN |  |
| `dependency_role` | TEXT | NN, default `'access'` |  |
| `status` | TEXT | NN, default `'approved'` |  |
| `approved_at` | TEXT |  |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `service_dependency_unique`

Indexes: `service_dependency_service_idx`, `service_dependency_device_interface_idx`

### `service_incident_impacts`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `service_id` | TEXT | NN | `customer_services.id` |
| `incident_id` | TEXT | NN | `incidents.id` |
| `impact_state` | TEXT | NN, default `'active'` |  |
| `impact_type` | TEXT | NN |  |
| `started_at` | TEXT | NN |  |
| `ended_at` | TEXT |  |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `service_incident_impact_unique`

Indexes: `service_impact_service_time_idx`, `service_impact_incident_idx`

### `service_mapping_history`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `service_id` | TEXT | NN | `customer_services.id` |
| `actor` | TEXT | NN |  |
| `action` | TEXT | NN |  |
| `before_snapshot` | TEXT | NN |  |
| `after_snapshot` | TEXT | NN |  |
| `reason` | TEXT | NN |  |
| `created_at` | TEXT | NN |  |

Indexes: `service_mapping_history_service_time_idx`

### `site_alert_contacts`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `site_id` | TEXT | NN | `network_sites.id` |
| `name` | TEXT | NN |  |
| `role` | TEXT |  |  |
| `email` | TEXT |  |  |
| `phone` | TEXT |  |  |
| `priority` | INTEGER | NN, default `1` |  |
| `status` | TEXT | NN, default `'active'` |  |
| `created_by` | TEXT | NN |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `site_alert_contacts_site_status_idx`

### `site_escalation_rules`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `site_id` | TEXT | NN | `network_sites.id` |
| `contact_id` | TEXT | NN | `site_alert_contacts.id` |
| `condition` | TEXT | NN |  |
| `severity` | TEXT | NN |  |
| `delay_minutes` | INTEGER | NN, default `0` |  |
| `step` | INTEGER | NN, default `1` |  |
| `status` | TEXT | NN, default `'active'` |  |
| `created_by` | TEXT | NN |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `site_escalation_rule_step_unique`

Indexes: `site_escalation_rules_contact_idx`, `site_escalation_rules_site_status_idx`

### `site_maintenance_windows`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `site_id` | TEXT | NN | `network_sites.id` |
| `title` | TEXT | NN |  |
| `reason` | TEXT | NN |  |
| `owner` | TEXT | NN |  |
| `starts_at` | TEXT | NN |  |
| `ends_at` | TEXT | NN |  |
| `suppression_mode` | TEXT | NN, default `'alerts_only'` |  |
| `status` | TEXT | NN, default `'scheduled'` |  |
| `cancelled_at` | TEXT |  |  |
| `cancelled_by` | TEXT |  |  |
| `created_by` | TEXT | NN |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `site_maintenance_windows_end_idx`, `site_maintenance_windows_site_time_idx`

### `site_assignment_history`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `device_id` | TEXT | NN | `devices.id` |
| `site_id` | TEXT |  | `network_sites.id` |
| `previous_site_id` | TEXT |  |  |
| `previous_site_name` | TEXT |  |  |
| `assigned_at` | TEXT | NN |  |
| `assigned_by` | TEXT | NN |  |

Indexes: `site_assignment_device_time_idx`

## Network inventory and topology

### `devices`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `hostname` | TEXT | NN |  |
| `vendor` | TEXT | NN |  |
| `model` | TEXT |  |  |
| `management_ip` | TEXT |  |  |
| `site` | TEXT |  |  |
| `status` | TEXT | NN, default `'unknown'` |  |
| `source` | TEXT | NN, default `'manual'` |  |
| `last_seen_at` | TEXT |  |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `site_id` | TEXT |  | `network_sites.id` |

Unique indexes: `devices_hostname_unique`

Indexes: `devices_site_idx`, `devices_status_idx`

### `network_circuits`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `circuit_number` | TEXT | NN |  |
| `name` | TEXT | NN |  |
| `provider` | TEXT | NN |  |
| `service_type` | TEXT | NN |  |
| `device_id` | TEXT | NN | `devices.id` |
| `interface_name` | TEXT | NN |  |
| `endpoint_label` | TEXT | NN |  |
| `capacity_bps` | INTEGER | NN |  |
| `sla_target_bps` | INTEGER | NN, default `9950` |  |
| `monthly_commit_minor` | INTEGER | NN, default `0` |  |
| `currency` | TEXT | NN, default `'TZS'` |  |
| `renewal_at` | TEXT |  |  |
| `contract_reference` | TEXT |  |  |
| `owner_email` | TEXT | NN |  |
| `description` | TEXT | NN |  |
| `status` | TEXT | NN, default `'pending_verification'` |  |
| `created_by` | TEXT | NN |  |
| `verified_by` | TEXT |  |  |
| `verified_at` | TEXT |  |  |
| `retired_by` | TEXT |  |  |
| `retired_at` | TEXT |  |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `network_circuits_device_interface_unique`, `network_circuits_number_unique`

Indexes: `network_circuits_renewal_idx`, `network_circuits_provider_idx`, `network_circuits_status_idx`

### `circuit_events`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `circuit_id` | TEXT | NN | `network_circuits.id` |
| `event_type` | TEXT | NN |  |
| `actor_email` | TEXT | NN |  |
| `from_status` | TEXT |  |  |
| `to_status` | TEXT | NN |  |
| `note` | TEXT |  |  |
| `evidence` | TEXT | NN, default `'{}'` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `circuit_events_actor_time_idx`, `circuit_events_circuit_time_idx`

### `topology_dependencies`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `upstream_device_id` | TEXT | NN | `devices.id` |
| `downstream_device_id` | TEXT | NN | `devices.id` |
| `relation` | TEXT | NN |  |
| `confidence` | INTEGER | NN |  |
| `source_evidence_id` | TEXT |  | `discovery_evidence.id` |
| `status` | TEXT | NN, default `'candidate'` |  |
| `affected_customers` | INTEGER | NN, default `0` |  |
| `approved_by` | TEXT |  |  |
| `approved_at` | TEXT |  |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `topology_dependency_pair_unique`

Indexes: `topology_dependency_upstream_idx`, `topology_dependency_status_idx`

### `discovery_scopes`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `name` | TEXT | NN |  |
| `collector_id` | TEXT | NN | `collectors.id` |
| `target_boundary` | TEXT | NN |  |
| `methods` | TEXT | NN, default `'[]'` |  |
| `status` | TEXT | NN, default `'draft'` |  |
| `approved_by` | TEXT |  |  |
| `approved_at` | TEXT |  |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `discovery_scope_collector_idx`, `discovery_scope_status_idx`

### `discovery_evidence`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `scope_id` | TEXT | NN | `discovery_scopes.id` |
| `device_id` | TEXT |  | `devices.id` |
| `evidence_type` | TEXT | NN |  |
| `observed_at` | TEXT | NN |  |
| `payload` | TEXT | NN, default `'{}'` |  |
| `source_collector_id` | TEXT | NN | `collectors.id` |
| `status` | TEXT | NN, default `'candidate'` |  |
| `reviewed_by` | TEXT |  |  |
| `reviewed_at` | TEXT |  |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `discovery_evidence_status_idx`, `discovery_evidence_scope_idx`

## Collectors and telemetry

### `collectors`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `name` | TEXT | NN |  |
| `region` | TEXT |  |  |
| `status` | TEXT | NN, default `'pending'` |  |
| `last_seen_at` | TEXT |  |  |
| `version` | TEXT |  |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `collectors_name_unique`

Indexes: `collectors_status_idx`

### `collector_credentials`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `collector_id` | TEXT | NN | `collectors.id` |
| `token_hash` | TEXT | NN |  |
| `token_prefix` | TEXT | NN |  |
| `status` | TEXT | NN, default `'active'` |  |
| `rotated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `expires_at` | TEXT |  |  |
| `created_by` | TEXT | NN |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `collector_credentials_hash_unique`

Indexes: `collector_credentials_collector_status_idx`

### `collector_leases`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `failure_domain` | TEXT | NN |  |
| `collector_id` | TEXT | NN | `collectors.id` |
| `role` | TEXT | NN |  |
| `fencing_token` | INTEGER | NN |  |
| `acquired_at` | TEXT | NN |  |
| `expires_at` | TEXT | NN |  |
| `released_at` | TEXT |  |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `collector_active_lease`

Indexes: `collector_lease_expiry_idx`

### `collector_failover_events`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `failure_domain` | TEXT | NN |  |
| `from_collector_id` | TEXT |  | `collectors.id` |
| `to_collector_id` | TEXT |  | `collectors.id` |
| `reason` | TEXT | NN |  |
| `outcome` | TEXT | NN |  |
| `fencing_token` | INTEGER | NN |  |
| `evidence` | TEXT | NN, default `'{}'` |  |
| `approved_by` | TEXT |  |  |
| `occurred_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `collector_failover_outcome_idx`, `collector_failover_domain_time_idx`

### `collector_queue_checkpoints`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `collector_id` | TEXT | NN | `collectors.id` |
| `queue_name` | TEXT | NN |  |
| `last_enqueued_sequence` | INTEGER | NN, default `0` |  |
| `last_acknowledged_sequence` | INTEGER | NN, default `0` |  |
| `pending_count` | INTEGER | NN, default `0` |  |
| `oldest_pending_at` | TEXT |  |  |
| `last_replay_at` | TEXT |  |  |
| `checksum` | TEXT |  |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `collector_queue_checkpoint_unique`

Indexes: `collector_queue_backlog_idx`

### `ingestion_receipts`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `collector_id` | TEXT | NN | `collectors.id` |
| `received_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `accepted` | INTEGER | NN, default `0` |  |
| `rejected` | INTEGER | NN, default `0` |  |
| `duplicate` | INTEGER | NN, default `0` |  |
| `request_id` | TEXT |  |  |
| `schema_version` | TEXT | NN |  |
| `outcome` | TEXT | NN |  |

Unique indexes: `ingestion_request_unique`

Indexes: `ingestion_collector_time_idx`

### `availability_samples`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `collector_id` | TEXT | NN | `collectors.id` |
| `device_id` | TEXT | NN | `devices.id` |
| `observed_at` | TEXT | NN |  |
| `online` | INTEGER | NN |  |
| `latency_ms` | INTEGER |  |  |
| `packet_loss_pct` | INTEGER | NN |  |
| `handshake_age_seconds` | INTEGER |  |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `availability_sample_dedupe`

Indexes: `availability_collector_time_idx`, `availability_device_time_idx`

### `metric_samples`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `collector_id` | TEXT | NN | `collectors.id` |
| `device_id` | TEXT | NN | `devices.id` |
| `metric_key` | TEXT | NN |  |
| `observed_at` | TEXT | NN |  |
| `value` | INTEGER | NN |  |
| `unit` | TEXT | NN |  |
| `quality` | TEXT | NN, default `'valid'` |  |
| `source_field` | TEXT |  |  |
| `profile_version` | TEXT |  |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `metric_sample_dedupe`

Indexes: `metric_quality_time_idx`, `metric_device_key_time_idx`

### `metric_rollups`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `device_id` | TEXT | NN | `devices.id` |
| `metric_key` | TEXT | NN |  |
| `bucket` | TEXT | NN |  |
| `bucket_start` | TEXT | NN |  |
| `sample_count` | INTEGER | NN |  |
| `minimum` | INTEGER | NN |  |
| `maximum` | INTEGER | NN |  |
| `average` | INTEGER | NN |  |
| `quality` | TEXT | NN, default `'valid'` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `metric_rollup_dedupe`

Indexes: `metric_rollup_lookup_idx`

### `network_monitoring_registrations`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `device_id` | TEXT | NN | `devices.id` |
| `collector_id` | TEXT | NN | `collectors.id` |
| `management_address` | TEXT | NN |  |
| `vendor` | TEXT | NN |  |
| `owner` | TEXT | NN |  |
| `monitoring_profile` | TEXT | NN |  |
| `snmp_mode` | TEXT |  |  |
| `credential_reference_id` | TEXT |  |  |
| `status` | TEXT | NN, default `'enabled'` |  |
| `registered_by` | TEXT | NN |  |
| `registered_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `availability_intake_enabled` | INTEGER | NN, default `true` |  |
| `metric_intake_enabled` | INTEGER | NN, default `false` |  |
| `snmp_get_only` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `network_monitoring_address_unique`, `network_monitoring_device_unique`

Indexes: `network_monitoring_vendor_idx`, `network_monitoring_collector_status_idx`

### `cudy_monitoring_registrations`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `device_id` | TEXT | NN | `devices.id` |
| `collector_id` | TEXT | NN | `collectors.id` |
| `wireguard_address` | TEXT | NN |  |
| `owner` | TEXT | NN |  |
| `status` | TEXT | NN, default `'enabled'` |  |
| `registered_by` | TEXT | NN |  |
| `registered_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `availability_intake_enabled` | INTEGER | NN, default `true` |  |
| `credential_required` | INTEGER | NN, default `false` |  |
| `snmp_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `cudy_monitoring_wireguard_unique`, `cudy_monitoring_device_unique`

Indexes: `cudy_monitoring_collector_status_idx`

## WireGuard and router onboarding

### `wireguard_provisioners`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK |  |
| `token_hash` | TEXT | NN |  |
| `collector_id` | TEXT | NN | `collectors.id` |
| `last_seen_at` | TEXT |  |  |
| `created_by` | TEXT | NN |  |
| `updated_at` | TEXT | NN |  |

### `wireguard_enrollments`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK |  |
| `hostname` | TEXT | NN |  |
| `vendor` | TEXT | NN |  |
| `model` | TEXT | NN |  |
| `site_id` | TEXT |  | `network_sites.id` |
| `provisioner_id` | TEXT | NN | `wireguard_provisioners.id` |
| `public_key` | TEXT | NN |  |
| `status` | TEXT | NN, default `'queued'` |  |
| `device_id` | TEXT | NN |  |
| `address` | TEXT |  |  |
| `server_public_key` | TEXT |  |  |
| `endpoint` | TEXT |  |  |
| `server_address` | TEXT |  |  |
| `error` | TEXT |  |  |
| `created_by` | TEXT | NN |  |
| `created_at` | TEXT | NN |  |
| `updated_at` | TEXT | NN |  |
| `expires_at` | TEXT | NN |  |
| `last_observed_at` | TEXT |  |  |
| `online` | INTEGER |  |  |
| `handshake_age_seconds` | INTEGER |  |  |
| `router_token_hash` | TEXT |  |  |
| `router_token_expires_at` | TEXT |  |  |
| `router_version` | TEXT |  |  |

Unique indexes: `wireguard_router_token_hash_unique`, `wireguard_enrollment_address_active`, `wireguard_enrollment_name_active`

### `wireguard_peer_inventory`

| Column | Type | Constraints | References |
|---|---|---|---|
| `provisioner_id` | TEXT | PK, NN | `wireguard_provisioners.id` (on delete cascade) |
| `public_key` | TEXT | PK, NN |  |
| `address` | TEXT | NN |  |
| `observed_at` | TEXT | NN |  |

Indexes: `wireguard_peer_inventory_address`

### `wireguard_mutation_guards`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK |  |
| `allowed` | INTEGER | NN |  |

### `mikrotik_installer_tokens`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `device_candidate_id` | TEXT | NN | `device_intake_candidates.id` |
| `token_digest` | TEXT | NN |  |
| `token_hint` | TEXT | NN |  |
| `status` | TEXT | NN, default `'issued'` |  |
| `expires_at` | TEXT | NN |  |
| `consumed_at` | TEXT |  |  |
| `issued_by` | TEXT | NN |  |
| `server_endpoint` | TEXT | NN |  |
| `server_public_key` | TEXT | NN |  |
| `tunnel_address` | TEXT | NN |  |
| `collector_tunnel_address` | TEXT | NN |  |
| `script_digest` | TEXT |  |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `mikrotik_installer_token_digest_unique`

Indexes: `mikrotik_installer_expiry_idx`, `mikrotik_installer_device_status_idx`

### `mikrotik_installation_evidence`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `token_id` | TEXT | NN | `mikrotik_installer_tokens.id` |
| `device_candidate_id` | TEXT | NN | `device_intake_candidates.id` |
| `event_type` | TEXT | NN |  |
| `outcome` | TEXT | NN |  |
| `script_digest` | TEXT | NN |  |
| `request_id` | TEXT |  |  |
| `source_fingerprint` | TEXT |  |  |
| `observed_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `snmp_enabled` | INTEGER | NN, default `false` |  |
| `details` | TEXT | NN, default `'{}'` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `mikrotik_installation_token_unique`

Indexes: `mikrotik_installation_device_time_idx`

### `mikrotik_discovery_scopes`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `collector_id` | TEXT | NN | `collectors.id` |
| `cidr` | TEXT | NN |  |
| `site` | TEXT | NN |  |
| `owner` | TEXT | NN |  |
| `snmp_mode` | TEXT | NN |  |
| `credential_reference_id` | TEXT | NN |  |
| `methods` | TEXT | NN, default `'[]'` |  |
| `max_hosts` | INTEGER | NN |  |
| `status` | TEXT | NN, default `'queued'` |  |
| `requested_by` | TEXT | NN |  |
| `requested_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `expires_at` | TEXT | NN |  |
| `completed_at` | TEXT |  |  |
| `probes_authorized` | INTEGER | NN, default `true` |  |
| `snmp_get_only` | INTEGER | NN, default `true` |  |
| `credential_values_stored` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `mikrotik_discovery_scope_time_idx`, `mikrotik_discovery_scope_collector_status_idx`

### `mikrotik_discovery_candidates`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `scope_id` | TEXT | NN | `mikrotik_discovery_scopes.id` |
| `address` | TEXT | NN |  |
| `hostname` | TEXT |  |  |
| `model` | TEXT |  |  |
| `routeros_version` | TEXT |  |  |
| `sys_object_id` | TEXT | NN |  |
| `sys_description` | TEXT |  |  |
| `fingerprint_digest` | TEXT | NN |  |
| `evidence_keys` | TEXT | NN, default `'[]'` |  |
| `confidence` | INTEGER | NN |  |
| `status` | TEXT | NN, default `'pending_approval'` |  |
| `discovered_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `reviewed_by` | TEXT |  |  |
| `reviewed_at` | TEXT |  |  |
| `collector_authenticated` | INTEGER | NN, default `true` |  |
| `snmp_get_only` | INTEGER | NN, default `true` |  |
| `credential_values_stored` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `mikrotik_discovery_scope_address_unique`

Indexes: `mikrotik_discovery_candidate_address_idx`, `mikrotik_discovery_candidate_status_idx`

### `cudy_discovery_scopes`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `collector_id` | TEXT | NN | `collectors.id` |
| `cidr` | TEXT | NN |  |
| `site` | TEXT | NN |  |
| `owner` | TEXT | NN |  |
| `methods` | TEXT | NN, default `'[]'` |  |
| `max_hosts` | INTEGER | NN |  |
| `status` | TEXT | NN, default `'queued'` |  |
| `requested_by` | TEXT | NN |  |
| `requested_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `expires_at` | TEXT | NN |  |
| `completed_at` | TEXT |  |  |
| `probes_authorized` | INTEGER | NN, default `true` |  |
| `credential_execution_authorized` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `cudy_discovery_scope_time_idx`, `cudy_discovery_scope_collector_status_idx`

### `cudy_discovery_candidates`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `scope_id` | TEXT | NN | `cudy_discovery_scopes.id` |
| `address` | TEXT | NN |  |
| `hostname` | TEXT |  |  |
| `model` | TEXT |  |  |
| `fingerprint_digest` | TEXT | NN |  |
| `evidence_keys` | TEXT | NN, default `'[]'` |  |
| `confidence` | INTEGER | NN |  |
| `status` | TEXT | NN, default `'discovered'` |  |
| `discovered_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `collector_authenticated` | INTEGER | NN, default `true` |  |
| `credential_values_stored` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `cudy_discovery_scope_address_unique`

Indexes: `cudy_discovery_candidate_status_idx`

### `device_intake_batches`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `file_name` | TEXT | NN |  |
| `row_count` | INTEGER | NN |  |
| `accepted_count` | INTEGER | NN, default `0` |  |
| `rejected_count` | INTEGER | NN, default `0` |  |
| `status` | TEXT | NN, default `'draft'` |  |
| `submitted_by` | TEXT | NN |  |
| `payload_digest` | TEXT | NN |  |
| `validation_summary` | TEXT | NN, default `'{}'` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `device_intake_batch_created_idx`, `device_intake_batch_status_idx`

### `device_intake_candidates`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `batch_id` | TEXT | NN | `device_intake_batches.id` |
| `hostname` | TEXT | NN |  |
| `vendor` | TEXT | NN |  |
| `model` | TEXT | NN |  |
| `serial` | TEXT | NN |  |
| `site` | TEXT | NN |  |
| `management_address` | TEXT | NN |  |
| `collector_id` | TEXT | NN |  |
| `snmp_mode` | TEXT | NN |  |
| `credential_reference_id` | TEXT | NN | `credential_references.id` |
| `owner` | TEXT | NN |  |
| `status` | TEXT | NN, default `'draft'` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_intake_address_unique`, `device_intake_vendor_serial_unique`, `device_intake_hostname_unique`

Indexes: `device_intake_status_idx`, `device_intake_batch_idx`

### `credential_references`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `label` | TEXT | NN |  |
| `system` | TEXT | NN |  |
| `scope_type` | TEXT | NN |  |
| `scope_id` | TEXT |  |  |
| `authentication_method` | TEXT | NN |  |
| `storage_provider` | TEXT | NN |  |
| `binding_name` | TEXT |  |  |
| `status` | TEXT | NN, default `'planned'` |  |
| `version` | INTEGER | NN, default `1` |  |
| `owner` | TEXT | NN |  |
| `rotation_days` | INTEGER | NN |  |
| `last_validated_at` | TEXT |  |  |
| `next_rotation_at` | TEXT |  |  |
| `value_stored` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `credential_reference_label_unique`

Indexes: `credential_reference_scope_idx`, `credential_reference_status_idx`

### `credential_rotation_events`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `credential_reference_id` | TEXT | NN | `credential_references.id` |
| `requested_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `completed_at` | TEXT |  |  |
| `from_version` | INTEGER | NN |  |
| `to_version` | INTEGER | NN |  |
| `status` | TEXT | NN, default `'planned'` |  |
| `requested_by` | TEXT | NN |  |
| `approved_by` | TEXT |  |  |
| `evidence_digest` | TEXT |  |  |
| `emergency` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `credential_rotation_status_idx`, `credential_rotation_reference_time_idx`

### `credential_validation_evidence`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `credential_reference_id` | TEXT | NN | `credential_references.id` |
| `check_type` | TEXT | NN |  |
| `observed_at` | TEXT | NN |  |
| `outcome` | TEXT | NN |  |
| `evidence_digest` | TEXT | NN |  |
| `validated_by` | TEXT |  |  |
| `error_code` | TEXT |  |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `credential_validation_outcome_idx`, `credential_validation_reference_time_idx`

## Incident, problem and service management

### `incidents`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `title` | TEXT | NN |  |
| `severity` | TEXT | NN |  |
| `status` | TEXT | NN, default `'open'` |  |
| `owner_id` | TEXT |  | `operators.id` |
| `affected_customers` | INTEGER | NN, default `0` |  |
| `opened_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `resolved_at` | TEXT |  |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `device_id` | TEXT |  | `devices.id` |
| `interface_name` | TEXT |  |  |

Indexes: `incidents_owner_idx`, `incidents_status_severity_idx`

### `incident_notes`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `incident_id` | TEXT | NN | `incidents.id` |
| `author` | TEXT | NN |  |
| `body` | TEXT | NN |  |
| `kind` | TEXT | NN, default `'note'` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `incident_notes_incident_time_idx`

### `incident_acknowledgements`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `incident_id` | TEXT | NN | `incidents.id` |
| `notification_id` | TEXT | NN | `notifications.id` |
| `acknowledged_by` | TEXT | NN |  |
| `acknowledged_at` | TEXT | NN |  |
| `source` | TEXT | NN, default `'notification-center'` |  |
| `note` | TEXT |  |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `incident_ack_incident_unique`

Indexes: `incident_ack_operator_idx`, `incident_ack_time_idx`

### `incident_escalations`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `escalation_number` | TEXT | NN |  |
| `incident_id` | TEXT | NN | `incidents.id` |
| `level` | INTEGER | NN, default `1` |  |
| `state` | TEXT | NN, default `'open'` |  |
| `assigned_operator_id` | TEXT |  | `operators.id` |
| `raised_at` | TEXT | NN |  |
| `acknowledged_at` | TEXT |  |  |
| `resolved_at` | TEXT |  |  |
| `raised_by` | TEXT | NN |  |
| `acknowledged_by` | TEXT |  |  |
| `resolution_note` | TEXT |  |  |
| `external_notifications_sent` | INTEGER | NN, default `0` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `incident_escalations_number_unique`

Indexes: `incident_escalations_raised_idx`, `incident_escalations_assignee_state_idx`, `incident_escalations_incident_state_idx`

### `notifications`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `incident_id` | TEXT | NN | `incidents.id` |
| `kind` | TEXT | NN |  |
| `title` | TEXT | NN |  |
| `message` | TEXT | NN |  |
| `severity` | TEXT | NN |  |
| `read_at` | TEXT |  |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `notification_incident_kind_unique`

Indexes: `notifications_read_created_idx`

### `major_incident_records`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `major_number` | TEXT | NN |  |
| `incident_id` | TEXT | NN | `incidents.id` |
| `severity` | TEXT | NN |  |
| `status` | TEXT | NN, default `'declared'` |  |
| `commander_email` | TEXT | NN |  |
| `technical_lead_email` | TEXT | NN |  |
| `communications_lead_email` | TEXT | NN |  |
| `objective` | TEXT | NN |  |
| `update_cadence_minutes` | INTEGER | NN, default `30` |  |
| `declared_by` | TEXT | NN |  |
| `declared_at` | TEXT | NN |  |
| `closed_by` | TEXT |  |  |
| `closed_at` | TEXT |  |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `external_notifications_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `major_incident_source_unique`, `major_incident_number_unique`

Indexes: `major_incident_commander_idx`, `major_incident_status_time_idx`

### `major_incident_events`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `major_incident_id` | TEXT | NN | `major_incident_records.id` |
| `event_type` | TEXT | NN |  |
| `actor_email` | TEXT | NN |  |
| `body` | TEXT | NN |  |
| `evidence` | TEXT | NN, default `'{}'` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `major_incident_events_type_time_idx`, `major_incident_events_record_time_idx`

### `service_communication_records`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `communication_number` | TEXT | NN |  |
| `major_incident_id` | TEXT | NN | `major_incident_records.id` |
| `incident_id` | TEXT | NN | `incidents.id` |
| `audience` | TEXT | NN |  |
| `owner_email` | TEXT | NN |  |
| `status` | TEXT | NN, default `'draft'` |  |
| `customer_message` | TEXT | NN |  |
| `internal_context` | TEXT | NN |  |
| `intended_channels` | TEXT | NN, default `'[]'` |  |
| `update_due_at` | TEXT | NN |  |
| `revision` | INTEGER | NN, default `1` |  |
| `approved_by` | TEXT |  |  |
| `approved_at` | TEXT |  |  |
| `external_delivery_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `service_communication_number_unique`

Indexes: `service_communication_owner_idx`, `service_communication_due_idx`, `service_communication_major_status_idx`

### `service_communication_events`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `communication_id` | TEXT | NN | `service_communication_records.id` |
| `event_type` | TEXT | NN |  |
| `actor_email` | TEXT | NN |  |
| `body` | TEXT | NN |  |
| `evidence` | TEXT | NN, default `'{}'` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `service_communication_events_type_time_idx`, `service_communication_events_record_time_idx`

### `restoration_validations`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `validation_number` | TEXT | NN |  |
| `major_incident_id` | TEXT | NN | `major_incident_records.id` |
| `incident_id` | TEXT | NN | `incidents.id` |
| `owner_email` | TEXT | NN |  |
| `status` | TEXT | NN, default `'observing'` |  |
| `observation_minutes` | INTEGER | NN |  |
| `started_at` | TEXT | NN |  |
| `observation_ends_at` | TEXT | NN |  |
| `baseline_note` | TEXT | NN |  |
| `readiness_verified_by` | TEXT |  |  |
| `readiness_verified_at` | TEXT |  |  |
| `incident_changes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `restoration_validation_major_unique`, `restoration_validation_number_unique`

Indexes: `restoration_validation_owner_idx`, `restoration_validation_status_end_idx`

### `restoration_evidence`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `validation_id` | TEXT | NN | `restoration_validations.id` |
| `gate_key` | TEXT | NN |  |
| `state` | TEXT | NN |  |
| `detail` | TEXT | NN |  |
| `actor_email` | TEXT | NN |  |
| `evidence` | TEXT | NN, default `'{}'` |  |
| `observed_at` | TEXT | NN |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `restoration_evidence_state_time_idx`, `restoration_evidence_validation_gate_time_idx`

### `incident_reviews`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `review_number` | TEXT | NN |  |
| `incident_id` | TEXT | NN | `incidents.id` |
| `title` | TEXT | NN |  |
| `status` | TEXT | NN, default `'draft'` |  |
| `owner_email` | TEXT | NN |  |
| `impact_summary` | TEXT | NN, default `''` |  |
| `root_cause` | TEXT | NN, default `''` |  |
| `contributing_factors` | TEXT | NN, default `'[]'` |  |
| `downtime_minutes` | INTEGER | NN, default `0` |  |
| `due_at` | TEXT | NN |  |
| `approved_by` | TEXT |  |  |
| `approved_at` | TEXT |  |  |
| `revision` | INTEGER | NN, default `1` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `incident_reviews_incident_unique`, `incident_reviews_number_unique`

Indexes: `incident_reviews_owner_idx`, `incident_reviews_status_due_idx`

### `corrective_actions`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `action_number` | TEXT | NN |  |
| `review_id` | TEXT | NN | `incident_reviews.id` |
| `title` | TEXT | NN |  |
| `owner_email` | TEXT | NN |  |
| `due_at` | TEXT | NN |  |
| `status` | TEXT | NN, default `'open'` |  |
| `verification_evidence` | TEXT |  |  |
| `verified_by` | TEXT |  |  |
| `verified_at` | TEXT |  |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `corrective_actions_number_unique`

Indexes: `corrective_actions_owner_due_idx`, `corrective_actions_review_status_idx`

### `problem_records`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `problem_number` | TEXT | NN |  |
| `title` | TEXT | NN |  |
| `domain` | TEXT | NN |  |
| `priority` | TEXT | NN |  |
| `status` | TEXT | NN, default `'investigating'` |  |
| `owner_email` | TEXT | NN |  |
| `suspected_cause` | TEXT | NN, default `''` |  |
| `root_cause` | TEXT | NN, default `''` |  |
| `workaround` | TEXT | NN, default `''` |  |
| `permanent_fix` | TEXT | NN, default `''` |  |
| `observation_started_at` | TEXT |  |  |
| `observation_days` | INTEGER | NN, default `7` |  |
| `closed_at` | TEXT |  |  |
| `closed_by` | TEXT |  |  |
| `created_by` | TEXT | NN |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `problem_records_number_unique`

Indexes: `problem_records_owner_idx`, `problem_records_status_priority_idx`

### `problem_events`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `problem_id` | TEXT | NN | `problem_records.id` |
| `event_type` | TEXT | NN |  |
| `actor_email` | TEXT | NN |  |
| `from_status` | TEXT |  |  |
| `to_status` | TEXT | NN |  |
| `note` | TEXT |  |  |
| `evidence` | TEXT | NN, default `'{}'` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `problem_events_actor_time_idx`, `problem_events_problem_time_idx`

### `problem_incident_links`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `problem_id` | TEXT | NN | `problem_records.id` |
| `incident_id` | TEXT | NN | `incidents.id` |
| `linked_by` | TEXT | NN |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `problem_incident_link_unique`

Indexes: `problem_incident_problem_idx`, `problem_incident_incident_idx`

### `known_error_records`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `known_error_number` | TEXT | NN |  |
| `problem_id` | TEXT | NN | `problem_records.id` |
| `symptom` | TEXT | NN |  |
| `workaround` | TEXT | NN |  |
| `status` | TEXT | NN, default `'published'` |  |
| `published_by` | TEXT | NN |  |
| `published_at` | TEXT | NN |  |
| `retired_by` | TEXT |  |  |
| `retired_at` | TEXT |  |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `known_error_records_number_unique`

Indexes: `known_error_problem_status_idx`

## Operations workflow

### `duty_assignments`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `operator_id` | TEXT | NN | `operators.id` |
| `duty_role` | TEXT | NN |  |
| `starts_at` | TEXT | NN |  |
| `ends_at` | TEXT | NN |  |
| `status` | TEXT | NN, default `'scheduled'` |  |
| `created_by` | TEXT | NN |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `duty_assignments_status_idx`, `duty_assignments_operator_window_idx`, `duty_assignments_role_window_idx`

### `shift_handovers`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `handover_number` | TEXT | NN |  |
| `status` | TEXT | NN, default `'draft'` |  |
| `summary` | TEXT | NN |  |
| `outgoing_operator` | TEXT | NN |  |
| `incoming_operator` | TEXT |  |  |
| `evidence_as_of` | TEXT | NN |  |
| `prepared_at` | TEXT | NN |  |
| `ready_at` | TEXT |  |  |
| `accepted_at` | TEXT |  |  |
| `snapshot` | TEXT | NN, default `'{}'` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `shift_handovers_number_unique`

Indexes: `shift_handovers_outgoing_idx`, `shift_handovers_status_time_idx`

### `handover_items`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `handover_id` | TEXT | NN | `shift_handovers.id` |
| `priority` | TEXT | NN |  |
| `title` | TEXT | NN |  |
| `detail` | TEXT | NN |  |
| `source_type` | TEXT | NN |  |
| `source_id` | TEXT |  |  |
| `owner` | TEXT | NN |  |
| `due_at` | TEXT |  |  |
| `status` | TEXT | NN, default `'open'` |  |
| `evidence` | TEXT | NN, default `'{}'` |  |
| `created_by` | TEXT | NN |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `handover_items_status_idx`, `handover_items_source_idx`, `handover_items_handover_priority_idx`

### `handover_notes`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `handover_id` | TEXT | NN | `shift_handovers.id` |
| `note_type` | TEXT | NN, default `'operator_note'` |  |
| `body` | TEXT | NN |  |
| `author_email` | TEXT | NN |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `handover_notes_author_idx`, `handover_notes_handover_time_idx`

### `field_work_orders`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `work_number` | TEXT | NN |  |
| `title` | TEXT | NN |  |
| `source_type` | TEXT | NN |  |
| `source_id` | TEXT | NN |  |
| `site` | TEXT | NN |  |
| `region` | TEXT |  |  |
| `priority` | TEXT | NN |  |
| `status` | TEXT | NN, default `'assigned'` |  |
| `objective` | TEXT | NN |  |
| `access_note` | TEXT | NN, default `''` |  |
| `required_items` | TEXT | NN, default `'[]'` |  |
| `due_at` | TEXT | NN |  |
| `owner_email` | TEXT | NN |  |
| `assigned_operator_id` | TEXT | NN | `operators.id` |
| `created_by` | TEXT | NN |  |
| `accepted_by` | TEXT |  |  |
| `accepted_at` | TEXT |  |  |
| `completed_by` | TEXT |  |  |
| `completed_at` | TEXT |  |  |
| `verified_by` | TEXT |  |  |
| `verified_at` | TEXT |  |  |
| `external_dispatch_enabled` | INTEGER | NN, default `false` |  |
| `inventory_actions_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `field_work_orders_source_unique`, `field_work_orders_number_unique`

Indexes: `field_work_orders_priority_idx`, `field_work_orders_assignee_idx`, `field_work_orders_status_due_idx`

### `field_work_events`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `work_order_id` | TEXT | NN | `field_work_orders.id` |
| `event_type` | TEXT | NN |  |
| `actor_email` | TEXT | NN |  |
| `from_status` | TEXT |  |  |
| `to_status` | TEXT | NN |  |
| `body` | TEXT | NN |  |
| `evidence` | TEXT | NN, default `'{}'` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `field_work_events_type_time_idx`, `field_work_events_order_time_idx`

### `knowledge_articles`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `article_number` | TEXT | NN |  |
| `title` | TEXT | NN |  |
| `category` | TEXT | NN |  |
| `audience` | TEXT | NN |  |
| `owner_email` | TEXT | NN |  |
| `status` | TEXT | NN, default `'draft'` |  |
| `source_type` | TEXT | NN |  |
| `source_id` | TEXT | NN |  |
| `current_revision` | INTEGER | NN, default `1` |  |
| `review_due_at` | TEXT |  |  |
| `published_at` | TEXT |  |  |
| `published_by` | TEXT |  |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `knowledge_articles_number_unique`

Indexes: `knowledge_articles_source_idx`, `knowledge_articles_owner_idx`, `knowledge_articles_status_review_idx`

### `knowledge_revisions`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `article_id` | TEXT | NN | `knowledge_articles.id` |
| `revision` | INTEGER | NN |  |
| `summary` | TEXT | NN |  |
| `steps` | TEXT | NN, default `'[]'` |  |
| `status` | TEXT | NN, default `'draft'` |  |
| `created_by` | TEXT | NN |  |
| `approved_by` | TEXT |  |  |
| `approved_at` | TEXT |  |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `knowledge_revision_unique`

Indexes: `knowledge_revision_article_status_idx`

### `change_requests`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `change_number` | TEXT | NN |  |
| `title` | TEXT | NN |  |
| `summary` | TEXT | NN |  |
| `change_type` | TEXT | NN |  |
| `risk` | TEXT | NN |  |
| `status` | TEXT | NN, default `'pending_approval'` |  |
| `requested_by` | TEXT | NN |  |
| `approved_by` | TEXT |  |  |
| `maintenance_start` | TEXT | NN |  |
| `maintenance_end` | TEXT | NN |  |
| `rollback_plan` | TEXT | NN |  |
| `validation_plan` | TEXT | NN |  |
| `target_device_ids` | TEXT | NN, default `'[]'` |  |
| `customer_impact_estimate` | INTEGER | NN, default `0` |  |
| `submitted_at` | TEXT | NN |  |
| `approved_at` | TEXT |  |  |
| `started_at` | TEXT |  |  |
| `completed_at` | TEXT |  |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `change_requests_number_unique`

Indexes: `change_requests_requester_idx`, `change_requests_status_window_idx`

### `change_events`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `change_id` | TEXT | NN | `change_requests.id` |
| `event_type` | TEXT | NN |  |
| `from_status` | TEXT |  |  |
| `to_status` | TEXT | NN |  |
| `actor_email` | TEXT | NN |  |
| `note` | TEXT |  |  |
| `evidence` | TEXT | NN, default `'{}'` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `change_events_actor_time_idx`, `change_events_change_time_idx`

### `automation_runbooks`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `runbook_number` | TEXT | NN |  |
| `name` | TEXT | NN |  |
| `purpose` | TEXT | NN |  |
| `scope` | TEXT | NN |  |
| `risk` | TEXT | NN |  |
| `status` | TEXT | NN, default `'draft'` |  |
| `owner_email` | TEXT | NN |  |
| `source_change_id` | TEXT | NN | `change_requests.id` |
| `steps` | TEXT | NN, default `'[]'` |  |
| `rollback_plan` | TEXT | NN |  |
| `validation_plan` | TEXT | NN |  |
| `version` | INTEGER | NN, default `1` |  |
| `created_by` | TEXT | NN |  |
| `approved_by` | TEXT |  |  |
| `approved_at` | TEXT |  |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `automation_runbooks_number_unique`

Indexes: `automation_runbooks_owner_idx`, `automation_runbooks_change_idx`, `automation_runbooks_status_risk_idx`

### `automation_runbook_events`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `runbook_id` | TEXT | NN | `automation_runbooks.id` |
| `event_type` | TEXT | NN |  |
| `actor_email` | TEXT | NN |  |
| `body` | TEXT | NN |  |
| `evidence` | TEXT | NN, default `'{}'` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `automation_runbook_events_type_time_idx`, `automation_runbook_events_record_time_idx`

## Commissioning and governed onboarding

### `commissioning_decisions`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `plan_id` | TEXT | NN | `commissioning_plans.id` |
| `decision` | TEXT | NN, default `'blocked'` |  |
| `decided_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `decided_by` | TEXT |  |  |
| `reason` | TEXT | NN |  |
| `evidence_ids` | TEXT | NN, default `'[]'` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `commissioning_decision_state_idx`, `commissioning_decision_plan_time_idx`

### `commissioning_evidence`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `plan_id` | TEXT | NN | `commissioning_plans.id` |
| `phase` | TEXT | NN |  |
| `evidence_type` | TEXT | NN |  |
| `observed_at` | TEXT | NN |  |
| `status` | TEXT | NN, default `'pending'` |  |
| `payload` | TEXT | NN, default `'{}'` |  |
| `recorded_by` | TEXT |  |  |
| `validated_by` | TEXT |  |  |
| `validated_at` | TEXT |  |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `commissioning_evidence_status_idx`, `commissioning_evidence_plan_phase_idx`

### `commissioning_plans`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `device_id` | TEXT |  | `devices.id` |
| `vendor` | TEXT | NN |  |
| `site` | TEXT |  |  |
| `scheduled_start` | TEXT |  |  |
| `scheduled_end` | TEXT |  |  |
| `status` | TEXT | NN, default `'draft'` |  |
| `lead_operator_id` | TEXT |  | `operators.id` |
| `probe_mode` | TEXT | NN, default `'disabled'` |  |
| `required_metrics` | TEXT | NN, default `'[]'` |  |
| `abort_criteria` | TEXT | NN, default `'[]'` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `commissioning_plan_window_idx`, `commissioning_plan_device_idx`, `commissioning_plan_status_idx`

### `commissioning_rehearsals`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `scenario_key` | TEXT | NN |  |
| `vendor` | TEXT | NN |  |
| `expected_decision` | TEXT | NN |  |
| `actual_decision` | TEXT | NN |  |
| `status` | TEXT | NN |  |
| `executed_by` | TEXT | NN |  |
| `started_at` | TEXT | NN |  |
| `completed_at` | TEXT | NN |  |
| `evidence_digest` | TEXT | NN |  |
| `evidence` | TEXT | NN, default `'{}'` |  |
| `synthetic_data` | INTEGER | NN, default `true` |  |
| `production_telemetry_written` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `commissioning_rehearsal_vendor_time_idx`, `commissioning_rehearsal_scenario_time_idx`, `commissioning_rehearsal_status_idx`

### `device_onboarding_activation_requests`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `release_decision_id` | TEXT | NN | `device_onboarding_release_decisions.id` |
| `window_id` | TEXT | NN | `device_onboarding_windows.id` |
| `status` | TEXT | NN, default `'requested'` |  |
| `change_reference` | TEXT | NN |  |
| `rollback_owner` | TEXT | NN |  |
| `rollback_evidence_reference` | TEXT | NN |  |
| `scope_candidate_ids` | TEXT | NN, default `'[]'` |  |
| `manifest_digest` | TEXT | NN |  |
| `requested_by` | TEXT | NN |  |
| `requested_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `expires_at` | TEXT | NN |  |
| `device_contact_authorized` | INTEGER | NN, default `false` |  |
| `credential_execution_authorized` | INTEGER | NN, default `false` |  |
| `activation_authorized` | INTEGER | NN, default `false` |  |
| `network_writes_authorized` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `device_onboarding_activation_expiry_idx`, `device_onboarding_activation_window_status_idx`, `device_onboarding_activation_release_idx`

### `device_onboarding_activation_reviews`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `activation_request_id` | TEXT | NN | `device_onboarding_activation_requests.id` |
| `decision` | TEXT | NN, default `'blocked'` |  |
| `reason` | TEXT | NN |  |
| `request_digest` | TEXT | NN |  |
| `reviewed_by` | TEXT | NN |  |
| `reviewed_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `device_contact_authorized` | INTEGER | NN, default `false` |  |
| `credential_execution_authorized` | INTEGER | NN, default `false` |  |
| `activation_authorized` | INTEGER | NN, default `false` |  |
| `network_writes_authorized` | INTEGER | NN, default `false` |  |
| `execution_permit_issued` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `device_onboarding_activation_review_decision_idx`, `device_onboarding_activation_review_request_time_idx`

### `device_onboarding_creation_decisions`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `creation_request_id` | TEXT | NN | `device_onboarding_creation_requests.id` |
| `decision` | TEXT | NN, default `'blocked'` |  |
| `reason` | TEXT | NN |  |
| `creation_request_digest` | TEXT | NN |  |
| `decided_by` | TEXT | NN |  |
| `decided_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `device_creation_authorized` | INTEGER | NN, default `false` |  |
| `monitoring_activation_authorized` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `device_onboarding_creation_decision_idx`, `device_onboarding_creation_decision_request_time_idx`

### `device_onboarding_creation_executions`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `creation_decision_id` | TEXT | NN | `device_onboarding_creation_decisions.id` |
| `creation_request_id` | TEXT | NN | `device_onboarding_creation_requests.id` |
| `candidate_id` | TEXT | NN | `device_intake_candidates.id` |
| `device_id` | TEXT | NN | `devices.id` |
| `status` | TEXT | NN, default `'reserved'` |  |
| `creation_decision_digest` | TEXT | NN |  |
| `executed_by` | TEXT | NN |  |
| `executed_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `device_created` | INTEGER | NN, default `false` |  |
| `monitoring_activated` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_creation_execution_device_unique`, `device_onboarding_creation_execution_decision_unique`

Indexes: `device_onboarding_creation_execution_status_time_idx`

### `device_onboarding_creation_requests`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `enrollment_review_id` | TEXT | NN | `device_onboarding_enrollment_reviews.id` |
| `enrollment_request_id` | TEXT | NN | `device_onboarding_enrollment_requests.id` |
| `candidate_id` | TEXT | NN | `device_intake_candidates.id` |
| `status` | TEXT | NN, default `'requested'` |  |
| `enrollment_request_digest` | TEXT | NN |  |
| `enrollment_review_digest` | TEXT | NN |  |
| `requested_by` | TEXT | NN |  |
| `requested_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `device_created` | INTEGER | NN, default `false` |  |
| `monitoring_activation_authorized` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_creation_review_unique`

Indexes: `device_onboarding_creation_status_time_idx`, `device_onboarding_creation_candidate_time_idx`

### `device_onboarding_enrollment_requests`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `verification_decision_id` | TEXT | NN | `device_onboarding_verification_decisions.id` |
| `candidate_id` | TEXT | NN | `device_intake_candidates.id` |
| `runtime_permit_id` | TEXT | NN | `device_onboarding_runtime_permits.id` |
| `status` | TEXT | NN, default `'requested'` |  |
| `candidate_snapshot` | TEXT | NN, default `'{}'` |  |
| `evidence_digest` | TEXT | NN |  |
| `monitoring_profile_key` | TEXT | NN, default `'snmp-read-only'` |  |
| `requested_by` | TEXT | NN |  |
| `requested_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `device_creation_authorized` | INTEGER | NN, default `false` |  |
| `monitoring_activation_authorized` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_enrollment_verification_unique`

Indexes: `device_onboarding_enrollment_status_time_idx`, `device_onboarding_enrollment_candidate_time_idx`

### `device_onboarding_enrollment_reviews`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `enrollment_request_id` | TEXT | NN | `device_onboarding_enrollment_requests.id` |
| `decision` | TEXT | NN, default `'blocked'` |  |
| `reason` | TEXT | NN |  |
| `request_digest` | TEXT | NN |  |
| `reviewed_by` | TEXT | NN |  |
| `reviewed_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `device_creation_authorized` | INTEGER | NN, default `false` |  |
| `monitoring_activation_authorized` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `device_onboarding_enrollment_review_decision_idx`, `device_onboarding_enrollment_review_request_time_idx`

### `device_onboarding_execution_receipts`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `permit_consumption_id` | TEXT | NN | `device_onboarding_permit_consumptions.id` |
| `runtime_permit_id` | TEXT | NN | `device_onboarding_runtime_permits.id` |
| `collector_id` | TEXT | NN | `collectors.id` |
| `candidate_id` | TEXT | NN | `device_intake_candidates.id` |
| `idempotency_key` | TEXT | NN |  |
| `operation` | TEXT | NN |  |
| `outcome` | TEXT | NN |  |
| `observed_at` | TEXT | NN |  |
| `response_digest` | TEXT | NN |  |
| `error_code` | TEXT |  |  |
| `device_contact_attempted` | INTEGER | NN, default `true` |  |
| `credential_execution_attempted` | INTEGER | NN, default `true` |  |
| `snmp_set_attempted` | INTEGER | NN, default `false` |  |
| `network_writes_attempted` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_execution_idempotency_unique`

Indexes: `device_onboarding_execution_candidate_time_idx`, `device_onboarding_execution_permit_time_idx`

### `device_onboarding_monitoring_activation_requests`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `creation_execution_id` | TEXT | NN | `device_onboarding_creation_executions.id` |
| `device_id` | TEXT | NN | `devices.id` |
| `candidate_id` | TEXT | NN | `device_intake_candidates.id` |
| `status` | TEXT | NN, default `'requested'` |  |
| `creation_execution_digest` | TEXT | NN |  |
| `monitoring_profile_key` | TEXT | NN, default `'snmp-read-only'` |  |
| `collector_id` | TEXT | NN | `collectors.id` |
| `credential_reference_id` | TEXT | NN | `credential_references.id` |
| `requested_by` | TEXT | NN |  |
| `requested_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `monitoring_activation_authorized` | INTEGER | NN, default `false` |  |
| `device_contact_authorized` | INTEGER | NN, default `false` |  |
| `credential_execution_authorized` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_monitoring_activation_execution_unique`

Indexes: `device_onboarding_monitoring_activation_status_time_idx`, `device_onboarding_monitoring_activation_device_time_idx`

### `device_onboarding_monitoring_activation_reviews`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `monitoring_activation_request_id` | TEXT | NN | `device_onboarding_monitoring_activation_requests.id` |
| `decision` | TEXT | NN, default `'blocked'` |  |
| `reason` | TEXT | NN |  |
| `request_digest` | TEXT | NN |  |
| `reviewed_by` | TEXT | NN |  |
| `reviewed_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `monitoring_activation_authorized` | INTEGER | NN, default `false` |  |
| `device_contact_authorized` | INTEGER | NN, default `false` |  |
| `credential_execution_authorized` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `device_onboarding_monitoring_activation_review_decision_idx`, `device_onboarding_monitoring_activation_review_request_time_idx`

### `device_onboarding_monitoring_authorization_decisions`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `monitoring_authorization_request_id` | TEXT | NN | `device_onboarding_monitoring_authorization_requests.id` |
| `decision` | TEXT | NN, default `'blocked'` |  |
| `reason` | TEXT | NN |  |
| `authorization_request_digest` | TEXT | NN |  |
| `decided_by` | TEXT | NN |  |
| `decided_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `monitoring_activation_authorized` | INTEGER | NN, default `false` |  |
| `device_contact_authorized` | INTEGER | NN, default `false` |  |
| `credential_execution_authorized` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `device_onboarding_monitoring_authorization_decision_idx`, `device_onboarding_monitoring_authorization_decision_request_time_idx`

### `device_onboarding_monitoring_authorization_requests`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `monitoring_activation_review_id` | TEXT | NN | `device_onboarding_monitoring_activation_reviews.id` |
| `monitoring_activation_request_id` | TEXT | NN | `device_onboarding_monitoring_activation_requests.id` |
| `creation_execution_id` | TEXT | NN | `device_onboarding_creation_executions.id` |
| `device_id` | TEXT | NN | `devices.id` |
| `candidate_id` | TEXT | NN | `device_intake_candidates.id` |
| `status` | TEXT | NN, default `'requested'` |  |
| `monitoring_activation_request_digest` | TEXT | NN |  |
| `monitoring_activation_review_digest` | TEXT | NN |  |
| `requested_by` | TEXT | NN |  |
| `requested_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `monitoring_activation_authorized` | INTEGER | NN, default `false` |  |
| `device_contact_authorized` | INTEGER | NN, default `false` |  |
| `credential_execution_authorized` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_monitoring_authorization_review_unique`

Indexes: `device_onboarding_monitoring_authorization_status_time_idx`, `device_onboarding_monitoring_authorization_device_time_idx`

### `device_onboarding_monitoring_collector_claims`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `monitoring_registration_id` | TEXT | NN | `device_onboarding_monitoring_registrations.id` |
| `device_id` | TEXT | NN | `devices.id` |
| `candidate_id` | TEXT | NN | `device_intake_candidates.id` |
| `collector_id` | TEXT | NN | `collectors.id` |
| `status` | TEXT | NN, default `'claimed'` |  |
| `registration_digest` | TEXT | NN |  |
| `claimed_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `collector_authenticated` | INTEGER | NN, default `true` |  |
| `polling_enabled` | INTEGER | NN, default `false` |  |
| `device_contact_authorized` | INTEGER | NN, default `false` |  |
| `credential_execution_authorized` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_monitoring_collector_claim_registration_unique`

Indexes: `device_onboarding_monitoring_collector_claim_status_idx`, `device_onboarding_monitoring_collector_claim_collector_time_idx`

### `device_onboarding_monitoring_poll_completion_decisions`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `monitoring_poll_execution_start_id` | TEXT | NN | `device_onboarding_monitoring_poll_execution_starts.id` |
| `monitoring_poll_permit_id` | TEXT | NN | `device_onboarding_monitoring_poll_permits.id` |
| `decision` | TEXT | NN, default `'blocked'` |  |
| `reason` | TEXT | NN |  |
| `operation_receipt_ids` | TEXT | NN, default `'[]'` |  |
| `evidence_digest` | TEXT | NN |  |
| `decided_by` | TEXT | NN |  |
| `decided_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `recurring_monitoring_recommended` | INTEGER | NN, default `false` |  |
| `recurring_monitoring_activated` | INTEGER | NN, default `false` |  |
| `alerts_enabled` | INTEGER | NN, default `false` |  |
| `snmp_get_only` | INTEGER | NN, default `true` |  |
| `snmp_set_allowed` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_monitoring_poll_completion_decision_start_unique`

Indexes: `device_onboarding_monitoring_poll_completion_decision_time_idx`

### `device_onboarding_monitoring_poll_decisions`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `monitoring_poll_request_id` | TEXT | NN | `device_onboarding_monitoring_poll_requests.id` |
| `decision` | TEXT | NN, default `'blocked'` |  |
| `reason` | TEXT | NN |  |
| `poll_request_digest` | TEXT | NN |  |
| `decided_by` | TEXT | NN |  |
| `decided_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `bounded_poll_authorized` | INTEGER | NN, default `false` |  |
| `polling_started` | INTEGER | NN, default `false` |  |
| `device_contact_attempted` | INTEGER | NN, default `false` |  |
| `credential_execution_attempted` | INTEGER | NN, default `false` |  |
| `snmp_get_only` | INTEGER | NN, default `true` |  |
| `snmp_set_allowed` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_monitoring_poll_decision_request_unique`

Indexes: `device_onboarding_monitoring_poll_decision_time_idx`

### `device_onboarding_monitoring_poll_execution_decisions`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `monitoring_poll_execution_request_id` | TEXT | NN | `device_onboarding_monitoring_poll_execution_requests.id` |
| `decision` | TEXT | NN, default `'blocked'` |  |
| `reason` | TEXT | NN |  |
| `execution_request_digest` | TEXT | NN |  |
| `decided_by` | TEXT | NN |  |
| `decided_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `permit_consumption_authorized` | INTEGER | NN, default `false` |  |
| `polling_started` | INTEGER | NN, default `false` |  |
| `device_contact_attempted` | INTEGER | NN, default `false` |  |
| `credential_execution_attempted` | INTEGER | NN, default `false` |  |
| `snmp_get_only` | INTEGER | NN, default `true` |  |
| `snmp_set_allowed` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_monitoring_poll_execution_decision_request_unique`

Indexes: `device_onboarding_monitoring_poll_execution_decision_time_idx`

### `device_onboarding_monitoring_poll_execution_requests`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `monitoring_poll_preflight_attestation_id` | TEXT | NN | `device_onboarding_monitoring_poll_preflight_attestations.id` |
| `monitoring_poll_permit_id` | TEXT | NN | `device_onboarding_monitoring_poll_permits.id` |
| `collector_id` | TEXT | NN | `collectors.id` |
| `preflight_digest` | TEXT | NN |  |
| `requested_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `collector_authenticated` | INTEGER | NN, default `true` |  |
| `execution_requested` | INTEGER | NN, default `true` |  |
| `polling_authorized` | INTEGER | NN, default `false` |  |
| `polling_started` | INTEGER | NN, default `false` |  |
| `device_contact_attempted` | INTEGER | NN, default `false` |  |
| `credential_execution_attempted` | INTEGER | NN, default `false` |  |
| `snmp_get_only` | INTEGER | NN, default `true` |  |
| `snmp_set_allowed` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_monitoring_poll_execution_request_preflight_unique`

Indexes: `device_onboarding_monitoring_poll_execution_request_collector_time_idx`

### `device_onboarding_monitoring_poll_execution_starts`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `monitoring_poll_permit_consumption_id` | TEXT | NN | `device_onboarding_monitoring_poll_permit_consumptions.id` |
| `monitoring_poll_permit_id` | TEXT | NN | `device_onboarding_monitoring_poll_permits.id` |
| `collector_id` | TEXT | NN | `collectors.id` |
| `permit_consumption_digest` | TEXT | NN |  |
| `started_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `collector_authenticated` | INTEGER | NN, default `true` |  |
| `execution_started` | INTEGER | NN, default `true` |  |
| `device_contact_attempted` | INTEGER | NN, default `true` |  |
| `credential_execution_attempted` | INTEGER | NN, default `true` |  |
| `outcome_known` | INTEGER | NN, default `false` |  |
| `snmp_get_only` | INTEGER | NN, default `true` |  |
| `snmp_set_allowed` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_monitoring_poll_execution_start_consumption_unique`

Indexes: `device_onboarding_monitoring_poll_execution_start_collector_time_idx`

### `device_onboarding_monitoring_poll_operation_receipts`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `monitoring_poll_execution_start_id` | TEXT | NN | `device_onboarding_monitoring_poll_execution_starts.id` |
| `monitoring_poll_permit_id` | TEXT | NN | `device_onboarding_monitoring_poll_permits.id` |
| `collector_id` | TEXT | NN | `collectors.id` |
| `execution_start_digest` | TEXT | NN |  |
| `operation_key` | TEXT | NN |  |
| `outcome` | TEXT | NN |  |
| `evidence_digest` | TEXT | NN |  |
| `value_count` | INTEGER | NN, default `0` |  |
| `observed_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `collector_authenticated` | INTEGER | NN, default `true` |  |
| `raw_payload_stored` | INTEGER | NN, default `false` |  |
| `secret_values_stored` | INTEGER | NN, default `false` |  |
| `snmp_get_only` | INTEGER | NN, default `true` |  |
| `snmp_set_allowed` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_monitoring_poll_operation_receipt_unique`

Indexes: `device_onboarding_monitoring_poll_operation_receipt_outcome_idx`, `device_onboarding_monitoring_poll_operation_receipt_collector_time_idx`

### `device_onboarding_monitoring_poll_permit_acknowledgements`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `monitoring_poll_permit_id` | TEXT | NN | `device_onboarding_monitoring_poll_permits.id` |
| `collector_id` | TEXT | NN | `collectors.id` |
| `permit_digest` | TEXT | NN |  |
| `acknowledged_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `collector_authenticated` | INTEGER | NN, default `true` |  |
| `execution_requested` | INTEGER | NN, default `false` |  |
| `polling_started` | INTEGER | NN, default `false` |  |
| `device_contact_attempted` | INTEGER | NN, default `false` |  |
| `credential_execution_attempted` | INTEGER | NN, default `false` |  |
| `snmp_set_allowed` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_monitoring_poll_permit_ack_unique`

Indexes: `device_onboarding_monitoring_poll_permit_ack_collector_time_idx`

### `device_onboarding_monitoring_poll_permit_consumptions`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `monitoring_poll_execution_decision_id` | TEXT | NN | `device_onboarding_monitoring_poll_execution_decisions.id` |
| `monitoring_poll_execution_request_id` | TEXT | NN | `device_onboarding_monitoring_poll_execution_requests.id` |
| `monitoring_poll_permit_id` | TEXT | NN | `device_onboarding_monitoring_poll_permits.id` |
| `collector_id` | TEXT | NN | `collectors.id` |
| `execution_decision_digest` | TEXT | NN |  |
| `consumed_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `collector_authenticated` | INTEGER | NN, default `true` |  |
| `permit_consumed` | INTEGER | NN, default `true` |  |
| `polling_started` | INTEGER | NN, default `false` |  |
| `device_contact_attempted` | INTEGER | NN, default `false` |  |
| `credential_execution_attempted` | INTEGER | NN, default `false` |  |
| `snmp_get_only` | INTEGER | NN, default `true` |  |
| `snmp_set_allowed` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_monitoring_poll_permit_consumption_permit_unique`, `device_onboarding_monitoring_poll_permit_consumption_decision_unique`

Indexes: `device_onboarding_monitoring_poll_permit_consumption_collector_time_idx`

### `device_onboarding_monitoring_poll_permits`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `monitoring_poll_decision_id` | TEXT | NN | `device_onboarding_monitoring_poll_decisions.id` |
| `monitoring_poll_request_id` | TEXT | NN | `device_onboarding_monitoring_poll_requests.id` |
| `device_id` | TEXT | NN | `devices.id` |
| `candidate_id` | TEXT | NN | `device_intake_candidates.id` |
| `collector_id` | TEXT | NN | `collectors.id` |
| `status` | TEXT | NN, default `'issued'` |  |
| `poll_decision_digest` | TEXT | NN |  |
| `allowed_operations` | TEXT | NN, default `'[]'` |  |
| `valid_from` | TEXT | NN |  |
| `valid_until` | TEXT | NN |  |
| `issued_by` | TEXT | NN |  |
| `issued_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `bounded_poll_authorized` | INTEGER | NN, default `true` |  |
| `polling_started` | INTEGER | NN, default `false` |  |
| `device_contact_attempted` | INTEGER | NN, default `false` |  |
| `credential_execution_attempted` | INTEGER | NN, default `false` |  |
| `snmp_get_only` | INTEGER | NN, default `true` |  |
| `snmp_set_allowed` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_monitoring_poll_permit_decision_unique`

Indexes: `device_onboarding_monitoring_poll_permit_status_time_idx`, `device_onboarding_monitoring_poll_permit_collector_time_idx`

### `device_onboarding_monitoring_poll_preflight_attestations`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `monitoring_poll_permit_acknowledgement_id` | TEXT | NN | `device_onboarding_monitoring_poll_permit_acknowledgements.id` |
| `monitoring_poll_permit_id` | TEXT | NN | `device_onboarding_monitoring_poll_permits.id` |
| `collector_id` | TEXT | NN | `collectors.id` |
| `acknowledgement_digest` | TEXT | NN |  |
| `collector_version` | TEXT | NN |  |
| `transport` | TEXT | NN, default `'wireguard'` |  |
| `target_route_present` | INTEGER | NN, default `false` |  |
| `credential_reference_resolvable` | INTEGER | NN, default `false` |  |
| `snmp_client_ready` | INTEGER | NN, default `false` |  |
| `attested_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `collector_authenticated` | INTEGER | NN, default `true` |  |
| `execution_requested` | INTEGER | NN, default `false` |  |
| `polling_started` | INTEGER | NN, default `false` |  |
| `device_contact_attempted` | INTEGER | NN, default `false` |  |
| `credential_execution_attempted` | INTEGER | NN, default `false` |  |
| `snmp_set_allowed` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_monitoring_poll_preflight_ack_unique`

Indexes: `device_onboarding_monitoring_poll_preflight_collector_time_idx`

### `device_onboarding_monitoring_poll_requests`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `monitoring_collector_claim_id` | TEXT | NN | `device_onboarding_monitoring_collector_claims.id` |
| `monitoring_registration_id` | TEXT | NN | `device_onboarding_monitoring_registrations.id` |
| `device_id` | TEXT | NN | `devices.id` |
| `candidate_id` | TEXT | NN | `device_intake_candidates.id` |
| `collector_id` | TEXT | NN | `collectors.id` |
| `status` | TEXT | NN, default `'requested'` |  |
| `collector_claim_digest` | TEXT | NN |  |
| `allowed_operations` | TEXT | NN, default `'[]'` |  |
| `proposed_start` | TEXT | NN |  |
| `proposed_end` | TEXT | NN |  |
| `requested_by` | TEXT | NN |  |
| `requested_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `polling_authorized` | INTEGER | NN, default `false` |  |
| `device_contact_authorized` | INTEGER | NN, default `false` |  |
| `credential_execution_authorized` | INTEGER | NN, default `false` |  |
| `snmp_get_only` | INTEGER | NN, default `true` |  |
| `snmp_set_allowed` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_monitoring_poll_claim_unique`

Indexes: `device_onboarding_monitoring_poll_status_time_idx`, `device_onboarding_monitoring_poll_collector_time_idx`

### `device_onboarding_monitoring_registrations`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `monitoring_authorization_decision_id` | TEXT | NN | `device_onboarding_monitoring_authorization_decisions.id` |
| `monitoring_authorization_request_id` | TEXT | NN | `device_onboarding_monitoring_authorization_requests.id` |
| `device_id` | TEXT | NN | `devices.id` |
| `candidate_id` | TEXT | NN | `device_intake_candidates.id` |
| `collector_id` | TEXT | NN | `collectors.id` |
| `credential_reference_id` | TEXT | NN | `credential_references.id` |
| `monitoring_profile_key` | TEXT | NN, default `'snmp-read-only'` |  |
| `status` | TEXT | NN, default `'registered'` |  |
| `authorization_decision_digest` | TEXT | NN |  |
| `registered_by` | TEXT | NN |  |
| `registered_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `monitoring_target_registered` | INTEGER | NN, default `true` |  |
| `polling_enabled` | INTEGER | NN, default `false` |  |
| `device_contact_attempted` | INTEGER | NN, default `false` |  |
| `credential_execution_attempted` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_monitoring_registration_device_unique`, `device_onboarding_monitoring_registration_decision_unique`

Indexes: `device_onboarding_monitoring_registration_status_time_idx`

### `device_onboarding_permit_consumptions`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `runtime_permit_id` | TEXT | NN | `device_onboarding_runtime_permits.id` |
| `collector_id` | TEXT | NN | `collectors.id` |
| `candidate_ids` | TEXT | NN, default `'[]'` |  |
| `runtime_permit_digest` | TEXT | NN |  |
| `consumed_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `device_contact_attempted` | INTEGER | NN, default `false` |  |
| `credential_execution_attempted` | INTEGER | NN, default `false` |  |
| `network_writes_attempted` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_permit_consumption_unique`

Indexes: `device_onboarding_permit_consumption_time_idx`

### `device_onboarding_permit_decisions`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `permit_request_id` | TEXT | NN | `device_onboarding_permit_requests.id` |
| `decision` | TEXT | NN, default `'blocked'` |  |
| `reason` | TEXT | NN |  |
| `permit_request_digest` | TEXT | NN |  |
| `decided_by` | TEXT | NN |  |
| `decided_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `device_contact_authorized` | INTEGER | NN, default `false` |  |
| `credential_execution_authorized` | INTEGER | NN, default `false` |  |
| `activation_authorized` | INTEGER | NN, default `false` |  |
| `network_writes_authorized` | INTEGER | NN, default `false` |  |
| `execution_permit_issued` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `device_onboarding_permit_decision_idx`, `device_onboarding_permit_decision_request_time_idx`

### `device_onboarding_permit_requests`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `activation_review_id` | TEXT | NN | `device_onboarding_activation_reviews.id` |
| `activation_request_id` | TEXT | NN | `device_onboarding_activation_requests.id` |
| `window_id` | TEXT | NN | `device_onboarding_windows.id` |
| `status` | TEXT | NN, default `'requested'` |  |
| `executor_operator_id` | TEXT | NN | `operators.id` |
| `proposed_start` | TEXT | NN |  |
| `proposed_end` | TEXT | NN |  |
| `scope_candidate_ids` | TEXT | NN, default `'[]'` |  |
| `review_digest` | TEXT | NN |  |
| `requested_by` | TEXT | NN |  |
| `requested_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `device_contact_authorized` | INTEGER | NN, default `false` |  |
| `credential_execution_authorized` | INTEGER | NN, default `false` |  |
| `activation_authorized` | INTEGER | NN, default `false` |  |
| `network_writes_authorized` | INTEGER | NN, default `false` |  |
| `execution_permit_issued` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `device_onboarding_permit_time_idx`, `device_onboarding_permit_window_status_idx`, `device_onboarding_permit_review_idx`

### `device_onboarding_permit_revocations`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `permit_request_id` | TEXT | NN | `device_onboarding_permit_requests.id` |
| `permit_decision_id` | TEXT |  | `device_onboarding_permit_decisions.id` |
| `reason` | TEXT | NN |  |
| `permit_request_digest` | TEXT | NN |  |
| `revoked_by` | TEXT | NN |  |
| `revoked_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `device_contact_authorized` | INTEGER | NN, default `false` |  |
| `credential_execution_authorized` | INTEGER | NN, default `false` |  |
| `activation_authorized` | INTEGER | NN, default `false` |  |
| `network_writes_authorized` | INTEGER | NN, default `false` |  |
| `execution_permit_issued` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_permit_revocation_request_unique`

Indexes: `device_onboarding_permit_revocation_time_idx`

### `device_onboarding_preflight_evidence`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `window_id` | TEXT | NN | `device_onboarding_windows.id` |
| `check_key` | TEXT | NN |  |
| `status` | TEXT | NN, default `'pending'` |  |
| `evidence_digest` | TEXT | NN |  |
| `details` | TEXT | NN, default `'{}'` |  |
| `recorded_by` | TEXT | NN |  |
| `recorded_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `validated_by` | TEXT |  |  |
| `validated_at` | TEXT |  |  |
| `device_contact_enabled` | INTEGER | NN, default `false` |  |
| `credential_execution_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `device_onboarding_preflight_status_time_idx`, `device_onboarding_preflight_window_check_idx`

### `device_onboarding_recurring_monitoring_activation_decisions`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `recurring_monitoring_activation_review_id` | TEXT | NN | `device_onboarding_recurring_monitoring_activation_reviews.id` |
| `recurring_monitoring_activation_request_id` | TEXT | NN | `device_onboarding_recurring_monitoring_activation_requests.id` |
| `decision` | TEXT | NN, default `'blocked'` |  |
| `reason` | TEXT | NN |  |
| `activation_review_digest` | TEXT | NN |  |
| `decided_by` | TEXT | NN |  |
| `decided_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `recurring_monitoring_authorized` | INTEGER | NN, default `false` |  |
| `polling_started` | INTEGER | NN, default `false` |  |
| `alerts_enabled` | INTEGER | NN, default `false` |  |
| `snmp_get_only` | INTEGER | NN, default `true` |  |
| `snmp_set_allowed` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_recurring_activation_decision_review_unique`

Indexes: `device_onboarding_recurring_activation_decision_time_idx`

### `device_onboarding_recurring_monitoring_activation_requests`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `monitoring_poll_completion_decision_id` | TEXT | NN | `device_onboarding_monitoring_poll_completion_decisions.id` |
| `monitoring_poll_execution_start_id` | TEXT | NN | `device_onboarding_monitoring_poll_execution_starts.id` |
| `device_id` | TEXT | NN | `devices.id` |
| `candidate_id` | TEXT | NN | `device_intake_candidates.id` |
| `collector_id` | TEXT | NN | `collectors.id` |
| `status` | TEXT | NN, default `'requested'` |  |
| `completion_decision_digest` | TEXT | NN |  |
| `poll_interval_seconds` | INTEGER | NN, default `60` |  |
| `allowed_operations` | TEXT | NN, default `'[]'` |  |
| `requested_by` | TEXT | NN |  |
| `requested_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `recurring_monitoring_authorized` | INTEGER | NN, default `false` |  |
| `polling_started` | INTEGER | NN, default `false` |  |
| `alerts_enabled` | INTEGER | NN, default `false` |  |
| `snmp_get_only` | INTEGER | NN, default `true` |  |
| `snmp_set_allowed` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_recurring_activation_completion_unique`

Indexes: `device_onboarding_recurring_activation_collector_idx`, `device_onboarding_recurring_activation_status_time_idx`

### `device_onboarding_recurring_monitoring_activation_reviews`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `recurring_monitoring_activation_request_id` | TEXT | NN | `device_onboarding_recurring_monitoring_activation_requests.id` |
| `decision` | TEXT | NN, default `'blocked'` |  |
| `reason` | TEXT | NN |  |
| `activation_request_digest` | TEXT | NN |  |
| `reviewed_by` | TEXT | NN |  |
| `reviewed_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `recurring_monitoring_authorized` | INTEGER | NN, default `false` |  |
| `polling_started` | INTEGER | NN, default `false` |  |
| `alerts_enabled` | INTEGER | NN, default `false` |  |
| `snmp_get_only` | INTEGER | NN, default `true` |  |
| `snmp_set_allowed` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_recurring_activation_review_request_unique`

Indexes: `device_onboarding_recurring_activation_review_decision_time_idx`

### `device_onboarding_recurring_monitoring_program_evidence`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `version` | INTEGER | NN |  |
| `gate_key` | TEXT | NN |  |
| `recurring_monitoring_schedule_claim_id` | TEXT | NN | `device_onboarding_recurring_monitoring_schedule_claims.id` |
| `parent_evidence_id` | TEXT |  |  |
| `state` | TEXT | NN, default `'accepted'` |  |
| `reason` | TEXT | NN |  |
| `input_digest` | TEXT | NN |  |
| `actor_email` | TEXT | NN |  |
| `recorded_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `runtime_authority_granted` | INTEGER | NN, default `false` |  |
| `polling_started` | INTEGER | NN, default `false` |  |
| `alerts_enabled` | INTEGER | NN, default `false` |  |
| `credential_values_stored` | INTEGER | NN, default `false` |  |
| `snmp_set_allowed` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_recurring_program_claim_version_unique`

Indexes: `device_onboarding_recurring_program_parent_idx`, `device_onboarding_recurring_program_gate_time_idx`

### `device_onboarding_recurring_monitoring_schedule_claims`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `recurring_monitoring_schedule_id` | TEXT | NN | `device_onboarding_recurring_monitoring_schedules.id` |
| `device_id` | TEXT | NN | `devices.id` |
| `collector_id` | TEXT | NN | `collectors.id` |
| `status` | TEXT | NN, default `'claimed'` |  |
| `schedule_digest` | TEXT | NN |  |
| `claimed_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `collector_authenticated` | INTEGER | NN, default `true` |  |
| `polling_started` | INTEGER | NN, default `false` |  |
| `alerts_enabled` | INTEGER | NN, default `false` |  |
| `credential_values_returned` | INTEGER | NN, default `false` |  |
| `snmp_get_only` | INTEGER | NN, default `true` |  |
| `snmp_set_allowed` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_recurring_schedule_claim_unique`

Indexes: `device_onboarding_recurring_schedule_claim_collector_idx`

### `device_onboarding_recurring_monitoring_schedules`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `recurring_monitoring_activation_decision_id` | TEXT | NN | `device_onboarding_recurring_monitoring_activation_decisions.id` |
| `recurring_monitoring_activation_request_id` | TEXT | NN | `device_onboarding_recurring_monitoring_activation_requests.id` |
| `device_id` | TEXT | NN | `devices.id` |
| `candidate_id` | TEXT | NN | `device_intake_candidates.id` |
| `collector_id` | TEXT | NN | `collectors.id` |
| `status` | TEXT | NN, default `'registered'` |  |
| `activation_decision_digest` | TEXT | NN |  |
| `poll_interval_seconds` | INTEGER | NN, default `60` |  |
| `allowed_operations` | TEXT | NN, default `'[]'` |  |
| `registered_by` | TEXT | NN |  |
| `registered_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `recurring_monitoring_authorized` | INTEGER | NN, default `true` |  |
| `polling_started` | INTEGER | NN, default `false` |  |
| `alerts_enabled` | INTEGER | NN, default `false` |  |
| `snmp_get_only` | INTEGER | NN, default `true` |  |
| `snmp_set_allowed` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_recurring_schedule_device_unique`, `device_onboarding_recurring_schedule_decision_unique`

Indexes: `device_onboarding_recurring_schedule_collector_idx`

### `device_onboarding_release_decisions`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `window_id` | TEXT | NN | `device_onboarding_windows.id` |
| `decision` | TEXT | NN, default `'blocked'` |  |
| `reason` | TEXT | NN |  |
| `evidence_ids` | TEXT | NN, default `'[]'` |  |
| `manifest_digest` | TEXT | NN |  |
| `decided_by` | TEXT | NN |  |
| `decided_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `device_contact_enabled` | INTEGER | NN, default `false` |  |
| `credential_execution_enabled` | INTEGER | NN, default `false` |  |
| `activation_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `device_onboarding_release_decision_idx`, `device_onboarding_release_window_time_idx`

### `device_onboarding_runtime_permits`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `permit_decision_id` | TEXT | NN | `device_onboarding_permit_decisions.id` |
| `permit_request_id` | TEXT | NN | `device_onboarding_permit_requests.id` |
| `window_id` | TEXT | NN | `device_onboarding_windows.id` |
| `status` | TEXT | NN, default `'issued'` |  |
| `executor_operator_id` | TEXT | NN | `operators.id` |
| `scope_candidate_ids` | TEXT | NN, default `'[]'` |  |
| `permit_request_digest` | TEXT | NN |  |
| `capability_policy` | TEXT | NN, default `'{}'` |  |
| `issued_by` | TEXT | NN |  |
| `issued_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `valid_from` | TEXT | NN |  |
| `valid_until` | TEXT | NN |  |
| `device_contact_authorized` | INTEGER | NN, default `true` |  |
| `credential_execution_authorized` | INTEGER | NN, default `true` |  |
| `activation_authorized` | INTEGER | NN, default `true` |  |
| `snmp_get_only` | INTEGER | NN, default `true` |  |
| `snmp_set_allowed` | INTEGER | NN, default `false` |  |
| `network_writes_authorized` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_runtime_permit_decision_unique`

Indexes: `device_onboarding_runtime_permit_status_time_idx`, `device_onboarding_runtime_permit_request_idx`

### `device_onboarding_verification_decisions`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `candidate_id` | TEXT | NN | `device_intake_candidates.id` |
| `runtime_permit_id` | TEXT | NN | `device_onboarding_runtime_permits.id` |
| `permit_consumption_id` | TEXT | NN | `device_onboarding_permit_consumptions.id` |
| `decision` | TEXT | NN, default `'blocked'` |  |
| `reason` | TEXT | NN |  |
| `evidence_receipt_ids` | TEXT | NN, default `'[]'` |  |
| `evidence_digest` | TEXT | NN |  |
| `decided_by` | TEXT | NN |  |
| `decided_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `device_created` | INTEGER | NN, default `false` |  |
| `monitoring_activated` | INTEGER | NN, default `false` |  |
| `probes_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `device_onboarding_verification_decision_idx`, `device_onboarding_verification_permit_time_idx`, `device_onboarding_verification_candidate_time_idx`

### `device_onboarding_waves`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `status` | TEXT | NN, default `'sealed'` |  |
| `candidate_ids` | TEXT | NN, default `'[]'` |  |
| `candidate_count` | INTEGER | NN |  |
| `collector_snapshot` | TEXT | NN, default `'[]'` |  |
| `credential_reference_ids` | TEXT | NN, default `'[]'` |  |
| `manifest_digest` | TEXT | NN |  |
| `prepared_by` | TEXT | NN |  |
| `prepared_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `snmp_set_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `device_onboarding_wave_digest_unique`

Indexes: `device_onboarding_wave_status_time_idx`

### `device_onboarding_windows`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `wave_id` | TEXT | NN | `device_onboarding_waves.id` |
| `lead_operator_id` | TEXT | NN | `operators.id` |
| `scheduled_start` | TEXT | NN |  |
| `scheduled_end` | TEXT | NN |  |
| `status` | TEXT | NN, default `'scheduled'` |  |
| `required_checks` | TEXT | NN, default `'[]'` |  |
| `abort_criteria` | TEXT | NN, default `'[]'` |  |
| `created_by` | TEXT | NN |  |
| `device_contact_enabled` | INTEGER | NN, default `false` |  |
| `credential_execution_enabled` | INTEGER | NN, default `false` |  |
| `network_writes_enabled` | INTEGER | NN, default `false` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `device_onboarding_window_lead_idx`, `device_onboarding_window_status_start_idx`, `device_onboarding_window_wave_idx`

## Platform assurance and resilience

### `backup_runs`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `data_class` | TEXT | NN |  |
| `started_at` | TEXT | NN |  |
| `completed_at` | TEXT |  |  |
| `status` | TEXT | NN |  |
| `checksum` | TEXT |  |  |
| `copy_locations` | TEXT | NN, default `'[]'` |  |
| `retention_until` | TEXT |  |  |
| `evidence` | TEXT | NN, default `'{}'` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `backup_runs_status_idx`, `backup_runs_class_time_idx`

### `restore_exercises`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `backup_run_id` | TEXT | NN | `backup_runs.id` |
| `environment` | TEXT | NN |  |
| `recovery_point_at` | TEXT | NN |  |
| `started_at` | TEXT | NN |  |
| `completed_at` | TEXT |  |  |
| `rto_minutes` | INTEGER | NN |  |
| `actual_minutes` | INTEGER |  |  |
| `status` | TEXT | NN, default `'planned'` |  |
| `approved_by` | TEXT |  |  |
| `validated_by` | TEXT |  |  |
| `evidence` | TEXT | NN, default `'{}'` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `restore_exercises_backup_idx`, `restore_exercises_status_idx`

### `failure_exercises`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `scenario` | TEXT | NN |  |
| `environment` | TEXT | NN |  |
| `expected_control` | TEXT | NN |  |
| `started_at` | TEXT | NN |  |
| `completed_at` | TEXT |  |  |
| `status` | TEXT | NN, default `'planned'` |  |
| `approved_by` | TEXT |  |  |
| `validated_by` | TEXT |  |  |
| `evidence` | TEXT | NN, default `'{}'` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `failure_exercise_started_idx`, `failure_exercise_status_idx`

### `platform_health_checks`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `component` | TEXT | NN |  |
| `signal_type` | TEXT | NN |  |
| `observed_at` | TEXT | NN |  |
| `status` | TEXT | NN |  |
| `freshness_seconds` | INTEGER | NN |  |
| `objective_seconds` | INTEGER | NN |  |
| `evidence` | TEXT | NN, default `'{}'` |  |
| `incident_id` | TEXT |  | `incidents.id` |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `platform_health_status_idx`, `platform_health_component_time_idx`

### `readiness_decisions`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `scope` | TEXT | NN |  |
| `decision` | TEXT | NN, default `'blocked'` |  |
| `decided_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `decided_by` | TEXT |  |  |
| `required_gates` | TEXT | NN, default `'[]'` |  |
| `evidence` | TEXT | NN, default `'{}'` |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `readiness_decision_idx`, `readiness_scope_time_idx`

### `security_control_evidence`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `control_key` | TEXT | NN |  |
| `observed_at` | TEXT | NN |  |
| `status` | TEXT | NN |  |
| `evidence` | TEXT | NN, default `'{}'` |  |
| `validated_by` | TEXT |  |  |
| `expires_at` | TEXT |  |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Indexes: `security_control_status_idx`, `security_control_time_idx`

### `retention_policies`

| Column | Type | Constraints | References |
|---|---|---|---|
| `id` | TEXT | PK, NN |  |
| `data_class` | TEXT | NN |  |
| `raw_days` | INTEGER | NN |  |
| `hourly_days` | INTEGER | NN |  |
| `daily_days` | INTEGER | NN |  |
| `status` | TEXT | NN, default `'draft'` |  |
| `updated_by` | TEXT | NN |  |
| `created_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |
| `updated_at` | TEXT | NN, default `CURRENT_TIMESTAMP` |  |

Unique indexes: `retention_data_class_unique`

Indexes: `retention_status_idx`
