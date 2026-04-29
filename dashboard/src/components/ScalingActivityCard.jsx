import React from "react";
import { LineChart, Line, XAxis, YAxis, Tooltip, ResponsiveContainer, CartesianGrid, Legend } from "recharts";

function merge(...series) {
  const idx = new Map();
  for (const [name, points] of series) {
    for (const p of points || []) {
      const row = idx.get(p.t) || { t: p.t, ts: new Date(p.t).toLocaleTimeString() };
      row[name] = p.v;
      idx.set(p.t, row);
    }
  }
  return [...idx.values()].sort((a, b) => a.t.localeCompare(b.t));
}

export default function ScalingActivityCard({ data }) {
  if (!data) return <section className="card"><h3>Scaling activity</h3><div className="skeleton" style={{ height: 200 }} /></section>;
  const merged = merge(["Desired", data.desired], ["In service", data.in_service]);

  const lastDesired = data.desired?.at(-1)?.v ?? "—";
  const lastInService = data.in_service?.at(-1)?.v ?? "—";

  return (
    <section className="card">
      <h3>Scaling activity</h3>
      <div className="kpi-row">
        <div className="kpi">
          <div className="kpi-label">Desired</div>
          <div className="kpi-value">{lastDesired}</div>
        </div>
        <div className="kpi">
          <div className="kpi-label">In service</div>
          <div className="kpi-value">{lastInService}</div>
        </div>
      </div>

      <ResponsiveContainer width="100%" height={220}>
        <LineChart data={merged}>
          <CartesianGrid strokeDasharray="3 3" stroke="#1f2937" />
          <XAxis dataKey="ts" tick={{ fontSize: 11, fill: "#9ca3af" }} />
          <YAxis allowDecimals={false} tick={{ fontSize: 11, fill: "#9ca3af" }} />
          <Tooltip contentStyle={{ background: "#0f172a", border: "1px solid #1f2937" }} />
          <Legend />
          <Line type="stepAfter" dataKey="Desired" stroke="#f59e0b" dot={false} strokeWidth={2} />
          <Line type="stepAfter" dataKey="In service" stroke="#22c55e" dot={false} strokeWidth={2} />
        </LineChart>
      </ResponsiveContainer>
    </section>
  );
}
