import React from "react";

export default function RecommendationsCard({ data }) {
  if (!data) return <section className="card"><h3>Optimization recommendations</h3><div className="skeleton" style={{ height: 200 }} /></section>;
  if (data.status === "no_report_yet") {
    return (
      <section className="card">
        <h3>Optimization recommendations</h3>
        <p className="muted">No optimizer report yet. The hourly job will populate this card after its first run.</p>
      </section>
    );
  }

  const s = data.summary || {};
  const findings = data.findings || [];

  return (
    <section className="card">
      <h3>Optimization recommendations</h3>
      <div className="kpi-row">
        <div className="kpi">
          <div className="kpi-label">Idle instances</div>
          <div className="kpi-value">{s.idle_instances ?? 0}/{s.instances_analyzed ?? 0}</div>
        </div>
        <div className="kpi">
          <div className="kpi-label">Potential savings</div>
          <div className="kpi-value">${(s.potential_monthly_savings_usd || 0).toFixed(2)}/mo</div>
        </div>
      </div>

      <table className="rec-table">
        <thead>
          <tr>
            <th>Instance</th>
            <th>Type</th>
            <th>Avg CPU</th>
            <th>$/mo</th>
            <th>Recommendation</th>
          </tr>
        </thead>
        <tbody>
          {findings.map((f) => (
            <tr key={f.instance_id} className={f.is_idle ? "row-idle" : ""}>
              <td><code>{f.instance_id}</code></td>
              <td>{f.instance_type}</td>
              <td>{f.avg_cpu_pct == null ? "—" : `${f.avg_cpu_pct.toFixed(1)}%`}</td>
              <td>${(f.monthly_cost_estimate_usd || 0).toFixed(2)}</td>
              <td>{f.recommendation}</td>
            </tr>
          ))}
          {findings.length === 0 && (
            <tr><td colSpan={5} className="muted">No instances reported.</td></tr>
          )}
        </tbody>
      </table>

      <p className="muted">
        Generated {data.generated_at && new Date(data.generated_at).toLocaleString()} ·
        auto-stop {data.auto_stop_enabled ? "enabled" : "disabled"}
      </p>
    </section>
  );
}
