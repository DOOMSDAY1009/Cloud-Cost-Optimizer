# Runbook

## "I got an SNS email about idle instances"

1. Open the dashboard → **Optimization recommendations** card.
2. Cross-check `avg_cpu_pct` and `monthly_cost_estimate_usd`.
3. If genuinely idle: lower `asg_desired_capacity` in `terraform.tfvars`, re-apply.
4. If a workload was paused intentionally: ignore (the optimizer re-evaluates hourly).

## "Dashboard says 'cost_explorer_unavailable'"

Cost Explorer must be **enabled in Billing console** once per account, and there's a 24-hour delay before it returns data. If it was enabled <24 h ago, this is expected.

## "ASG keeps flapping"

- Check CW alarm `*-low-cpu` — if `evaluation_periods` is too small (default 5 × 1 min), small dips trigger scale-in. Bump it.
- Inspect predictive Lambda logs: `/aws/lambda/cco-dev-predictive-scaling`. If R² is consistently >0.4 and forecast oscillates, raise `FORECAST_HORIZON_MIN`.

## Manually run cost optimizer

```bash
aws lambda invoke --function-name cco-dev-cost-optimizer /dev/stdout
```

## Inspect latest report directly

```bash
aws s3 cp s3://$(terraform -chdir=terraform output -raw reports_bucket)/reports/latest.json -
```

## Deploy a hot-fix without re-applying Terraform

```bash
# Lambda code only:
cd lambda/cost_optimizer && zip -r /tmp/co.zip . && \
aws lambda update-function-code --function-name cco-dev-cost-optimizer --zip-file fileb:///tmp/co.zip

# Dashboard image only:
docker build -t ghcr.io/<you>/cloud-cost-optimizer-dashboard:hotfix dashboard/
docker push ghcr.io/<you>/cloud-cost-optimizer-dashboard:hotfix
ansible-playbook ansible/site.yml -e dashboard_image=ghcr.io/<you>/cloud-cost-optimizer-dashboard:hotfix
```
