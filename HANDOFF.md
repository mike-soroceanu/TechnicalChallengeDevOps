# Technical Challenge — Handoff Summary

This document captures the decisions made, work completed, and next steps for the **Three-Tier Application Deployment & Monitoring** technical challenge. Intended to be handed to Claude Code (or any collaborator) to continue work in VS Code against the project git repo.

---

## 1. Context

- Challenge: deploy a three-tier microservices app on managed Kubernetes with full observability.
- **CI/CD is NOT required.**
- Deadline: 5 working days; target ~2 working days using AI assistance.
- Evaluation rubric weights: Infrastructure 20%, Kubernetes 20%, Monitoring 25%, App Deployment 15%, Documentation 20%.

---

## 2. Global Decisions (Locked In)

| Decision | Value | Rationale |
|---|---|---|
| **Cloud provider** | Azure | User preference |
| **Budget model** | $200 free Azure credit + aggressive teardown between sessions | No permanent free tier covers AKS + ACR |
| **Region** | `northeurope` | Close to user (Romania), often cheapest for EU |
| **Managed Kubernetes** | AKS | Paired with cloud choice |
| **Container registry** | ACR (Basic SKU) | Cheapest tier (~$0.17/day); Premium not needed |
| **Persistence (Step 5)** | TBD — likely Option B (in-cluster StatefulSet) for cost | To be decided |
| **Sample app (Step 4)** | TBD | To be decided |

### Cost guardrails

- `terraform destroy` at end of every work session.
- State backend kept in a **separate resource group** (`rg-tfstate`) so it survives app-infra teardowns.
- Expected total spend across the challenge: **< $30** if teardown discipline is kept.

---

## 3. Naming Conventions

Following Azure CAF abbreviations. All lowercase + numbers only where required by Azure constraints.

| Resource | Pattern | Example |
|---|---|---|
| Resource group (backend) | `rg-tfstate` | `rg-tfstate` |
| Resource group (app) | `rg-<purpose>-<env>` | `rg-challenge-dev` |
| Storage account (state) | `sttfstate<8hex>` | `sttfstate3f7a9b2c` |
| Container registry | `cr<purpose><env><random>` | `crchallengedev3f7a9b2c` |
| AKS cluster | `aks-<purpose>-<env>` | `aks-challenge-dev` |
| VNet | `vnet-<purpose>-<env>` | `vnet-challenge-dev` |
| Subnet | `snet-<role>-<env>` | `snet-aks-dev`, `snet-blackbox-dev` |

**State account naming rationale:** one storage account serves all envs (separated by blob key — `dev.tfstate`, `prod.tfstate`), so `<env>` is deliberately omitted from the account name.

---

## 4. Remote State Backend — Design

### Strategy
- **Backend type:** Azure Blob (`azurerm` backend).
- **Bootstrap approach:** imperative `az` CLI script (Option A). Rejected alternative: bootstrap-Terraform-with-local-state (Option B) — adds complexity without benefit.
- **Multi-env:** one storage account, multiple blob keys (`dev.tfstate`, `prod.tfstate`). Rejected alternative: separate accounts per env — overkill for this scope.
- **Locking:** native Azure Blob lease (no DynamoDB-equivalent needed).

### Security flags applied (non-negotiable)
- `--min-tls-version TLS1_2`
- `--allow-blob-public-access false`
- Blob versioning enabled (recovery from accidental state corruption)
- `--auth-mode login` for container creation (no account keys in transit)
- `Standard_LRS` + `StorageV2` (cheapest viable)

### AcrPull role assignment decision
- The `AcrPull` role (letting AKS kubelet pull from ACR) will be wired in the **root module**, not inside the ACR module — clean separation of concerns, integration wiring visible in `main.tf`.

---

## 5. Work Completed

### ✅ Step 1 — Remote state backend (1 of 5 sub-deliverables)

Three files produced, all **slim/minimal** style (idempotency + security flags kept, verbose logging/comments removed per user preference):

#### `scripts/bootstrap-backend.sh` (38 lines)
```bash
#!/usr/bin/env bash
# Creates the Azure backend for Terraform remote state (idempotent).
set -euo pipefail

LOCATION="northeurope"
RG="rg-tfstate"
CONTAINER="tfstate"
ENV_FILE=".env"

# Reuse existing storage account name if .env exists, else generate a new one.
if [[ -f "$ENV_FILE" ]] && grep -q '^TF_BACKEND_STORAGE_ACCOUNT=' "$ENV_FILE"; then
  SA=$(grep '^TF_BACKEND_STORAGE_ACCOUNT=' "$ENV_FILE" | cut -d= -f2)
else
  SA="sttfstate$(tr -dc 'a-f0-9' </dev/urandom | head -c 8)"
fi

az group create -n "$RG" -l "$LOCATION" -o none

az storage account create -n "$SA" -g "$RG" -l "$LOCATION" \
  --sku Standard_LRS --kind StorageV2 \
  --min-tls-version TLS1_2 --allow-blob-public-access false \
  -o none

az storage account blob-service-properties update \
  --account-name "$SA" -g "$RG" --enable-versioning true -o none

az storage container create -n "$CONTAINER" --account-name "$SA" \
  --auth-mode login -o none

cat > "$ENV_FILE" <<EOF
ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
TF_BACKEND_RESOURCE_GROUP=$RG
TF_BACKEND_STORAGE_ACCOUNT=$SA
TF_BACKEND_CONTAINER=$CONTAINER
AZURE_LOCATION=$LOCATION
EOF

echo "Done. Backend: $SA in $RG. Values written to $ENV_FILE."
```

#### `scripts/teardown-backend.sh` (13 lines)
```bash
#!/usr/bin/env bash
# Destroys the Terraform state backend. Requires typed confirmation.
set -euo pipefail

[[ -f .env ]] || { echo ".env not found, nothing to tear down."; exit 1; }
source .env

read -r -p "Type '$TF_BACKEND_RESOURCE_GROUP' to confirm deletion: " CONFIRM
[[ "$CONFIRM" == "$TF_BACKEND_RESOURCE_GROUP" ]] || { echo "Aborted."; exit 1; }

az group delete -n "$TF_BACKEND_RESOURCE_GROUP" --yes --no-wait
rm -f .env
echo "Teardown initiated (running async)."
```

#### `.env-template` (6 lines)
```
# Auto-generated by scripts/bootstrap-backend.sh. Do NOT commit .env (only this template).
ARM_SUBSCRIPTION_ID=00000000-0000-0000-0000-000000000000
TF_BACKEND_RESOURCE_GROUP=rg-tfstate
TF_BACKEND_STORAGE_ACCOUNT=sttfstateXXXXXXXX
TF_BACKEND_CONTAINER=tfstate
AZURE_LOCATION=northeurope
```

### Git hygiene
- `.env` **must** be in `.gitignore` (never commit real values).
- `.env-template` **is** committed (documents what `.env` should contain).

---

## 6. Remaining Work on Step 1

Still to do for Step 1 (in suggested order):

1. **Terraform root module scaffolding** — `terraform/main.tf`, `variables.tf`, `outputs.tf`, `backend.tf`, `providers.tf`, `environments/dev.tfvars`, `environments/prod.tfvars`.
2. **Networking module** (`terraform/modules/networking/`) — VNet + subnets (at minimum: `snet-aks` and `snet-blackbox` for Step 8's external monitoring) + NSGs.
3. **ACR module** (`terraform/modules/acr/`) — Basic SKU, admin disabled, tags. Outputs: `id`, `login_server`, `name`.
4. **AKS module** (`terraform/modules/aks_cluster/`) — 3 worker nodes, smallest viable SKU (suggest `Standard_B2s` or `Standard_D2as_v5`), system-assigned managed identity, kubelet identity exposed as output.
5. **Root module wiring** — instantiate all three modules, create the `AcrPull` role assignment from AKS kubelet identity → ACR resource.

### Backend config snippet (for `terraform/backend.tf`)
```hcl
terraform {
  backend "azurerm" {
    # These fields are provided via -backend-config at `terraform init` time:
    #   resource_group_name
    #   storage_account_name
    #   container_name
    #   key
    # See README for the full init command.
  }
}
```

### Terraform init command (run after bootstrap)
```bash
source .env
cd terraform
terraform init \
  -backend-config="resource_group_name=$TF_BACKEND_RESOURCE_GROUP" \
  -backend-config="storage_account_name=$TF_BACKEND_STORAGE_ACCOUNT" \
  -backend-config="container_name=$TF_BACKEND_CONTAINER" \
  -backend-config="key=dev.tfstate"
```

---

## 7. Remaining Work on Other Steps

High-level only — to be designed in detail later:

- **Step 2** — Monitoring stack: Prometheus, OpenTelemetry Collector, Grafana via upstream Helm charts. One `monitoring/` directory with values files and a Helm-based install script. Likely use `kube-prometheus-stack`.
- **Step 3** — API Gateway: NGINX Ingress Controller (most common, evaluator-familiar). LoadBalancer service, path-based routing, basic TLS (self-signed or cert-manager with Let's Encrypt staging).
- **Step 4** — Sample app: **TBD**. Recommendation: **Spring PetClinic microservices** (well-documented, clear tier separation) or **Example Voting App** (simpler, more visual).
  - Common library chart under `helm-charts/common-lib/` with reusable Deployment/Service/ConfigMap templates.
  - Per-service charts under `helm-charts/services/` that depend on the common lib.
- **Step 5** — Persistence: **TBD** (Option A managed vs Option B in-cluster). Likely Option B (in-cluster Postgres via StatefulSet) for cost; Option A scores higher on rubric.
- **Step 6** — Persistence monitoring: `postgres_exporter` or similar; ServiceMonitor + custom Grafana dashboard.
- **Step 7** — API Gateway monitoring: NGINX Ingress already exposes Prometheus metrics; wire ServiceMonitor + dashboard (import community dashboard 9614 or similar and customize).
- **Step 8** — Black-box monitoring: Prometheus Blackbox Exporter deployed on a **separate VNet** (as per rubric). Probably a lightweight Container Instance (ACI) with outbound scraping to the main cluster's Prometheus federated endpoint, OR a second tiny AKS in another VNet (expensive — prefer ACI).
- **Step 9** — Availability dashboard: Grafana dashboard with PromQL for `(probe_success + non-5xx rate) × 100%`, with time-range selectors (1h/24h/7d/30d).
- **Step 11** — Documentation: architecture diagrams (prefer Mermaid or draw.io SVG for version-control-friendliness), deployment guide, runbooks, configuration reference.

Note: the challenge spec skips from Step 9 to Step 11 — there is no Step 10 in the provided PDF.

---

## 8. Repository Structure Target

Per the challenge spec:

```
.
├── terraform/
│   ├── modules/
│   │   ├── aks_cluster/
│   │   ├── networking/
│   │   └── acr/
│   ├── environments/
│   │   ├── dev.tfvars
│   │   └── prod.tfvars
│   ├── main.tf
│   ├── variables.tf
│   ├── outputs.tf
│   ├── backend.tf
│   └── providers.tf
├── helm-charts/
│   ├── common-lib/
│   │   ├── Chart.yaml
│   │   └── templates/
│   └── services/
│       ├── frontend/
│       ├── api/
│       └── worker/
├── monitoring/
│   ├── prometheus/
│   │   ├── values.yaml
│   │   ├── prometheus.yml
│   │   └── alerts.yml
│   ├── grafana/
│   │   ├── values.yaml
│   │   └── dashboards/
│   ├── otel-collector/
│   │   └── values.yaml
│   └── README.md
├── docs/
│   ├── ARCHITECTURE.md
│   ├── DEPLOYMENT.md
│   ├── OPERATIONS.md
│   ├── MONITORING.md
│   ├── CONFIG.md
│   └── diagrams/
├── scripts/
│   ├── bootstrap-backend.sh      ✅ Done
│   ├── teardown-backend.sh       ✅ Done
│   ├── deploy.sh
│   ├── destroy.sh
│   └── health-check.sh
├── .env-template                 ✅ Done
├── .gitignore                    ⬜ Ensure .env is listed
└── README.md
```

---

## 9. Style Guidance for Claude Code

Based on working preferences established in this conversation:

1. **Keep files slim.** Prefer ~30–50 lines over ~150 lines. Drop verbose comment headers, color-coded logging helpers, decorative summaries.
2. **Keep idempotency and security flags.** These are non-negotiable (free quality wins).
3. **Make reasonable defaults without asking.** Don't over-consult on micro-decisions (naming suffixes, whether to add a tag, etc.). Propose a sensible default inline and flag it — user will push back if wrong.
4. **Show the big picture when going deep.** User noted getting lost in one sub-task; always state which sub-deliverable is being worked on and what remains.
5. **Prefer simple, working solutions over over-engineered ones** (this is also in the challenge's explicit guidance).

---

## 10. Immediate Next Step (Suggested)

Scaffold the Terraform root module in one batch:
- `terraform/providers.tf` (azurerm provider, random provider for suffix, feature flags).
- `terraform/backend.tf` (empty `azurerm` backend block — populated via `-backend-config` flags).
- `terraform/variables.tf` (env, location, project name, AKS node count/size, tags).
- `terraform/main.tf` (resource group, then placeholder calls to networking/acr/aks modules).
- `terraform/outputs.tf` (kube_config path, ACR login server, cluster name).
- `terraform/environments/dev.tfvars` (concrete values for dev).
- `terraform/environments/prod.tfvars` (placeholder; not actually deployed).

Then fill in modules one by one: **networking → ACR → AKS → root wiring**.

---

*End of handoff document.*
