// Tiny mock API for local dashboard development.
// Serves the same shapes the real Lambdas return.
import http from "node:http";

const PORT = process.env.PORT || 8787;

function isoMinutesAgo(n) {
  return new Date(Date.now() - n * 60_000).toISOString();
}

function series(points, fn) {
  return Array.from({ length: points }, (_, i) => ({
    t: isoMinutesAgo((points - i) * 1),
    v: Math.max(0, Math.round(fn(i) * 100) / 100),
  }));
}

function clamp(n, lo, hi) {
  return Math.max(lo, Math.min(hi, n));
}

function instancesForLoad(load) {
  if (load < 15) return 1;
  if (load < 35) return 2;
  if (load < 60) return 3;
  if (load < 80) return 4;
  return 5;
}

function metrics(load) {
  const pts = 60;
  const target = instancesForLoad(load);
  // Show a transition: low load => scale-in animation, high load => scale-out animation.
  const scalingUp = load >= 50;
  const startCount = scalingUp ? Math.max(1, target - 2) : Math.min(5, target + 2);
  const midCount = scalingUp ? Math.max(1, target - 1) : Math.min(5, target + 1);
  const endCount = target;

  return {
    asg: "cco-dev-asg",
    window_hours: 1,
    cpu: series(pts, (i) =>
      clamp(load + 6 * Math.sin(i / 6) + 5 * Math.random() - 2.5, 0, 100)
    ),
    memory_pct: series(pts, (i) =>
      clamp(28 + 0.55 * load + 4 * Math.sin(i / 9) + 3 * Math.random(), 0, 100)
    ),
    network_in: series(pts, () =>
      300_000 + 12_000 * load + 200_000 * Math.random()
    ),
    network_out: series(pts, () =>
      200_000 + 9_000 * load + 150_000 * Math.random()
    ),
    desired: series(pts, (i) => (i < 30 ? startCount : i < 50 ? midCount : endCount)),
    in_service: series(pts, (i) => (i < 32 ? startCount : i < 52 ? midCount : endCount)),
  };
}

function cost(load) {
  const days = 30;
  // Cost scales modestly with load — more compute when busy.
  const loadMult = 0.7 + (load / 100) * 0.8;
  const daily = Array.from({ length: days }, (_, i) => {
    const d = new Date(Date.now() - (days - i) * 86_400_000);
    return {
      date: d.toISOString().slice(0, 10),
      cost_usd: Math.round((4 + 1.5 * Math.sin(i / 4) + Math.random()) * loadMult * 100) / 100,
    };
  });
  const mtd = daily.slice(-new Date().getDate())
    .reduce((a, d) => a + d.cost_usd, 0);
  return {
    month_to_date_usd: Math.round(mtd * 100) / 100,
    month_end_forecast_usd: Math.round(mtd * 1.6 * 100) / 100,
    by_service: [
      { service: "Amazon Elastic Compute Cloud - Compute", cost_usd: Math.round(42.18 * loadMult * 100) / 100 },
      { service: "Amazon Elastic Load Balancing", cost_usd: 18.92 },
      { service: "AWS Lambda", cost_usd: 7.34 },
      { service: "Amazon CloudWatch", cost_usd: 6.05 },
      { service: "Amazon Simple Storage Service", cost_usd: 3.41 },
      { service: "Amazon API Gateway", cost_usd: 1.22 },
      { service: "Amazon Simple Notification Service", cost_usd: 0.18 },
    ],
    daily_30d: daily,
  };
}

function recommendations(load) {
  // CPU per instance is shaped by the simulated load, with some natural spread.
  const spread = [-8, -2, 4, 12];
  const cpus = spread.map((d) => clamp(load + d + (Math.random() * 4 - 2), 0, 100));
  const ids = [
    "i-0a1b2c3d4e5f6a7b8",
    "i-0123456789abcdef0",
    "i-0fedcba9876543210",
    "i-0aabbccddeeff0011",
  ];
  const azs = ["us-east-1a", "us-east-1b", "us-east-1a", "us-east-1b"];

  const findings = cpus.map((cpuRaw, idx) => {
    const cpu = Math.round(cpuRaw * 10) / 10;
    const isIdle = cpu < 10;
    let recommendation;
    if (cpu < 10) recommendation = `Idle (avg CPU ${cpu}%). Consider stopping or downsizing.`;
    else if (cpu < 30) recommendation = `Underutilized (avg CPU ${cpu}%). Consider downsizing one tier.`;
    else if (cpu < 75) recommendation = `Healthy utilization (${cpu}%).`;
    else recommendation = `Hot (avg CPU ${cpu}%). Consider upsizing or adding capacity.`;
    return {
      instance_id: ids[idx],
      instance_type: "t3.micro",
      avg_cpu_pct: cpu,
      monthly_cost_estimate_usd: 7.49,
      is_idle: isIdle,
      recommendation,
      az: azs[idx],
    };
  });

  const idleCount = findings.filter((f) => f.is_idle).length;
  return {
    generated_at: new Date().toISOString(),
    asg_name: "cco-dev-asg",
    evaluation_window_hours: 24,
    idle_cpu_threshold_pct: 10,
    auto_stop_enabled: false,
    summary: {
      instances_analyzed: findings.length,
      idle_instances: idleCount,
      current_monthly_cost_usd: Math.round(findings.length * 7.49 * 100) / 100 + 18.95,
      potential_monthly_savings_usd: Math.round(idleCount * 7.49 * 100) / 100,
      stopped_instances: [],
    },
    findings,
  };
}

const ROUTES = {
  "/metrics": metrics,
  "/cost-analysis": cost,
  "/recommendations": recommendations,
};

const server = http.createServer((req, res) => {
  const url = new URL(req.url, `http://localhost:${PORT}`);
  const handler = ROUTES[url.pathname];
  res.setHeader("Access-Control-Allow-Origin", "*");
  res.setHeader("Cache-Control", "no-store");
  if (!handler) {
    res.writeHead(404, { "Content-Type": "application/json" });
    res.end(JSON.stringify({ error: "not_found", path: url.pathname }));
    return;
  }
  const loadRaw = Number(url.searchParams.get("load"));
  const load = Number.isFinite(loadRaw) ? clamp(loadRaw, 0, 100) : 50;
  res.writeHead(200, { "Content-Type": "application/json" });
  res.end(JSON.stringify(handler(load)));
});

server.listen(PORT, () => {
  console.log(`Mock API listening on http://localhost:${PORT}`);
  console.log(`  GET /metrics?load=N`);
  console.log(`  GET /cost-analysis?load=N`);
  console.log(`  GET /recommendations?load=N`);
});
