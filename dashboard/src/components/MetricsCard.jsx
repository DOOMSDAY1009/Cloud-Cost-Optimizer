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

export default function MetricsCard({ data }) {
  if (!data) return <Card title="Real-time metrics"><Skeleton /></Card>;
  const cpuMem = merge(["CPU %", data.cpu], ["Memory %", data.memory_pct]);
  const net = merge(["NetIn", data.network_in], ["NetOut", data.network_out]);

  return (
    <Card title={`Real-time metrics · ${data.asg}`}>
      <h4>CPU & Memory (last {data.window_hours}h)</h4>
      <ResponsiveContainer width="100%" height={220}>
        <LineChart data={cpuMem}>
          <CartesianGrid strokeDasharray="3 3" stroke="#1f2937" />
          <XAxis dataKey="ts" tick={{ fontSize: 11, fill: "#9ca3af" }} />
          <YAxis domain={[0, 100]} tick={{ fontSize: 11, fill: "#9ca3af" }} />
          <Tooltip contentStyle={{ background: "#0f172a", border: "1px solid #1f2937" }} />
          <Legend />
          <Line type="monotone" dataKey="CPU %" stroke="#0ea5e9" dot={false} strokeWidth={2} />
          <Line type="monotone" dataKey="Memory %" stroke="#a855f7" dot={false} strokeWidth={2} />
        </LineChart>
      </ResponsiveContainer>

      <h4>Network bytes/sec</h4>
      <ResponsiveContainer width="100%" height={180}>
        <LineChart data={net}>
          <CartesianGrid strokeDasharray="3 3" stroke="#1f2937" />
          <XAxis dataKey="ts" tick={{ fontSize: 11, fill: "#9ca3af" }} />
          <YAxis tick={{ fontSize: 11, fill: "#9ca3af" }} />
          <Tooltip contentStyle={{ background: "#0f172a", border: "1px solid #1f2937" }} />
          <Legend />
          <Line type="monotone" dataKey="NetIn" stroke="#22c55e" dot={false} strokeWidth={2} />
          <Line type="monotone" dataKey="NetOut" stroke="#ef4444" dot={false} strokeWidth={2} />
        </LineChart>
      </ResponsiveContainer>
    </Card>
  );
}

function Card({ title, children }) {
  return (
    <section className="card">
      <h3>{title}</h3>
      {children}
    </section>
  );
}

function Skeleton() {
  return <div className="skeleton" style={{ height: 240 }} />;
}
