<!--
  Bamboo - DX-OS Open-Core
  @version 1.0.1
  @author CTUBamboo
  @copyright Copyright 2026 Bamboo
  @license Apache-2.0
  @see https://github.com/ThanhNLT/CTU_Bamboo, Bamboo project

  Licensed under the Apache License, Version 2.0 (the "License");
  you may not use this file except in compliance with the License.
  You may obtain a copy of the License at

      http://www.apache.org/licenses/LICENSE-2.0

  Unless required by applicable law or agreed to in writing, software
  distributed under the License is distributed on an "AS IS" BASIS,
  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
  See the License for the specific language governing permissions and
  limitations under the License.
-->

# Contest requirements and the 3-tier architecture

This page summarizes the requirements and rules of the OLP Open Source Software contest 2026 and maps each requirement to
the current state of Bamboo. It is a translation of
[Yêu cầu đề thi và kiến trúc 3 tầng](../tong-quan/01-yeu-cau-va-kien-truc.md); the Vietnamese page is the reference.
Sources (VFOSSA, in Vietnamese):

- Contest brief *Building a Digital Transformation Operating System with Open-Core Technology (DX-OS Open-Core)*,
  published 30/09/2026: <https://vfossa.vn/tin-tuc/de-thi-phan-mem-nguon-mo-olp-2026-798.html>
- Rules and scoring criteria: <https://vfossa.vn/tin-tuc/the-le-olp-phan-mem-nguon-mo-nam-2026-760.html>
- Introduction to the DX-OS model and theme: <https://vfossa.vn/tin-tuc/gioi-thieu-mo-hinh-dx-os-va-chu-de-cuoc-thi-phan-mem-nguon-mo-olp-2026-761.html>

The mapping below was last updated on 29/10/2026. Detailed limits and the roadmap are in the README, section
*Kiến trúc hệ thống → Đang làm và dự kiến* (System architecture → In progress and planned).

## 1. Contest requirements

### Mandatory (section 3 of the brief)

- **Tier 1: a headless core platform (PaaS)** with no user interface, providing at least: Identity/SSO, an API Gateway,
  management of structured and unstructured data, and a Workflow engine.
- **Tier 2: at least one application with a user interface** in one of the four spaces H, P, D, I, using Tier 1 services.

### Four design principles (section 4)

1. Separate functions by data lifecycle and velocity: transactions in OLTP, historical data pushed automatically to a data lake.
2. Converge administrative (IT) and operational (OT) data: a real-time digital twin.
3. Next-generation data governance: lineage, provenance and data quality shown on reports.
4. Zero-Trust combined with GitOps: malware quarantine at the edge, infrastructure as code, self-healing.

The 7-layer technology table in the brief is only an example; teams are free to choose their technologies.

### Rules

- **Eligibility:** open source software under an OSI-approved license, with source code freely accessible on the Internet.
- **PoF criteria (50 points, repositories judged 7–9/12/2026):** repository on the Internet (5), OSI license (10),
  releases (5), building from source (10), libraries and bundled packages (10), documentation and communication (10).
- **Product criteria (50 points, final on 10/12/2026):** originality, completeness, usability, sustainable development,
  presentation and community engagement (10 each).
- **Submission:** email to `olpvietnam@vaip.vn` and `thuky@vfossa.vn` with subject
  `BÀI THI PMNM 2026 - [Tên Đội] - [Tên Trường]` (team name, school name), listing members, mentor, repository link and a
  copyright pledge; deadline **17:00 Sunday 06/12/2026**.
- **Final:** a running system for the demo (putting it on the Internet is encouraged); a 15-minute presentation: solution
  and technology, features and use cases, demo, roadmap.

## 2. PoF criteria mapping

| Criterion | How the repository meets it |
|---|---|
| Repository on the Internet, with a web viewer, actually used | GitHub `ThanhNLT/CTU_Bamboo`: commit history, pull requests, feature branches. The repository must be public before the organizers judge it |
| OSI license stated in every source file | Project header at the top of each file (`@license Apache-2.0` with the Apache-2.0 notice, applied by `tools/header.py` from `docs/Header.txt`); `REUSE.toml` declares licensing for the whole repository per REUSE 3.3, including files that cannot carry a header; data and configuration files that cannot hold comments get a companion `<name>.license` file; checked with `reuse lint` |
| No incompatible licenses | Project code is Apache-2.0; third-party components and their licenses are listed in `NOTICE` |
| Statement of license intent | `NOTICE` (license intent paragraph), README section on licensing |
| Full license text | `LICENSE`, `LICENSES/` |
| Versioned releases in an open format | GitHub Releases following SemVer, `.tar.gz` assets with `SHA256SUMS` (releases 0.1.0–0.3.0 and from 0.5.2 also ship `compose.release.yml` and prebuilt amd64/arm64 images on GHCR); [CHANGELOG](https://github.com/ThanhNLT/CTU_Bamboo/blob/main/CHANGELOG.md) following Keep a Changelog |
| Build-from-source guide, configurable before building, open source tools | [Building and installing from source](../van-hanh/dich-tu-ma-nguon.md): `make up` (Docker Compose) or `make build && make install` (GNU Make, uv, pnpm); configured through command-line variables, `config.mk` or `.env`, without editing source files; `make help` lists the options |
| Runs outside the source tree | `make install PREFIX=...` installs services, the web UI and migrations outside the source tree, run with the `bamboo` command; with Docker, code and configuration live in the images and `make release-compose` generates a `compose.release.yml` that runs from any directory (prebuilt images on GHCR for 0.1.0–0.3.0 and from 0.5.2: `docker compose -f oci://ghcr.io/thanhnlt/bamboo:0.5.2 up -d -y`) |
| Uses existing libraries, no bundling, no patching of dependencies | Dependencies installed from PyPI and npm with pinned versions (`uv.lock`, `pnpm-lock.yaml`); services use official upstream images, unpatched |
| Bug tracker, changelog, readme | GitHub Issues (bug report and feature request templates), GitHub Discussions, `CHANGELOG.md`, `README.md`, `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, `SUPPORT.md`, `SECURITY.md`, Sphinx documentation (`make -C docs html`) |

## 3. The 3-tier architecture

| Tier in the DX-OS framework | In Bamboo |
|---|---|
| Tier 1: Digital Core Services Platform (headless) | The services in `compose.yaml` (including `infra/compose/*.yml`), served only through the APISIX API gateway on `:8000`; no user interface. The OpenBao web UI and Hasura Console are off by default ([ADR #82](#adr-82)); the admin tools that ship with the remaining upstream products (Keycloak Admin, Trino, Mailpit) listen on `127.0.0.1` only and do not go through the API gateway |
| Tier 2: Digital Capability Spaces (H-P-D-I) | The Refine application `apps/web`, calling Tier 1 through `/graphql` ([Platform API](../thiet-ke/08-api-giao-dien.md)) |
| Tier 3: Digital Business Platform | Not built; the Group X scenario is used to describe the direction ([Business scenario](../tong-quan/02-kich-ban-nghiep-vu.md)) |

```text
Browser / app ──► APISIX (Coraza WAF + OWASP CRS, token check at the edge, rate limiting, X-Request-Id)
                    ├── /realms     → Keycloak (OIDC + PKCE, MFA)
                    ├── /graphql    → Hasura ──► PostgreSQL + PostGIS (source of truth, row-level permissions)
                    │                  └── Actions (FastAPI) ──► Flowable, OpenBao, SeaweedFS, Meilisearch, Gotenberg, Ollama...
                    ├── /bms-*      → SeaweedFS S3 (signed links, quarantine bucket)
                    ├── /ingest/*   → batch data ingestion
                    └── /hooks/*    → webhooks that start automated processes
PostgreSQL ── Debezium ──► Kafka ──► Iceberg (bronze) ──► Trino (silver, semantic layer)
```

## 4. Tier 1: mapping by the brief's service groups

Level: **Yes** = implemented and tested; **Partial** = present but simpler than the brief asks; **No** = not yet.

| Group | Subsystem | Implementation | Level |
|---|---|---|---|
| Identity, security | SSO, MFA | Keycloak 26: OIDC + PKCE, one account across many tenants ([ADR #30](#adr-30)), OTP required for platform administrators | Yes |
| | Secrets vault | OpenBao: secrets, a separate AppRole per service, transit encryption of sensitive data ([ADR #25](#adr-25)) | Yes |
| | File quarantine | Quarantine bucket, an always-on built-in scanner, ClamAV enabled by default at the 16 GB RAM profile; **CDR** strips active content and rebuilds images, Office files and PDFs before accepting them ([ADR #70](#adr-70)) | Yes |
| | Digital signatures, PKI, HSM | Ed25519 signing with OpenBao for receipts and audit anchors; PDF signature verification against public CA certificates ([ADR #57](#adr-57)); the OpenBao internal CA issues TLS and service certificates for mTLS ([ADR #76](#adr-76)); documents the system issues (HR decisions, KPI reports, request forms) are PAdES-signed with the organization's public certificate via an HSM (PKCS#11) or a CA's remote signing service (CSC API), usable once the device or account is plugged in ([ADR #94](#adr-94)); not yet tried with a real HSM or CA | Yes |
| Multi-tenancy, network edge | Zero-trust API gateway | APISIX is the single entry point, with token checks at the edge and a WAF ([ADR #34](#adr-34)); internal mTLS with service certificates issued by the OpenBao CA on the MQTT hop and the HTTP hops between the API gateway, Hasura, `actions`, Keycloak and Flowable (`infra/compose/mtls.yml`, on automatically in production, [ADR #76](#adr-76)); connections to PostgreSQL, Kafka and SeaweedFS are not mTLS yet | Yes |
| | PII masking | Presidio with pattern recognizers for Vietnam, masked copies in logs and chat ([ADR #43](#adr-43)) | Yes |
| | Multi-tenancy | `tenant_id` + composite keys + row-level permissions; Hospital X is a separate tenant ([ADR #14](#adr-14)) | Yes |
| | Localization | i18n string catalog: the whole UI is available in English (almost 3,000 strings, `pnpm lint` blocks untranslated strings); server error messages and data remain in Vietnamese | Yes |
| Structured data | OLTP, generated API, row-level permissions | PostgreSQL 17 + Hasura v2 CE (62 tables/views, 99 Actions) | Yes |
| | Versioning, data history | Hash-chained audit log; CDC into Iceberg bronze | Yes |
| | Period-end figure freezing | `kpi.snapshot`, `kpi.freeze` | Yes |
| | Reporting semantic layer | Catalog of metrics and dimensions that generates SQL on Trino; the BI Analytics page (`/i/bi`) draws and saves charts | Yes |
| Unstructured data | Object storage, approval records | SeaweedFS S3, files linked to documents, files retained as evidence ([ADR #26](#adr-26)) | Yes |
| | Full-text index | Tika + Meilisearch, filtered again by permissions ([ADR #36](#adr-36)) | Yes |
| | Template merge for forms | Jinja2 + Gotenberg: request forms, HR decisions, KPI reports ([ADR #37](#adr-37)) | Yes |
| Processes, automation | BPMN | Flowable REST 8; modeled with an in-house BPMN layer on diagram-js ([ADR #81](#adr-81)), sandbox test runs, publishing ([ADR #47](#adr-47)) | Yes |
| | Background scripts | Automated processes: schedules, webhooks, business events; built-in actions and **user-written scripts** (a Python subset run by a safe interpreter, testable right in the designer, [ADR #73](#adr-73)) | Yes |
| | Batch ingestion | `/ingest/*` NDJSON/CSV, dry run, atomic | Yes |
| Operations, monitoring | Tracing, logs | `X-Request-Id` + `obs.log_event` (Vector); OpenTelemetry tracing (Collector → Jaeger) as one continuous trace from the APISIX gateway through Hasura to `actions` and SQL, Prometheus metrics (actions, APISIX, Keycloak), Grafana with prebuilt dashboards and alerts ([ADR #75](#adr-75)) | Yes |
| | Immutable audit | Per-tenant hash chain, signed anchors published outside the database ([ADR #33](#adr-33), [ADR #46](#adr-46)) | Yes |
| | Event bus | Debezium Server + Kafka KRaft ([ADR #38](#adr-38)) | Yes |
| | GitOps | The reconcile script `tools/gitops/reconcile.sh` (Git is the source of truth: it pulls the deployment branch and brings the Compose system back to the declared configuration when the configuration changes or a service stops), run every 5 minutes by a systemd timer or cron, enabled automatically when `BAMBOO_ENV=production` ([ADR #83](#adr-83)); Kubernetes (k3s) manifests generated from compose and an Argo CD Application that syncs from Git, with CI deploying to a temporary k3s cluster ([ADR #95](#adr-95)) | Yes |
| | Backup, restore | Scheduled backups, restore drills that verify the hash chain | Yes |
| Communication | Multi-channel routing | Email, SMS, webhook according to each person's choice | Yes |
| | Real time | GraphQL subscriptions over websocket | Yes |
| | Non-repudiation queue | `msg.queue` with retries, a dead-letter queue, Ed25519 receipts bound to the content hash | Yes |

## 5. The four principles

| Principle | Implementation | Level |
|---|---|---|
| Separation by data lifecycle | OLTP on PostgreSQL; CDC → Kafka → Iceberg bronze → silver views on Trino ([ADR #39](#adr-39), [ADR #40](#adr-40)) | Yes |
| IT/OT convergence | The digital twin receives real measurements over **MQTT** (Mosquitto, device accounts separated per company, TLS/mTLS) and **NGSI-LD REST**, opens and closes incidents by threshold, marks devices offline automatically; sample data remains for devices not yet connected ([ADR #74](#adr-74)) | Yes |
| Next-generation data governance | Data lineage and quality page, data incident reporting; lineage built from the running CDC/Lakehouse/semantic-layer configuration, **collected automatically every 15 minutes** with CDC slot checks ([ADR #77](#adr-77)), PostgreSQL ↔ silver row counts per company compared on demand; no column-level lineage yet | Yes |
| Zero-Trust + GitOps | WAF and token checks at the edge, quarantine bucket + CDR, one database account and AppRole per service ([ADR #35](#adr-35)), service certificates and internal mTLS on the MQTT hop and the HTTP hops ([ADR #76](#adr-76)), healthchecks and automatic restarts, a periodic configuration reconcile script ([ADR #83](#adr-83)) | Partial |

## 6. Tier 2: the H-P-D-I spaces

| Space | Pages in the application |
|---|---|
| [H] Digital Human | Task inbox (`/p/tasks`, `/p/inbox`), personal/group/department chat (`/h/chat`), day/week/month/quarter work calendar (`/h/calendar`), document drive organized by P.A.R.A (`/h/drive`, [ADR #71](#adr-71)), knowledge library (`/h/library`), onboarding (`/h/onboarding`), transfers (`/h/transfer`), HR decisions (`/h/decisions`), notification channels (`/settings/notifications`); installable on phones as an app ([ADR #65](#adr-65)) |
| [P] Digital Process | **Purchase requests** (`/p/documents`, the main application), internal orders (`/p/ic-orders`), goods receipt & payables (`/p/payables`, [ADR #96](#adr-96)), records (`/p/records`), process designer (`/p/process`), projects and planning: WBS, Gantt, progress reports (`/p/projects`, [ADR #66](#adr-66)), administration of organizations, users, permissions and catalogs (`/admin/*`) |
| [D] Digital Data | Real-time operations center with a map (`/d/ops`), data services on the Lakehouse (`/d/services`), digital twin (`/d/twin`), automatically collected data lineage (`/d/lineage`), API service portal (`/d/api`), ledger (`/d/ledger`), audit (`/admin/audit-logs`); data updates live across accounts and devices ([ADR #64](#adr-64)) |
| [I] Digital Intelligence | Full-text and semantic search (`/i/search`), RAG assistant citing sources by document name (`/i/assistant`), BI analytics (`/i/bi`), OCR data entry (`/i/ocr`), AI agents that act on business events (`/i/agents`, [ADR #72](#adr-72)); models run locally ([ADR #51](#adr-51), [ADR #63](#adr-63)) |

### Principles of the DX-OS model

| Principle | Implementation | Level |
|---|---|---|
| Agentic AI: agents execute preconfigured actions on their own | Agents subscribe to business events, read documents and policies with the permissions of the person in charge, and comment, send notifications or call webhooks according to their task; the system checks every action before running it, with a suggest-only mode and a log of each run ([ADR #72](#adr-72)) | Yes |
| P.A.R.A file storage; internal portal | The drive files documents into Projects / Areas / Resources / Archive automatically by document status; projects receive files; the knowledge library is the internal document portal ([ADR #71](#adr-71)) | Yes |

## 7. Tier 3: direction

This submission does not build a Tier 3 application. Industry applications plug into the platform the same way Tier 2
does: sign in with Keycloak (OIDC), call `/graphql` through APISIX, store files in S3 with signed links, receive events
from Kafka or `event.*`. Reference systems:

| Group | Systems | Open source references |
|---|---|---|
| Flow of goods | OMS, WMS, POS, TMS | Odoo CE, ERPNext, OpenBoxes, OSRM + VROOM |
| Time and projects | PSA, Timesheet, CDE/BIM | OpenProject, Kimai, That Open Engine, IfcOpenShell |
| Experience and subscriptions | eKYC/AML, LMS, EMR, CRM | Moodle, OpenEMR / HAPI FHIR, Twenty |
| Assets and spaces | MES/SCADA, BMS, Smart City | FUXA, Rapid SCADA, OpenRemote, ThingsBoard CE |
