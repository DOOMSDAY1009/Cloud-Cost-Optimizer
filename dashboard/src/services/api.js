const BASE =
  (typeof window !== "undefined" && window.__API_ENDPOINT__) ||
  import.meta.env.VITE_API_ENDPOINT ||
  "/api";

async function get(path) {
  const res = await fetch(`${BASE}${path}`, { headers: { Accept: "application/json" } });
  if (!res.ok) throw new Error(`${path} → HTTP ${res.status}`);
  return res.json();
}

function withLoad(path, load) {
  if (load === undefined || load === null) return path;
  const sep = path.includes("?") ? "&" : "?";
  return `${path}${sep}load=${load}`;
}

export const fetchMetrics = (load) => get(withLoad("/metrics?hours=1", load));
export const fetchCost = (load) => get(withLoad("/cost-analysis", load));
export const fetchRecommendations = (load) => get(withLoad("/recommendations", load));
