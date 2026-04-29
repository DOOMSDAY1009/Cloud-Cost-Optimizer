import React from "react";
import { BarChart, Bar, XAxis, YAxis, Tooltip, ResponsiveContainer, CartesianGrid, AreaChart, Area } from "recharts";

const fmt = (n) => (n == null ? "—" : `$${Number(n).toLocaleString(undefined, { maximumFractionDigits: 2 })}`);

export default function CostCard({ data }) {
  if (!data) return <Card><div className="skeleton" style={{ height: 240 }} /></Card>;

  return (
    <section className="card">
      <h3>Cost analysis</h3>
      <div className="kpi-row">
        <div className="kpi">
          <div className="kpi-label">Month-to-date</div>
          <div className="kpi-value">{fmt(data.month_to_date_usd)}</div>
        </div>
        <div className="kpi">
          <div className="kpi-label">Forecast (EOM)</div>
          <div className="kpi-value">{fmt(data.month_end_forecast_usd)}</div>
        </div>
      </div>

      <h4>Daily spend (last 30d)</h4>
      <ResponsiveContainer width="100%" height={180}>
        <AreaChart data={data.daily_30d || []}>
          <defs>
            <linearGradient id="costGrad" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stopColor="#0ea5e9" stopOpacity={0.8} />
              <stop offset="100%" stopColor="#0ea5e9" stopOpacity={0} />
            </linearGradient>
          </defs>
          <CartesianGrid strokeDasharray="3 3" stroke="#1f2937" />
          <XAxis dataKey="date" tick={{ fontSize: 11, fill: "#9ca3af" }} hide />
          <YAxis tick={{ fontSize: 11, fill: "#9ca3af" }} />
          <Tooltip contentStyle={{ background: "#0f172a", border: "1px solid #1f2937" }} />
          <Area type="monotone" dataKey="cost_usd" stroke="#0ea5e9" fill="url(#costGrad)" />
        </AreaChart>
      </ResponsiveContainer>

      <h4>Top services (MTD)</h4>
      <ResponsiveContainer width="100%" height={200}>
        <BarChart data={(data.by_service || []).slice(0, 8)} layout="vertical" margin={{ left: 80 }}>
          <CartesianGrid strokeDasharray="3 3" stroke="#1f2937" />
          <XAxis type="number" tick={{ fontSize: 11, fill: "#9ca3af" }} />
          <YAxis type="category" dataKey="service" width={140} tick={{ fontSize: 11, fill: "#9ca3af" }} />
          <Tooltip contentStyle={{ background: "#0f172a", border: "1px solid #1f2937" }} />
          <Bar dataKey="cost_usd" fill="#a855f7" radius={[0, 4, 4, 0]} />
        </BarChart>
      </ResponsiveContainer>
    </section>
  );
}

function Card({ children }) {
  return (
    <section className="card">
      <h3>Cost analysis</h3>
      {children}
    </section>
  );
}
