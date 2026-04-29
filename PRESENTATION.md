# Presentation Guide

A step-by-step for running the demo and explaining the project.

---

## PART A — Run the demo

You need: a browser + 2 terminal windows. **No AWS account needed** — runs entirely locally.

### Step 1 — Open the project
```bash
cd C:\Users\ACER\cloud-cost-optimizer
```

### Step 2 — Start mock API (Terminal 1, leave running)
```bash
node scripts/mock-api.mjs
```
Should see: `Mock API listening on http://localhost:8787`

### Step 3 — Start dashboard (Terminal 2, leave running)
```bash
cd C:\Users\ACER\cloud-cost-optimizer\dashboard
set VITE_API_ENDPOINT=http://localhost:8787
npm run dev
```
Should see: `Local: http://localhost:3000/`

### Step 4 — Open browser
http://localhost:3000

### Step 5 — Show tests (Terminal 3, optional)
```bash
cd C:\Users\ACER\cloud-cost-optimizer
python -m pytest lambda/cost_optimizer/ -v
python -m pytest lambda/predictive_scaling/ -v
```

### Stop everything
`Ctrl+C` in each terminal.

---

## PART B — Explain to your teacher

### 30-second pitch

> This is an Intelligent Cloud Cost Optimization & Auto-Scaling Dashboard for AWS.
>
> The problem: companies waste money on idle cloud servers and either over-provision or get caught short during traffic spikes.
>
> My system uses **Terraform** to provision AWS infrastructure as code, **Ansible** to configure servers automatically, **AWS Auto Scaling + CloudWatch** to scale up at >70% CPU and down at <30%, and a **Lambda function** that scans every hour to find idle instances. A second Lambda uses **linear regression** on recent CPU history to predict load and scale up *before* a spike hits. Everything is exposed through **API Gateway** and visualized in a **React dashboard**, with alerts via **SNS email**. Deploys through **GitHub Actions** CI/CD.

### 8 requirements → where they live

| Requirement | Folder/file |
|---|---|
| 1. Infrastructure | terraform/ |
| 2. Configuration | ansible/ |
| 3. Auto Scaling >70/<30 | terraform/modules/compute/main.tf |
| 4. Cost Optimizer Lambda | lambda/cost_optimizer/handler.py |
| 5. Backend API | lambda/api_metrics/, api_cost_analysis/, api_recommendations/ |
| 6. Dashboard | dashboard/src/ |
| 7. CI/CD | .github/workflows/deploy.yml |
| 8. Predictive scaling + SNS | lambda/predictive_scaling/handler.py |

### Demo flow (do in order)

1. Open localhost:3000.
2. Point at **Real-time metrics** → "CPU + memory the same way CloudWatch would feed it from the real ASG."
3. Point at **Cost analysis** → "Month-to-date, end-of-month forecast, breakdown by service — from Cost Explorer API."
4. Point at the **yellow highlighted row** under recommendations → "Idle instance, 6.3% CPU, system flagged it for shutdown."
5. Point at **Scaling activity** → "Desired vs in-service capacity over time."
6. Click **Refresh** → "Calls all 3 API endpoints in parallel."
7. Show **terraform/main.tf** → "One file orchestrates the entire AWS environment."
8. Show **lambda/cost_optimizer/handler.py** → "This is the optimizer logic. ~150 lines, writes JSON + CSV reports to S3."
9. Run **pytest** → "12 unit tests, all passing."

### Likely questions

**Why Terraform not the AWS Console?**
Reproducibility, version control, multi-environment. One command rebuilds everything.

**Why Ansible if you have Terraform?**
Terraform creates AWS resources. Ansible configures what runs *inside* the EC2 instances (Docker, Node.js, CloudWatch agent). They solve different layers.

**How does auto-scaling work?**
CloudWatch watches CPU per minute. >70% for 2 minutes triggers a scale-out policy on the ASG (+1 instance). <30% for 5 minutes triggers scale-in (-1).

**The "ML" part?**
Linear regression over 24h of 5-minute CPU samples. If R² ≥ 0.4, projects 30 minutes ahead. Otherwise falls back to an EWMA. Pre-emptively scales before the reactive alarm fires. Pure Python, no dependencies (Lambda 50MB zip limit).

**How is this cheaper than just always running 5 servers?**
(1) Auto-scaling = pay for actual demand. (2) Optimizer Lambda finds servers idle >24h under 10% CPU and reports/stops them.

**Is this on real AWS right now?**
No — local mock for the demo. Real deployment is `terraform apply` but costs ~$25–60/month. Code is production-ready.

**Security?**
S3 private + encrypted. Per-workload IAM roles. IMDSv2 required. CI uses OIDC, not long-lived keys.

**Hardest part?**
Predictive scaling Lambda. Wrote linear regression from scratch — Lambda zip limit is 50MB so couldn't use numpy/sklearn. ~80 lines of pure Python math.

### Architecture (sketch on board)

```
GitHub push
    │
    ▼
GitHub Actions ──► Terraform apply ──► AWS (VPC, ASG, S3, Lambda, API GW)
    │
    └──────────► Ansible ──► EC2 (Docker + dashboard)

User ──► ALB ──► EC2 (React) ──► API Gateway ──► Lambda ──► CloudWatch/S3

CloudWatch ──► Alarms ──► ASG scale in/out
           └─► EventBridge ──► Cost Optimizer (hourly)
                           └─► Predictive Scaling (15 min)
                                        │
                                        ▼
                                       SNS ──► Email
```
