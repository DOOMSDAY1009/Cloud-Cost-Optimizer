# Intelligent Cloud Cost Optimization & Auto-Scaling Dashboard

End-to-end DevOps project on AWS that:

- **Provisions** infra with **Terraform** (VPC, ASG, ALB, S3, CloudWatch, API Gateway, Lambda, SNS).
- **Configures** servers with **Ansible** (Docker, Node.js, CloudWatch agent, dashboard container).
- **Auto-scales** EC2 with CloudWatch alarms (out >70 % CPU, in <30 % CPU).
- **Optimizes cost** with a Lambda that flags or stops idle instances and writes JSON/CSV reports to S3.
- **Predicts load** with a second Lambda that runs a tiny linear regression on recent CPU and pre-emptively scales.
- **Exposes** an HTTP API: `GET /metrics`, `GET /cost-analysis`, `GET /recommendations`.
- **Visualizes** everything in a real-time **React** dashboard (CPU/mem/network charts, MTD spend, forecast, recommendations).
- **Alerts** via **SNS** email (scaling events, idle resources, predictive scale-outs).
- **Deploys** through **GitHub Actions** (CI: lint/validate; CD: image build → Terraform apply → Ansible).

## Architecture

```
                      ┌──────────────────────────┐
   GitHub push ───►   │  GH Actions deploy.yml   │
                      └─────────┬───────┬────────┘
                                │       │
                  Terraform ◄───┘       └─► Ansible (aws_ec2 dynamic inventory)
                       │
   ┌───────────────────┼────────────────────────────────────────────┐
   │                   ▼                                            │
   │  VPC ── ALB ── ASG (EC2 + CW agent + Docker dashboard) ◄──┐   │
   │            │                                              │   │
   │            └──► CloudWatch ──► Alarms ──► Scale in/out  ──┘   │
   │                       │                                      │
   │                       └──► EventBridge ──► Lambda            │
   │                                            ├─ cost optimizer │ ──► S3 reports
   │                                            └─ predictive     │ ──► ASG / SNS
   │                                                              │
   │  API Gateway ──► Lambda /metrics /cost-analysis /recommendations
   │                                                              │
   │  React dashboard (Docker on EC2) ──► API Gateway             │
   └──────────────────────────────────────────────────────────────┘
```

## Repo layout

```
cloud-cost-optimizer/
├── terraform/              # IaC: VPC, ASG, S3, CW, API Gateway, Lambda
│   └── modules/{vpc,compute,storage,monitoring,api,lambda}
├── ansible/                # Server config (Docker, Node.js, CW agent, dashboard)
├── lambda/
│   ├── cost_optimizer/        # hourly idle-instance scan + S3 report + SNS
│   ├── predictive_scaling/    # 15-min linear-regression forecast + SetDesiredCapacity
│   ├── api_metrics/           # GET /metrics
│   ├── api_cost_analysis/     # GET /cost-analysis (Cost Explorer)
│   └── api_recommendations/   # GET /recommendations (latest S3 report)
├── dashboard/              # React + Vite + Recharts, served by Nginx
├── .github/workflows/      # ci.yml, deploy.yml, destroy.yml
└── scripts/                # bootstrap.sh, local-dev.sh
```

## Prerequisites

- AWS account with admin (or scoped deploy role) credentials.
- Terraform ≥ 1.5, Ansible ≥ 2.16, Python 3.11, Node ≥ 20, Docker.
- An EC2 key pair if you want SSH access (set `ssh_key_name` in `terraform.tfvars`).

## One-time bootstrap

Create the Terraform state bucket + lock table:

```bash
export AWS_REGION=us-east-1
export TF_BACKEND_BUCKET=my-globally-unique-tfstate-bucket
./scripts/bootstrap.sh
```

## Local deploy

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars   # edit alert_email, ssh_key_name, etc.
terraform init \
  -backend-config="bucket=$TF_BACKEND_BUCKET" \
  -backend-config="key=cloud-cost-optimizer/terraform.tfstate" \
  -backend-config="region=$AWS_REGION"
terraform apply
```

After apply you'll get outputs:

```
api_endpoint              = https://xxxx.execute-api.us-east-1.amazonaws.com
load_balancer_dns         = cco-dev-alb-XXXX.us-east-1.elb.amazonaws.com
cloudwatch_dashboard_url  = https://us-east-1.console.aws.amazon.com/cloudwatch/...
reports_bucket            = cco-dev-reports-XXXX
```

Confirm the SNS subscription email AWS sends you so you start getting alerts.

Run Ansible (uses dynamic AWS inventory based on the `AnsibleRole=dashboard` tag):

```bash
cd ansible
ansible-galaxy collection install -r requirements.yml
ansible-playbook site.yml \
  -e "dashboard_image=ghcr.io/<you>/cloud-cost-optimizer-dashboard:latest" \
  -e "dashboard_api_endpoint=$(cd ../terraform && terraform output -raw api_endpoint)"
```

The dashboard is now reachable at the ALB DNS name on port 80.

## Local dashboard development

```bash
cd dashboard
npm install
export VITE_API_ENDPOINT=$(cd ../terraform && terraform output -raw api_endpoint)
npm run dev   # http://localhost:3000
```

## CI/CD

Configure these in your GitHub repo:

- **Repo variable** `TF_BACKEND_BUCKET` — your state bucket.
- **Repo variable** `ALERT_EMAIL` — SNS subscriber.
- **Repo secret** `AWS_DEPLOY_ROLE_ARN` — IAM role assumable via OIDC.
- **Repo secret** `SSH_PRIVATE_KEY` — PEM body matching `ssh_key_name`.

Push to `main` triggers `deploy.yml`:

1. Builds the dashboard Docker image and pushes to **GHCR**.
2. Runs `terraform apply` (Lambdas re-zip from source automatically).
3. Runs the Ansible playbook against the freshly-tagged ASG instances.

`destroy.yml` is manual-dispatch with a `DESTROY` confirmation gate.

## API

| Endpoint              | Behavior |
|-----------------------|----------|
| `GET /metrics?hours=N`| ASG CPU, memory %, network in/out, desired/in-service capacity |
| `GET /cost-analysis`  | MTD spend, end-of-month forecast, top services, daily 30-day trend |
| `GET /recommendations`| Latest cost-optimizer report from S3 (per-instance idle status, monthly cost, advice) |

## How the cost optimizer decides "idle"

Default rule (tunable via TF vars):

> Average `CPUUtilization` < `idle_cpu_threshold` (10 %) over the past `idle_evaluation_hours` (24 h).

Behavior is controlled by `auto_stop_idle`:

- `false` (default): write report + email; **no** instance is touched.
- `true`: also calls `ec2:StopInstances` for the flagged set. Note: the ASG will replace stopped instances unless they're outside its scope, so this mode is most useful for **non-ASG** EC2 in the same account; for the ASG you typically want the *recommendation* and let scale-in handle the rest.

## Predictive scaling

Every 15 min the predictive Lambda:

1. Pulls 24 h of ASG CPU at 5-min granularity.
2. Fits a linear regression. If R² ≥ 0.4, projects CPU `FORECAST_HORIZON_MIN` (30 m) ahead.
3. Otherwise falls back to a 12-point EWMA.
4. If forecast ≥ `scale_out_cpu_threshold`, calls `SetDesiredCapacity(+1)` and publishes to SNS.

This complements the reactive CloudWatch alarms: the alarm catches a real spike, the predictive Lambda catches a slow ramp before it crosses the alarm.

## Cost notes

The whole stack is small but **not free** — ALB, NAT-less public ASG, and CloudWatch metrics drive most of the cost. Expect ~$25–60/month at idle in `us-east-1` with `t3.micro`. Tear down with `terraform destroy` (or the `Destroy` workflow) when you're done experimenting.

## Security checklist

- All S3 buckets are private with SSE-S3 encryption.
- IAM roles are scoped per workload (EC2 role, Lambda role).
- IMDSv2 required on launch templates.
- API Gateway is open by default — add a JWT/Cognito authorizer in `modules/api` before exposing it publicly.
- SSH ingress is `0.0.0.0/0` for convenience; tighten to your office IP in `modules/compute/main.tf` for real use.

## Tear down

```bash
cd terraform
terraform destroy
```
