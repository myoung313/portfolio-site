# CloudShift Labs — cloudshiftlabs.net

Business and portfolio site for CloudShift Labs (Microsoft 365 and cloud security for small businesses), built and run entirely on Azure.

* `site/` — static pages served by Azure Static Web Apps
* `api/` — Azure Functions (Node 22, in its own Function App): contact form, email checkup, phishing game, password breach check, Ask Shift AI assistant, client portal
* `content/` — security guides that also feed Ask Shift
* `infra/` — the Azure infrastructure as code (below)

## Infrastructure as Code: Bicep + Azure Policy + GitHub Actions (OIDC)

The whole Azure footprint is described in Bicep and kept in sync by a gated pipeline.

**What it covers**

* Static Web App (Free), Table storage with 19 tables, two free AI services that screen comments, and the public DNS zone, in one resource group
* Six built-in **Azure Policy** guardrails: allowed regions, a block on expensive resource types, storage HTTPS/TLS 1.2/no public blobs (all Deny), and a report-only tagging rule
* A $50/month **budget** with actual and forecast alerts

**How it ships** ([`.github/workflows/infra.yml`](.github/workflows/infra.yml))

* Pull requests: Bicep lint, then a **what-if** preview and a live inventory in the job summary
* Main: the same preview, then a deploy that waits for **manual approval** in a protected `production` environment
* Sign-in uses **OpenID Connect workload identity federation**. GitHub gets a short-lived token scoped to this repo's pull requests, `main` branch and `production` environment. No Azure secret is stored anywhere.
* A **safety guard** fails the run if what-if would delete anything or recreate a live resource, so the code can never quietly replace the running site.
* Least privilege: the identity has Contributor + Resource Policy Contributor on one resource group only. Secrets (connection strings, API keys) never enter Git.

**Skills shown**

| Area | Where |
|---|---|
| AZ-104: ARM/Bicep, resource groups, RBAC, Azure Policy, budgets, storage security, DNS | `infra/` |
| GH-200: workflow triggers and path filters, job dependencies, environments with required reviewers, OIDC `id-token` permissions, variables vs secrets, concurrency, job summaries | `.github/workflows/infra.yml` |
| SC-300: app registration, federated credentials (workload identity) | `infra/README.md` setup |

Details and setup steps: [`infra/README.md`](infra/README.md). Cost of the IaC layer: $0.
