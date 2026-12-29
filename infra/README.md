# infra/ — the site's Azure resources as code

Everything cloudshiftlabs.net runs on in Azure, written in **Bicep**, checked with **Azure Policy** guardrails, and deployed by **GitHub Actions** signing in with **OpenID Connect** (no stored Azure secrets).

## What's in here

| File | What it describes |
|---|---|
| `main.bicep` | Entry point. Deploys everything below into the resource group `rg-porfolio`. |
| `main.bicepparam` | The values for the live site: names, regions, tags, table list, guardrail settings. No secrets. |
| `modules/staticWebApp.bicep` | Static Web App `portfolio-site` (Free plan, Central US). Referenced as existing and tagged, so its GitHub link and settings are never rewritten. |
| `modules/storage.bicep` | Storage account `cloudshiftcontact` plus the 20 tables the API uses, hardened to HTTPS only, TLS 1.2 and no public blob access. |
| `modules/cognitive.bicep` | The free (F0) Content Safety and Language accounts that screen comments. |
| `modules/dns.bicep` | The public Azure DNS zone `cloudshiftlabs.net`. |
| `modules/policies.bicep` | Six built-in Azure Policy guardrails (below). |
| `modules/monitoring.bicep` | Security monitoring for both sites: Log Analytics workspace, Application Insights, and the attack email alert. |
| `kql/` | The alert query and ready-to-paste hunting queries. |
| `budget.bicep` | The `monthly-cap` $50 budget with 10/50/80/100% and forecast alerts. Subscription scope, deployed by hand. |
| `scripts/inventory.sh` | Read-only list of what's live in the resource group (names, regions, SKUs, storage settings). |
| `scripts/whatif-guard.sh` | Stops a deploy if what-if would delete anything or create a second copy of a core resource. |
| `bicepconfig.json` | Linter rules (unused params, secrets in outputs and hard-coded URLs are errors). |

## Guardrails (Azure Policy, all built-in, $0)

| Guardrail | Effect | Why |
|---|---|---|
| Allowed locations (East US, East US 2, Central US) | Deny | Nothing gets created in a random region by accident. |
| Block expensive resource types (firewalls, gateways, Bastion, DDoS plans, Databricks, ...) | Deny | A "surprise bill" guard for a $50/month budget. |
| Storage must require HTTPS | Deny | Data in transit is always encrypted. |
| Storage minimum TLS 1.2 | Deny | Old TLS versions are off. |
| No anonymous public blob access | Deny | No accidental public file leaks. |
| Resources should have a `project` tag | Report only | Shows up in Compliance for cost tracking, never blocks a portal click. |

None of them need a managed identity, so the deployment identity only needs rights on the one resource group.

## How a change flows

```
pull request ─► lint ─► what-if preview + inventory (job summary) ─► review
merge to main ─► lint ─► what-if preview ─► ⏸ approval (environment "production") ─► deploy
```

* **Incremental mode.** Anything in Azure that is not in these files is left alone.
* **Safety guard.** The what-if job fails if Azure would delete something, or would *create* a Static Web App, storage account, AI account or DNS zone. Creating one of those means a name or region in `main.bicepparam` doesn't match what's live.
* **Manual approval.** The deploy job waits until a reviewer clicks Approve after reading the what-if.

## What is not managed (yet), on purpose

* **Secrets.** `CONTACT_STORAGE_CONNECTION_STRING`, `ANTHROPIC_API_KEY`, the AI keys and the like stay in the Static Web App's environment variables in the portal. They never go in Git.
* **Custom domains** (apex + www on the Static Web App). They're validated already; re-declaring them can restart validation and take the site offline for a while.
* **DNS records** (MX, SPF, DKIM, DMARC, validation TXT). One wrong value breaks email. They'll move into code one record at a time, each checked with what-if.
* **The budget** is in `budget.bicep` but deployed by hand, because it lives at subscription scope and the GitHub identity only has rights on `rg-porfolio` (least privilege).

## Traffic monitoring (cloudshiftlabs.net and watchpostit.com)

```
visitor ─► Static Web App ─► real page (served directly, only counted in Azure Metrics)
                         ├─► /api/...            ─┐
                         └─► address not found ───┴► traffic monitor ─► TrafficEvents table ─► /admin-portal/traffic/
                                                                    └► Log Analytics ─► KQL hunting + email alert
```

* **What it sees:** every API call, and every GET for an address that doesn't exist (where scanners land).
* **What it can't see on the Free plan:** individual views of real pages, the contents of form posts, and POSTs to
  addresses that don't exist (Azure answers those itself). Seeing everything needs Azure Front Door ($35/month base fee).
* **Privacy:** IP address and browser are kept only for suspicious requests. Everything is deleted after 30 days.
* **Flood limits:** 60 records a minute per visitor, 600 per server, and a 0.1 GB daily cap on logs.

### Turning it on

1. Azure portal → **Subscriptions** → your subscription → **Settings → Resource providers**. Search for and **Register**
   `Microsoft.OperationalInsights`, `Microsoft.Insights` and `Microsoft.AlertsManagement`. (The GitHub identity can't do this step.)
2. GitHub → **Settings → Secrets and variables → Actions → New repository secret**: name `ALERT_EMAIL`, value = where alerts should go (separate several addresses with commas).
3. Merge, then approve the **Infrastructure (Bicep)** run.
4. Azure portal → **Application Insights → cloudshift-insights → Overview** → copy the **Connection String**. Add it as
   `APPLICATIONINSIGHTS_CONNECTION_STRING` in the environment variables of **both** Static Web Apps.
5. Storage account `cloudshiftcontact` → **Storage browser → Tables → TrafficEvents → ... → Generate SAS**: permission **Add** only,
   HTTPS only, expiry one year out. Copy the **SAS URL** into the Watchpost Static Web App as `TRAFFIC_TABLE_SAS_URL`.
   Put a reminder in your calendar to renew it.
6. Test: `node api/scripts/sample-traffic.js https://cloudshiftlabs.net` (harmless), then open `/admin-portal/traffic/`.

---

## One-time setup (Taz, about 15 minutes, works on a phone in Safari)

Use **portal.azure.com in Safari**, not the Azure mobile app. You'll copy three IDs along the way; paste them into Notes as you go.

### Step 1. Create the app registration (the identity GitHub signs in as)

1. Go to **portal.azure.com**. In the top search bar type **App registrations** and tap it.
2. Tap **+ New registration**.
3. Name: `github-portfolio-infra`
4. Supported account types: leave **Single tenant only** (the first option).
5. Redirect URI: leave empty. Tap **Register**.
6. On the Overview page that opens, copy:
   * **Application (client) ID** → this is `AZURE_CLIENT_ID`
   * **Directory (tenant) ID** → this is `AZURE_TENANT_ID`

### Step 2. Add the three federated credentials (this replaces a password)

> **Heads-up:** this repository's GitHub sign-in tokens use the newer subject format that includes the owner and repo IDs. The portal's "GitHub Actions deploying Azure resources" scenario builds the old format, which fails with `AADSTS700211`. Use the **Other issuer** scenario instead, with issuer `https://token.actions.githubusercontent.com`, **Explicit subject identifier**, and these exact values:
>
> * `repo:myoung313@32150954/portfolio-site@1473749995:pull_request`
> * `repo:myoung313@32150954/portfolio-site@1473749995:ref:refs/heads/main`
> * `repo:myoung313@32150954/portfolio-site@1473749995:environment:production`
>
> The steps below show the GitHub Actions scenario, which works for repos that use the classic format.

Still in `github-portfolio-infra`:

1. Left menu: **Manage → Certificates & secrets**.
2. Tap the **Federated credentials** tab, then **+ Add credential**.
3. Federated credential scenario: **GitHub Actions deploying Azure resources**.
4. Fill in:
   * Organization: `myoung313`
   * Repository: `portfolio-site`
   * Entity type: **Pull request**
   * Name: `gh-pull-request`
5. Tap **Add**.
6. Repeat **+ Add credential** two more times with the same Organization and Repository:
   * Entity type **Branch**, Based on selection: `main`, Name: `gh-main`
   * Entity type **Environment**, Based on selection: `production`, Name: `gh-production`

You should now see 3 credentials listed. GitHub proves who it is with a short-lived token for exactly these three cases; nothing else can sign in.

### Step 3. Give it access to rg-porfolio only

1. Top search bar: **Resource groups** → tap **rg-porfolio**.
2. Left menu: **Access control (IAM)**.
3. Tap **+ Add** → **Add role assignment**.
4. Tap the **Privileged administrator roles** tab, select **Contributor**, tap **Next**.
5. Assign access to: **User, group, or service principal**. Tap **+ Select members**, search `github-portfolio-infra`, tap it, tap **Select**.
6. Tap **Review + assign**, then **Review + assign** again.
7. Repeat steps 3 to 6, but on the **Job function roles** tab search for and select **Resource Policy Contributor** (this lets it create the guardrails).

### Step 4. Copy your subscription ID

1. Top search bar: **Subscriptions** → tap your subscription.
2. Copy **Subscription ID** → this is `AZURE_SUBSCRIPTION_ID`.

### Step 5. Put the three IDs in GitHub (they are IDs, not passwords)

1. Open **github.com/myoung313/portfolio-site/settings/variables/actions** (on a phone, use Safari's **aA → Request Desktop Website** if Settings is hidden).
2. You should be on **Secrets and variables → Actions**.
3. Tap the **Variables** tab (not Secrets) → **New repository variable**. Add these three:
   * `AZURE_CLIENT_ID` = Application (client) ID from step 1
   * `AZURE_TENANT_ID` = Directory (tenant) ID from step 1
   * `AZURE_SUBSCRIPTION_ID` = Subscription ID from step 4

### Step 6. Create the "production" environment with approval

1. Open **github.com/myoung313/portfolio-site/settings/environments/new** (or repo **Settings → Environments → New environment**).
2. Name: `production` → **Configure environment**.
3. Check **Required reviewers**, add `myoung313`.
4. Under **Deployment branches and tags**, choose **Selected branches and tags** → **Add deployment branch or tag rule** → type `main` → **Add rule**.
5. Tap **Save protection rules**.

### Step 7. Run the first preview

1. Open the pull request that added this folder → **Checks** tab (or the repo's **Actions** tab) → **Infrastructure (Bicep)**.
2. Tap **Re-run all jobs**.
3. When it finishes, open the run's **Summary**. You'll see an **Inventory** of what's live and the **What-if** preview. Send a screenshot of both. The regions and AI account names in `main.bicepparam` are best guesses until this first run confirms them.

---

## Running it yourself

From Azure Cloud Shell (portal → the `>_` icon at the top):

```bash
git clone https://github.com/myoung313/portfolio-site && cd portfolio-site

# What's live
infra/scripts/inventory.sh rg-porfolio

# Preview (changes nothing)
az deployment group what-if -g rg-porfolio \
  --template-file infra/main.bicep --parameters infra/main.bicepparam
```

### Updating the budget (by hand, subscription scope)

Check the current start month first: **Cost Management → Budgets → monthly-cap**. Then:

```bash
az deployment sub what-if --location eastus \
  --template-file infra/budget.bicep \
  --parameters startDate=2026-11-01 contactEmails='["you@yourdomain"]'
# looks right? run the same with "create" instead of "what-if"
```

## Cost

Close to $0. Policy assignments, what-if, deployments and OIDC sign-in are free. Logs stay inside the free 5 GB a month because of the daily cap. The attack alert is one 15-minute log search rule, a small monthly charge. The resources described are the same Free/F0/pay-per-use ones that already exist.
