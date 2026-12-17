// Static page reading results/benchmark.json (see bin/benchmark.sh).
// No build, no dependency: ES module, hand-written SVG.

const NS = "http://www.w3.org/2000/svg";
const params = new URLSearchParams(location.search);

const $ = (id) => document.getElementById(id);

function el(tag, attrs = {}, ...children) {
  const node = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) node.setAttribute(k, v);
  node.append(...children);
  return node;
}

function svg(tag, attrs = {}, ...children) {
  const node = document.createElementNS(NS, tag);
  for (const [k, v] of Object.entries(attrs)) node.setAttribute(k, v);
  node.append(...children);
  return node;
}

async function load() {
  // ?data=<url> overrides the default. data/ is the results directory.
  const url = params.get("data") ?? "data/benchmark.json";
  let response;
  try {
    response = await fetch(url);
  } catch (_) {
    throw new Error(`${url} not reachable (open through an HTTP server)`);
  }
  if (!response.ok) {
    throw new Error(`${url} not found: run bin/benchmark.sh to produce it`);
  }
  return { data: await response.json(), url };
}

// --- Values ----------------------------------------------------------------

// Value of a metric for a run and a phase, or null if unavailable.
function value(run, phase, metric) {
  if (metric === "rate") {
    // Global throughput estimate: every row of the dataset over the whole
    // migration, so that LOB-heavy tables count as much as narrow ones.
    const t = run.migrate?.time;
    return t > 0 ? totalRows() / t : null;
  }
  const m = run[phase];
  if (!m) return null;
  let v = m[metric];
  if (metric === "cpu") v = parseFloat(v);
  if (metric === "mem") v = v / 1024; // /usr/bin/time reports KiB
  return v == null || Number.isNaN(v) ? null : v;
}

// Unfaithful runs are measured too: they are flagged next to the tool name.
const ok = (run) => run.exit === 0;

function median(values) {
  const s = [...values].sort((a, b) => a - b);
  if (!s.length) return null;
  const mid = s.length >> 1;
  return s.length % 2 ? s[mid] : (s[mid - 1] + s[mid]) / 2;
}

// Brand colors, same as the tools' documentation (pg_migrate: mkdocs primary).
// ora2pg is black on a light theme and white on a dark one (--ora2pg in CSS);
// being close to the background, it is drawn with an outline.
const BRAND_COLORS = {
  pg_migrate: "#5C5CFF",
  ora2pg: "var(--ora2pg)",
  credativ: "#e20613", // red of the credativ logo
  hop: "rgb(13, 111, 116)",
  seatunnel: "#4e98b5", // main color of the SeaTunnel logo
  sling: "#2174ea", // blue of the Sling logo
};
const OUTLINED = new Set(["ora2pg"]);

// Other tools get a stable palette slot by sorted name, see --tool-N in CSS.
const toolColor = (name) => {
  if (BRAND_COLORS[name]) return BRAND_COLORS[name];
  const others = Object.keys(current.tools).filter((n) => !BRAND_COLORS[n]).sort();
  return `var(--tool-${others.indexOf(name) % 6})`;
};

const toolStyle = (name) =>
  `--c: ${toolColor(name)}` +
  (OUTLINED.has(name) ? "; --o: var(--muted); " : "");

const totalRows = () =>
  Object.values(current.dataset.rows).reduce((a, n) => a + n, 0);

// Throughput only makes sense for the migration: the audit moves no row.
const metricsFor = (phase) =>
  phase === "migrate" ? ["time", "mem", "cpu", "rate"] : ["time", "mem", "cpu"];
const UNITS = { time: "s", mem: "MB", cpu: "%", rate: "rows/s" };
const LABELS = { time: "Duration", mem: "Peak memory", cpu: "CPU", rate: "Throughput" };
// Logos in img/, taken from each project's site.
const TOOL_ICONS = new Set(["ora2pg", "credativ", "pg_migrate", "hop", "sling", "seatunnel"]);
const TOOL_URLS = {
  ora2pg: "https://ora2pg.darold.net/",
  credativ: "https://github.com/credativ/credativ-pg-migrator",
  pg_migrate: "https://postgresql-migrator.readthedocs.io",
  hop: "https://hop.apache.org",
  sling: "https://github.com/slingdata-io/sling-cli",
  seatunnel: "https://seatunnel.apache.org",
};
const HIGHER_IS_BETTER = { rate: true };
// Ratio to the reference, the best tool for the metric (smallest, or greatest
// for throughput): x1 for the reference, x N for a tool N times worse.
function addRatios(summaries, metric) {
  const medians = summaries.map((s) => s.median).filter((v) => v != null && v > 0);
  if (!medians.length) return summaries;
  const higher = HIGHER_IS_BETTER[metric];
  const ref = higher ? Math.max(...medians) : Math.min(...medians);
  for (const s of summaries) {
    s.ratio = s.median > 0 ? (higher ? ref / s.median : s.median / ref) : null;
  }
  return summaries;
}

// Value with its unit; durations of a minute or more read as "1 min 06 s".
function fmtValue(v, metric) {
  if (v == null) return fmt(v);
  if (metric === "time" && v >= 60) {
    const t = Math.round(v), m = Math.floor(t / 60), sec = t % 60;
    return `${m} min ${String(sec).padStart(2, "0")} s`;
  }
  if (metric === "mem" && v >= 1024) return `${fmt(v / 1024)} GB`;
  return `${fmt(v)} ${UNITS[metric]}`;
}
// Metric title; durations and memory carry their unit in each value.
const metricTitle = (m) => (m === "time" || m === "mem" ? LABELS[m] : `${LABELS[m]} (${UNITS[m]})`);

const fmtRatio = (r, metric) =>
  r == null ? "" : `${HIGHER_IS_BETTER[metric] ? "÷" : "×"}${r < 9.95 ? r.toFixed(1).replace(/\.0$/, "") : Math.round(r)}`;

const better = (m) => (HIGHER_IS_BETTER[m] ? "higher" : "lower") + " is better";
const fmt = (v) =>
  v == null ? "–" : v >= 100 ? Math.round(v).toLocaleString("en-US") : v.toFixed(1);

function summarize(name, tool, phase, metric) {
  const points = tool.runs.map((run) => ({
    run,
    v: value(run, phase, metric),
    good: ok(run),
  }));
  const good = points.filter((p) => p.good && p.v != null).map((p) => p.v);
  return {
    name,
    tool,
    points,
    median: median(good),
    min: good.length ? Math.min(...good) : null,
    max: good.length ? Math.max(...good) : null,
    failed: tool.runs.filter((r) => r.exit !== 0).length,
    unfaithful: phase !== "migrate" ? 0
      : tool.runs.filter((r) => r.exit === 0 && r.faithful === false).length,
    version: tool.image?.["org.opencontainers.image.version"] ?? "?",
  };
}

// --- Rendering -------------------------------------------------------------

// 24x24 stroke icons, hand-written.
const ICONS = {
  machine: [
    "M6 6h12v12H6z", "M9.5 9.5h5v5h-5z",
    "M9 3v3M15 3v3M9 18v3M15 18v3M3 9h3M3 15h3M18 9h3M18 15h3",
  ],
  source: [
    "M4 6c0-1.7 3.6-3 8-3s8 1.3 8 3-3.6 3-8 3-8-1.3-8-3z",
    "M4 6v12c0 1.7 3.6 3 8 3s8-1.3 8-3V6",
    "M4 12c0 1.7 3.6 3 8 3s8-1.3 8-3",
  ],
  target: [
    "M4 6c0-1.7 3.6-3 8-3s8 1.3 8 3-3.6 3-8 3-8-1.3-8-3z",
    "M4 6v12c0 1.7 3.6 3 8 3s8-1.3 8-3V6",
    "M9 13l3 3 3-3M12 16v-4.5",
  ],
  medal: [
    "M8 2.5h3l1.5 5M16 2.5h-3L11.5 7.5",
    "M12 21a5.5 5.5 0 1 0 0-11 5.5 5.5 0 0 0 0 11z",
    "M12 12.8v5M10.8 14l1.2-1.2",
  ],
  time: ["M12 21a8 8 0 1 0 0-16 8 8 0 0 0 0 16z", "M12 9v4l2.5 2", "M9.5 2.5h5"],
  rate: ["M13 2.5L5 13.5h6l-1 8 8-11h-6l1-8z"],
  mem: [
    "M4 8h16v8H4z", "M7 8v8M11 8v8M15 8v8",
    "M6 16v2.5M10 16v2.5M14 16v2.5M18 16v2.5",
  ],
  cpu: [
    "M6 6h12v12H6z", "M10 10h4v4h-4z",
    "M9 3v3M15 3v3M9 18v3M15 18v3M3 9h3M3 15h3M18 9h3M18 15h3",
  ],
  danger: [
    "M10.3 3.9L2.4 17.6A2 2 0 0 0 4.1 20.6h15.8a2 2 0 0 0 1.7-3L13.7 3.9a2 2 0 0 0-3.4 0z",
    "M12 9.5v4.5M12 17.5v.01",
  ],
};

function icon(name, cls = "icon") {
  return svg("svg", {
    viewBox: "0 0 24 24", class: cls, "aria-hidden": "true",
    fill: "none", stroke: "currentColor", "stroke-width": "1.8",
    "stroke-linecap": "round", "stroke-linejoin": "round",
  }, ...ICONS[name].map((d) => svg("path", { d })));
}

function card(kind, title, headline, sub, rows) {
  const dl = el("dl", {});
  for (const [k, v] of rows) dl.append(el("dt", {}, k), el("dd", {}, v));
  return el("article", { class: `card ${kind}` },
    el("h3", {}, icon(kind), title),
    el("p", { class: "headline" }, headline),
    el("p", { class: "sub" }, sub),
    dl);
}

// Tools: logo, color, name (link), version.
function renderTools(data) {
  const rows = Object.entries(data.tools).map(([name, tool]) => {
    const version = tool.image?.["org.opencontainers.image.version"] ?? "?";
    const label = TOOL_URLS[name] ? el("a", { href: TOOL_URLS[name] }, name) : name;
    return el("tr", {},
      el("td", {}, TOOL_ICONS.has(name)
        ? el("img", { src: `img/${name}.png`, alt: "", class: "tool-logo" }) : ""),
      el("td", {}, el("span", { class: "swatch", style: toolStyle(name) })),
      el("th", { scope: "row" }, label),
      el("td", {}, version));
  });
  $("tools-table").tBodies[0].replaceChildren(...rows);
}

function renderContext(data) {
  const { machine, source, target, dataset } = data;
  const { cpu, disk, kernel } = machine;
  const rows = Object.entries(dataset.rows);
  const total = rows.reduce((sum, [, n]) => sum + n, 0);
  const num = (n) => n.toLocaleString("en-US");
  $("context-cards").replaceChildren(
    card("machine", "Machine", cpu.model.replace(/ with .*$/, ""),
      `${cpu.cores} cores, ${cpu.threads} threads`, [
        ["Memory", `${(machine.memory_bytes / 2 ** 30).toFixed(0)} GiB`],
        ["Disk", `${disk.model}, ${disk.ssd ? "SSD" : "HDD"}, ${disk.filesystem}${disk.encrypted ? ", encrypted" : ""}`],
        ["OS", kernel.os],
        ["Kernel", kernel.release],
      ]),
    card("source", "Source", source.software, `version ${source.version}`,
      [
        ...(source.size_bytes != null
          ? [["Size", `${(source.size_bytes / 1e9).toFixed(1)} GB`]] : []),
        ["Dataset", `${num(total)} rows`],
        ...rows.map(([t, n]) => [t, num(n)]),
      ]),
    card("target", "Target", target.software, `version ${target.version.replace(/ \(.*/, "")}`, []),
  );
  $("context").hidden = false;
  $("method").hidden = false;
  $("about").hidden = false;
}

// Horizontal bars, no axes: length = median, line = amplitude from min to max,
// label at the end of the bar = ratio. Linear scale from zero.
// Best tool first (smallest ratio); tools without a result go last.
const bestFirst = (summaries) =>
  [...summaries].sort((a, b) => (a.ratio ?? Infinity) - (b.ratio ?? Infinity));

// Rough width of a label at 17px semi-bold, to place the badge after it.
const textWidth = (t) => [...t].reduce((w, c) =>
  w + (/[0-9]/.test(c) ? 10 : /[A-Z%]/.test(c) ? 11.5 : /[ .,]/.test(c) ? 5 : 9), 0);

// Dialog with one chart alone, the tool legend under the title: made to be
// screenshotted.
function openChart(metric, summaries) {
  const legend = el("ul", { class: "legend" }, ...summaries.map((s) =>
    el("li", {}, el("span", { class: "swatch", style: toolStyle(s.name) }), s.name,
      ...(s.unfaithful ? [el("span", { class: "diverge" }, " *")] : []))));
  const close = el("button", { class: "close", "aria-label": "Close" }, "×");
  const dialog = el("dialog", { class: "chart-dialog" }, close,
    el("h2", {}, (currentPhase === "audit"
      ? "Audit of a 10 GB Oracle database"
      : "Migration of a 10 GB Oracle database to PostgreSQL") + ` — ${LABELS[metric]}`),
    legend,
    renderChart(summaries, metric, true),
    ...(summaries.some((s) => s.unfaithful) ? [el("p", { class: "note" },
      el("span", { class: "diverge" }, "*"), " The result diverges from the source (not faithful): measures are for information and do not compare like with like.")] : []));
  const done = () => { dialog.close(); dialog.remove(); };
  close.addEventListener("click", done);
  // A click on the backdrop targets the dialog itself.
  dialog.addEventListener("click", (e) => e.target === dialog && done());
  dialog.addEventListener("cancel", () => setTimeout(() => dialog.remove()));
  document.body.append(dialog);
  dialog.showModal();
}

function renderChart(summaries, metric, withValues = false) {
  const width = 560, left = 92, right = 8, pad = 8, rowH = 46, barH = 22, badgeW = 170;
  const height = pad * 2 + rowH * summaries.length;
  const all = summaries.flatMap((s) =>
    s.points.map((p) => p.v).filter((v) => v != null));
  const plotW = width - left - right - badgeW;
  // CPU: the axis covers at least one full core (100 %).
  const maxV = Math.max(metric === "cpu" ? 100 : 1, Math.max(...all) * 1.02);
  const x = (v) => left + v / maxV * plotW;
  const base = left;

  const root = svg("svg", {
    viewBox: `0 0 ${width} ${height}`,
    role: "img",
    "aria-label": `${metricTitle(metric)} per tool, ${better(metric)}`,
  });

  summaries.forEach((s, i) => {
    const cy = pad + rowH * i + rowH / 2;
    root.append(svg("text", { x: left - 8, y: cy + 5, class: s.ratio === 1 ? "tool-name best" : "tool-name", "text-anchor": "end" }, s.name));
    if (s.median != null) {
      const bar = svg("rect", {
        x: base, y: cy - barH / 2, width: Math.max(1, x(s.median) - base),
        height: barH, class: "bar", style: toolStyle(s.name),
      });
      bar.append(svg("title", {}, fmtValue(s.median, metric)));
      // Amplitude: a thin line from the smallest to the greatest value, with a
      // halo so that it reads over the bar and over the page, at least 4px.
      const lo = x(s.min), hi = x(s.max);
      const half = Math.max(2, (hi - lo) / 2), mid = (lo + hi) / 2;
      const range = svg("g", { class: "range", tabindex: 0 });
      for (const cls of ["halo", "core"]) {
        range.append(svg("line", { x1: mid - half, x2: mid + half, y1: cy, y2: cy, class: cls }));
      }
      range.append(svg("title", {}, fmtValue(s.median, metric)));
      const lx = Math.max(x(s.median), x(s.max)) + 12;
      root.append(bar, range);
      // The best tool (×1) gets a filled badge, the others a plain label.
      const star = () => (s.unfaithful && !withValues ? [svg("tspan", { class: "diverge", dx: 0 }, "* ")] : []);
      if (s.ratio === 1) {
        const txt = fmtValue(s.median, metric);
        const bx = lx + textWidth(txt) + (s.unfaithful && !withValues ? 12 : 0) + 10;
        const m = icon("medal", "medal-chart");
        for (const [k, v] of Object.entries({ x: bx + 5, y: cy - 11, width: 22, height: 22 })) m.setAttribute(k, v);
        root.append(svg("text", {
          x: lx, y: cy + 6, class: "ratio", "text-anchor": "start",
        }, ...star(), txt), svg("circle", {
          cx: bx + 16, cy, r: 16, class: "best-badge",
        }), m);
      } else {
        root.append(svg("text", {
          x: lx, y: cy + 6, class: withValues ? "ratio factor dim" : "ratio factor", "text-anchor": "start",
        }, ...star(), ...(withValues ? [svg("tspan", { class: "raw" }, fmtValue(s.median, metric) + "  ")] : []),
        fmtRatio(s.ratio, metric)));
      }
    }
  });
  return root;
}


let sortKey = "time", sortDir = 1;

// Small medal for the best result of a column.
function medal() {
  const badge = el("span", { class: "medal", role: "img", "aria-label": "best", title: "Best" });
  badge.append(icon("medal", "icon-sm"));
  return badge;
}

// Danger icon when some successful runs do not reproduce the source.
function danger(s) {
  if (!s.unfaithful) return "";
  const badge = el("span", {
    class: "danger", role: "img", tabindex: 0,
    title: `${s.unfaithful} run${s.unfaithful > 1 ? "s" : ""} not faithful: the target differs from the source`,
    "aria-label": "not faithful",
  });
  badge.append(icon("danger", "icon-sm"));
  return badge;
}

// Is this tool's count the greatest of the column? Only when counts differ.
function bestCount(rows, count, s) {
  const counts = rows.map(count);
  const mine = count(rows.find((r) => r.base === s));
  return Math.min(...counts) !== Math.max(...counts) && mine === Math.max(...counts);
}

function renderTable(byMetric, metrics) {
  const cols = [
    ["name", "Tool"],
    ...(currentPhase === "migrate" ? [["faithful", "Faithful"]] : []),
    ...metrics.map((m) => [m, LABELS[m]]),
    ["ok", "Success"],
  ];
  const rows = byMetric.time.map((s, i) => ({
    base: s,
    median: Object.fromEntries(metrics.map((m) => [m, byMetric[m][i].median])),
    ratio: Object.fromEntries(metrics.map((m) => [m, byMetric[m][i].ratio])),
  }));
  const n = (s) => s.tool.runs.length;
  const get = (r, k) => ({
    ok: n(r.base) - r.base.failed,
    faithful: n(r.base) - r.base.failed - r.base.unfaithful,
  })[k] ?? r.median[k] ?? r.base[k];
  rows.sort((a, b) => {
    const [va, vb] = [get(a, sortKey), get(b, sortKey)];
    if (va == null) return 1;
    if (vb == null) return -1;
    return (va < vb ? -1 : va > vb ? 1 : 0) * sortDir;
  });

  const head = el("tr", {});
  for (const [k, label] of cols) {
    const th = el("th", { scope: "col", tabindex: 0, "aria-sort": k === sortKey ? (sortDir > 0 ? "ascending" : "descending") : "none" }, label);
    const sort = () => {
      sortDir = k === sortKey ? -sortDir : 1;
      sortKey = k;
      refresh();
    };
    th.addEventListener("click", sort);
    th.addEventListener("keydown", (e) => e.key === "Enter" && sort());
    head.append(th);
  }
  $("table").tHead.replaceChildren(head);

  const body = $("table").tBodies[0];
  body.replaceChildren();
  for (const { base: s, median, ratio } of rows) {
    body.append(el("tr", {},
      el("th", { scope: "row" },
        el("span", { class: "swatch", style: toolStyle(s.name) }), s.name),
      ...(currentPhase === "migrate"
        ? [el("td", {}, `${n(s) - s.failed - s.unfaithful}/${n(s)}`, danger(s))] : []),
      ...metrics.map((m) => el("td", ratio[m] === 1 ? { class: "best" } : {},
        fmtValue(median[m], m),
        ratio[m] == null || ratio[m] === 1 ? "" : el("small", { class: "ratio-cell" }, ` ${fmtRatio(ratio[m], m)}`),
        ...(ratio[m] === 1 ? [medal()] : []))),
      el("td", bestCount(rows, (r) => n(r.base) - r.base.failed, s) ? { class: "best" } : {},
        `${n(s) - s.failed}/${n(s)}`,
        ...(bestCount(rows, (r) => n(r.base) - r.base.failed, s) ? [medal()] : [])),
    ));
  }
}

// --- Main ------------------------------------------------------------------

let current;
let currentPhase = "migrate";

const PHASE_INTRO = {
  audit: "Audit: the tool analyses the Oracle source and estimates the migration effort. Nothing is migrated.",
  migrate: "Migration: the tool converts the schema, copies the data into PostgreSQL and creates indexes and constraints.",
};

function refresh() {
  const phase = currentPhase;
  $("phase-intro").textContent = PHASE_INTRO[phase];
  const metrics = metricsFor(phase);
  if (phase !== "migrate" && sortKey === "faithful") sortKey = "time";
  // A tool without this phase (no audit, say) has no measure: leave it out.
  const tools = Object.entries(current.tools)
    .filter(([, tool]) => tool.runs.some((r) => r[phase]));
  const byMetric = Object.fromEntries(metrics.map((m) => [m,
    addRatios(tools
      .map(([name, tool]) => summarize(name, tool, phase, m)), m)]));
  // Charts: duration and throughput first, then memory and CPU.
  const CHART_ORDER = ["time", "rate", "mem", "cpu"];
  const caption = (m) => el("figcaption", {}, icon(m, "icon-sm metric-icon"), metricTitle(m), el("small", {}, better(m)));
  $("charts").replaceChildren(...CHART_ORDER.filter((m) => metrics.includes(m)).map((m) => {
    const figure = el("figure", { tabindex: 0, title: "Click to isolate this chart" },
      caption(m), renderChart(bestFirst(byMetric[m]), m));
    const open = () => openChart(m, bestFirst(byMetric[m]));
    figure.addEventListener("click", open);
    figure.addEventListener("keydown", (e) => e.key === "Enter" && open());
    return figure;
  }));
  renderTable(byMetric, metrics);
  $("diverge-note").hidden = !byMetric.time.some((s) => s.unfaithful);
}

try {
  const { data } = await load();
  current = data;
  $("status").hidden = true;
  renderContext(data);
  renderTools(data);
  $("results").hidden = false;
  const tabs = [...document.querySelectorAll("#phase [role=tab]")];
  const select = (tab) => {
    currentPhase = tab.dataset.phase;
    for (const t of tabs) {
      t.setAttribute("aria-selected", String(t === tab));
      t.tabIndex = t === tab ? 0 : -1;
    }
    $("panel").setAttribute("aria-labelledby", tab.id);
    tab.focus();
    refresh();
  };
  tabs.forEach((tab, i) => {
    tab.addEventListener("click", () => select(tab));
    tab.addEventListener("keydown", (e) => {
      const d = { ArrowRight: 1, ArrowLeft: -1 }[e.key];
      if (d) select(tabs[(i + d + tabs.length) % tabs.length]);
    });
  });
  refresh();
} catch (e) {
  $("status").textContent = e.message;
}
