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

# Bamboo

**[Tiếng Việt](README.md)** · English summary

Bamboo is a three-tier **Digital Transformation Operating System (DX-OS)** built entirely on open-source core technology,
submitted to the Vietnam Olympiad in Open-Source Software (OLP PMNM) 2026. It gives an organisation one sign-in, one API
gateway and one source of truth for its people, processes, data and AI, instead of a pile of disconnected applications or a
single monolith it cannot change.

The full documentation, the user interface defaults and the demo data are in Vietnamese; the interface can switch to English.
This page is a summary: for anything not covered here, see the [Vietnamese README](README.md) and the
[technical documentation](docs/).

## License

Bamboo is released under the **[Apache License 2.0](LICENSE)** (OSI-approved). Every source file carries the license header,
the repository passes `reuse lint` ([REUSE 3.3](https://reuse.software)), and all third-party components with their licenses
are listed in [NOTICE](NOTICE). Third-party services run as unmodified upstream images and libraries are used unmodified;
CI checks the licenses of every production web dependency and every Python dependency locked in `uv.lock`.

## Architecture

| Tier | Role | In Bamboo |
|---|---|---|
| **Tier 1 – Core digital services** | Headless shared services, reachable only through the API gateway | Keycloak (SSO, MFA), Apache APISIX + Coraza WAF, PostgreSQL + Hasura GraphQL, SeaweedFS (S3), Flowable (BPMN), OpenBao (secrets, signing, internal CA), Kafka + Debezium CDC, Iceberg + Trino lakehouse, Meilisearch, Ollama (local AI) |
| **Tier 2 – Digital capability spaces** | Web application for staff and managers, organised as four spaces: Human, Process, Data, Intelligence | Refine + Ant Design web app; flagship flow: **purchase request → approval → goods receipt → invoice → payment** |
| **Tier 3 – Digital business platform** | Pluggable industry applications | Two working sample apps in [`examples/`](examples/): a warehouse app and a customer (CRM) app, registered as external modules and calling `/ext-api` with declared scopes |

```text
Browser / app ──► APISIX gateway :8000 (single entry point; WAF, token check at the edge, rate limits)
   ├── /                    → web (Refine)                                    ── Tier 2
   ├── /realms              → Keycloak (OIDC + PKCE, MFA)                     ┐
   ├── /graphql             → Hasura ──auth webhook──► actions (FastAPI)      │
   │                           └──► PostgreSQL + PostGIS (row-level security, hash-chained audit log)
   ├── /bms-*               → SeaweedFS S3 (signed links)                     │  Tier 1 (headless)
   └── /ingest, /hooks      → batch ingest, workflow webhooks                 ┘
Background: Flowable sync, search indexing, AI worker, Debezium → Kafka → Iceberg → Trino, backups
```

Highlights: approval chains computed from the organisation tree and editable approval limits; multi-tenant isolation with one
account across several companies; personal data encrypted with OpenBao transit and masked by default; a hash-chained audit log
anchored with Ed25519 signatures; PDF documents signed (PAdES) with each legal entity's certificate through PKCS#11 or CSC;
change data capture into an Iceberg lakehouse with retention periods and per-record erasure; IoT data over MQTT/NGSI-LD into a
digital twin; a local RAG assistant that cites its sources and Vietnamese OCR, all running on the organisation's own machines.
Optional mTLS between internal HTTP services, and Kubernetes manifests generated from Compose with Argo CD and External Secrets.

## Screenshots

<table>
<tr><td width="50%"><img src="docs/_static/screenshots/trang-chu.png" alt="Home: pending tasks, recent records, pinned KPIs"><br><sub>Home: pending tasks, recent records, pinned KPIs</sub></td><td width="50%"><img src="docs/_static/screenshots/de-nghi-mua-sam.png" alt="Purchase requests (/p/documents)"><br><sub>Purchase requests (/p/documents)</sub></td></tr>
<tr><td width="50%"><img src="docs/_static/screenshots/trung-tam-dieu-hanh.png" alt="Real-time operations center (/d/ops)"><br><sub>Real-time operations center (/d/ops)</sub></td><td width="50%"><img src="docs/_static/screenshots/tro-ly-ai.png" alt="AI assistant with cited sources (/i/assistant)"><br><sub>AI assistant with cited sources (/i/assistant)</sub></td></tr>
</table>

## Install with one command

Only Docker is required (Docker Desktop on Windows and macOS, Docker Engine on Linux). The installer downloads the prebuilt
images from GHCR, sizes the configuration to the machine's RAM, CPU and architecture (amd64, arm64), starts everything and waits
until sign-in works:

```bash
curl -fsSL https://raw.githubusercontent.com/ThanhNLT/CTU_Bamboo/main/install.sh | sh
```

Windows (PowerShell):

```powershell
irm https://raw.githubusercontent.com/ThanhNLT/CTU_Bamboo/main/install.ps1 | iex
```

Afterwards control it with `bamboo start | stop | status | logs | update | uninstall`. Open **<http://localhost:8000>** (use
`localhost`, not `127.0.0.1`), choose **Sign in** and use a demo account below.

The first install downloads about 20 GB of images and AI models and takes 15–30 minutes depending on the network; later starts
take 2–3 minutes. Docker needs at least 8 GB of RAM and 40 GB of disk.

## Try it

A 15-minute tour on your own machine; every account uses the password `demo-password`, and the interface switches to English
with the **EN** button in the top bar. Sign out from the left sidebar to change user, or use a private window for the second user.

| Step | Sign in as | Do | What to look for |
|---|---|---|---|
| 1 | `tgd` (group CEO) | Home, the four H-P-D-I spaces in the menu, then **Operations center** (`/d/ops`) | One entry point; menus follow permissions; live operational figures and a map of the companies |
| 2 | `nv.muahang.dienthoai` (purchasing officer) | **Purchase requests** (`/p/documents`) → **Create request**: pick a supplier, add a line of about 60 million VND, attach a quote, **Save and submit**. Then ask the **General assistant** (`/i/assistant`) "Who approves purchase requests of 50 million VND or more?" | Files pass quarantine before they are accepted; the approval chain is computed from approval limits; the assistant answers with cited policy documents the user may read |
| 3 | `tp.muahang.dienthoai`, then `gd.dienthoai` | **Task inbox** → open the request → **Approve**; the second user approves step 2 | The process runs on Flowable and the task appears immediately |
| 4 | `tp.muahang.dienthoai`, then `gd.taichinh` | **Receiving & payables** (`/p/payables`): record the goods receipt; `gd.taichinh` records the invoice and payment and opens intercompany netting | No over-receipt; invoices are matched against received goods; intercompany payables are netted |
| 5 | `qd.phongsach.chip`, then `tgd` | **Digital twin** (`/d/twin`): a cleanroom incident; `tgd` opens **Data lineage** (`/d/lineage`) and **BI analytics** (`/i/bi`) | Device readings (MQTT, NGSI-LD) feed the twin; changes flow through CDC → Kafka → Iceberg → Trino |
| 6 | `tk.duoc.benhvien`, then `gd.taichinh` | The hospital user opens **Purchase requests**; `gd.taichinh` opens **Audit** (`/admin/audit-logs`) and verifies the hash chain | The hospital is a separate tenant and sees no group data; the audit log is hash-chained with signed anchors |

Stop with `bamboo stop` (data kept) or remove everything with `bamboo uninstall`.

## Run from source

```bash
git clone https://github.com/ThanhNLT/CTU_Bamboo.git
cd CTU_Bamboo
make up          # or: docker compose up -d
```

The first start builds the images and runs migrations, demo data, OpenBao initialisation, S3 buckets, BPMN deployment and Hasura
metadata in order; it takes about 5–10 minutes. `docker compose ps` should show long-running services as healthy and the
one-shot jobs as `exited (0)`.

To build and install outside the source tree without Docker Compose:

```bash
make build
make install PREFIX=/opt/bamboo
/opt/bamboo/bin/bamboo help
```

Options (`PREFIX`, `DESTDIR`, `WITH_LAKEHOUSE`, …) are passed on the command line or in `config.mk`; see
[building from source](docs/van-hanh/dich-tu-ma-nguon.md).

## Hardware

| | Minimum | Recommended |
|---|---|---|
| CPU | 4 cores | 8 cores |
| RAM available to Docker | 8 GB (everything including AI and OCR) | 16 GB |
| Disk | 40 GB free SSD | 60 GB SSD |
| GPU | Not required | NVIDIA with 8 GB VRAM, or Apple Silicon with 16 GB (Metal, via `make up`) |
| OS | Linux, macOS, Windows 10/11 with WSL2 | Linux |

## Demo accounts

The demo data describes a fictional group, *Tập đoàn X* (a parent company, three industrial subsidiaries and a hospital in a
separate tenant). Every account uses the password **`demo-password`**.

| Username | Role | Try |
|---|---|---|
| `tgd` | Group CEO | Group-wide overview, operations centre, approve large requests |
| `nv.muahang.dienthoai` | Purchasing officer, Phone X | Create a purchase request, attach a quote, ask the AI assistant |
| `tp.muahang.dienthoai` | Purchasing manager, Phone X | Approve in the task inbox, record a goods receipt |
| `gd.taichinh` | CFO | Invoices, payments, intercompany netting, audit log verification |
| `cdo` | Chief digital officer | Organisation admin, approval limits, BPMN process designer |
| `tk.duoc.benhvien` | Head of pharmacy, Hospital X | Separate tenant: cannot see the group's data |

The complete list of 30 accounts is in the [Vietnamese README](README.md#tài-khoản-demo).

## Project

| | |
|---|---|
| Source | <https://github.com/ThanhNLT/CTU_Bamboo> |
| Try it | Install locally with [one command](#install-with-one-command), then follow the 15-minute tour in [Try it](#try-it) (Vietnamese version with more detail: [docs/van-hanh/dung-thu.md](docs/van-hanh/dung-thu.md)) |
| Releases | [GitHub Releases](https://github.com/ThanhNLT/CTU_Bamboo/releases), each with `bamboo-<version>.tar.gz` and `SHA256SUMS`; from 1.0.0 also `compose.release.yml`, `install.sh`, `install.ps1` |
| Changelog | [CHANGELOG.md](CHANGELOG.md) ([Keep a Changelog](https://keepachangelog.com/en/1.1.0/), [Semantic Versioning](https://semver.org/)) |
| Bugs and ideas | [GitHub Issues](https://github.com/ThanhNLT/CTU_Bamboo/issues); security reports: [SECURITY.md](SECURITY.md) |
| Questions | [GitHub Discussions](https://github.com/ThanhNLT/CTU_Bamboo/discussions), [SUPPORT.md](SUPPORT.md) |
| Contributing | [CONTRIBUTING.md](CONTRIBUTING.md), [Code of Conduct](CODE_OF_CONDUCT.md) |
| Documentation | [`docs/`](docs/) (Vietnamese, Sphinx: `make -C docs html`), including architecture decision records |
