import React, { useEffect, useState } from "react";
import MetricsCard from "./components/MetricsCard.jsx";
import CostCard from "./components/CostCard.jsx";
import RecommendationsCard from "./components/RecommendationsCard.jsx";
import ScalingActivityCard from "./components/ScalingActivityCard.jsx";
import { fetchMetrics, fetchCost, fetchRecommendations } from "./services/api.js";

const REFRESH_MS = 30_000;

export default function App() {
  const [metrics, setMetrics] = useState(null);
  const [cost, setCost] = useState(null);
  const [recs, setRecs] = useState(null);
  const [error, setError] = useState(null);
  const [lastUpdated, setLastUpdated] = useState(null);
  const [load, setLoad] = useState(50);

  async function refresh(currentLoad = load) {
    try {
      const [m, c, r] = await Promise.all([
        fetchMetrics(currentLoad),
        fetchCost(currentLoad),
        fetchRecommendations(currentLoad),
      ]);
      setMetrics(m);
      setCost(c);
      setRecs(r);
      setLastUpdated(new Date());
      setError(null);
    } catch (e) {
      setError(e.message || String(e));
    }
  }

  useEffect(() => {
    refresh(load);
    const id = setInterval(() => refresh(load), REFRESH_MS);
    return () => clearInterval(id);
  }, [load]);

  const loadLabel =
    load < 15 ? "Idle" :
    load < 35 ? "Low" :
    load < 60 ? "Normal" :
    load < 80 ? "High" : "Spike";

  return (
    <div className="app">
      <header>
        <h1>Cloud Cost Optimizer</h1>
        <div className="status">
          {error ? (
            <span className="badge err">⚠ {error}</span>
          ) : lastUpdated ? (
            <span className="badge ok">
              Updated {lastUpdated.toLocaleTimeString()}
            </span>
          ) : (
            <span className="badge">Loading…</span>
          )}
          <button onClick={() => refresh(load)}>Refresh</button>
        </div>
      </header>

      <section className="controls">
        <div className="controls-label">
          <span>Simulated load</span>
          <strong>{load}% · {loadLabel}</strong>
        </div>
        <input
          className="load-slider"
          type="range"
          min="0"
          max="100"
          value={load}
          onChange={(e) => setLoad(Number(e.target.value))}
        />
        <div className="presets">
          <button className="preset" onClick={() => setLoad(5)}>Idle (5%)</button>
          <button className="preset" onClick={() => setLoad(50)}>Normal (50%)</button>
          <button className="preset" onClick={() => setLoad(95)}>Spike (95%)</button>
        </div>
      </section>

      <main className="grid">
        <MetricsCard data={metrics} />
        <CostCard data={cost} />
        <RecommendationsCard data={recs} />
        <ScalingActivityCard data={metrics} />
      </main>

      <footer>
        <small>
          Auto-refreshes every {REFRESH_MS / 1000}s · Powered by AWS CloudWatch · Lambda · API Gateway
        </small>
      </footer>
    </div>
  );
}
