/**
 * Turns the raw records of a run (`build/perf_compare/raw.jsonl`) into `results.json` and the comparison table in
 * `results.md`.
 *
 * Times are reported as median (min-max) over the runs. Frame figures pool the intervals between consecutive frames
 * of every record of a scenario: average FPS is frames over time, the 1% low is the frame rate of the slowest 1% of
 * intervals, and janky frames are intervals over 1.5 vsync (25 ms at 60 Hz).
 *
 * `--raw` holds the software-rendered run (Xvfb) and `--raw-gpu` the GPU run (gamescope headless); each table shows
 * both side by side, and a missing or empty file shows as n/a.
 *
 * Usage: deno run -A --config tool/perf_compare/deno.json tool/perf_compare/report.ts --raw FILE [--raw-gpu FILE]
 *   --out DIR [--suite-seconds N] [--toxen3-dir DIR] [--toxen4-dir DIR] [--toxen3-version V] [--toxen4-version V]
 */
import { parseArgs } from "@std/cli/parse-args";

const args = parseArgs(Deno.args, {
  string: ["raw", "raw-gpu", "out", "suite-seconds", "toxen3-dir", "toxen4-dir", "toxen3-version", "toxen4-version"],
});
if (!args.raw || !args.out) throw new Error("Pass --raw FILE and --out DIR.");

const APPS = ["toxen3", "toxen4"] as const;
type App = typeof APPS[number];

/**
 * Frame intervals over this many ms count as janky: 1.5 frames at 60 Hz.
 */
const JANK_MS = 25;

interface RawRecord {
  app: App;
  kind: string;
  [key: string]: unknown;
}

interface Summary {
  median: number;
  min: number;
  max: number;
  n: number;
}

interface FrameSummary {
  frames: number;
  seconds: number;
  avgFps: number;
  low1Fps: number;
  p50Ms: number;
  p95Ms: number;
  p99Ms: number;
  jankPercent: number;
  source: string;
  records: number;
  buildP95Ms?: number;
  rasterP95Ms?: number;
}

//#region Stats

function percentile(sorted: number[], p: number): number {
  if (!sorted.length) return NaN;
  const index = Math.min(sorted.length - 1, Math.max(0, Math.ceil((p / 100) * sorted.length) - 1));
  return sorted[index];
}

function summarize(values: (number | null | undefined)[]): Summary | null {
  const valid = values.filter((v): v is number => typeof v === "number" && isFinite(v)).sort((a, b) => a - b);
  if (!valid.length) return null;
  const mid = valid.length / 2;
  const median = valid.length % 2 ? valid[Math.floor(mid)] : (valid[mid - 1] + valid[mid]) / 2;
  return { median, min: valid[0], max: valid[valid.length - 1], n: valid.length };
}

function frameSummary(records: RawRecord[]): FrameSummary | null {
  const intervals: number[] = [];
  const builds: number[] = [];
  const rasters: number[] = [];
  for (const record of records) {
    const stamps = (record.timestamps as number[] | undefined) ?? [];
    for (let i = 1; i < stamps.length; i++) intervals.push(stamps[i] - stamps[i - 1]);
    builds.push(...((record.buildMs as number[] | undefined) ?? []));
    rasters.push(...((record.rasterMs as number[] | undefined) ?? []));
  }
  if (intervals.length < 2) return null;
  const sorted = [...intervals].sort((a, b) => a - b);
  const total = intervals.reduce((sum, v) => sum + v, 0);
  const worst = sorted.slice(Math.floor(sorted.length * 0.99));
  const worstMean = worst.reduce((sum, v) => sum + v, 0) / worst.length;
  const summary: FrameSummary = {
    frames: intervals.length,
    seconds: total / 1000,
    avgFps: intervals.length / (total / 1000),
    low1Fps: 1000 / worstMean,
    p50Ms: percentile(sorted, 50),
    p95Ms: percentile(sorted, 95),
    p99Ms: percentile(sorted, 99),
    jankPercent: (intervals.filter((v) => v > JANK_MS).length / intervals.length) * 100,
    source: String(records[0].source),
    records: records.length,
  };
  if (builds.length) summary.buildP95Ms = percentile([...builds].sort((a, b) => a - b), 95);
  if (rasters.length) summary.rasterP95Ms = percentile([...rasters].sort((a, b) => a - b), 95);
  return summary;
}

//#endregion

//#region Collect

async function readRecords(path: string | undefined): Promise<RawRecord[]> {
  if (!path) return [];
  const text = await Deno.readTextFile(path).catch(() => "");
  return text.split("\n").filter(Boolean).map((line) => JSON.parse(line));
}

const COLD_FIELDS = ["windowMappedMs", "mainWindowMappedMs", "firstFrameMs", "firstAudioMs", "closeMs"] as const;
const TIME_METRICS = [
  "play", "next", "search-filter", "search-clear",
  "panel-open-music", "panel-close-music", "panel-open-settings", "panel-close-settings",
];
const SAMPLE_FIELDS = ["cpuPercent", "rssMB", "pssMB", "processes", "threads"] as const;

type PerApp<T> = Partial<Record<App, T | null>>;

interface Dataset {
  runs: number;
  coldstart: Record<string, PerApp<Summary>>;
  times: Record<string, PerApp<Summary>>;
  frames: Record<string, PerApp<FrameSummary>>;
  samples: Record<string, Record<string, PerApp<Summary>>>;
  devices: Record<App, string[]>;
}

/**
 * Summarizes one run's raw records.
 */
function collect(records: RawRecord[]): Dataset {
  const of = (app: App, kind: string, match: (r: RawRecord) => boolean = () => true) =>
    records.filter((r) => r.app === app && r.kind === kind && match(r));

  const coldstart: Dataset["coldstart"] = {};
  for (const app of APPS) {
    for (const library of [500, 2000]) {
      const runs = of(app, "coldstart", (r) => r.library === library && !r.warmup);
      for (const field of COLD_FIELDS) {
        (coldstart[`${field}@${library}`] ??= {})[app] = summarize(runs.map((r) => r[field] as number | null));
      }
    }
  }

  const times: Dataset["times"] = {};
  for (const metric of TIME_METRICS) {
    for (const app of APPS) (times[metric] ??= {})[app] = summarize(of(app, "time", (r) => r.metric === metric).map((r) => r.ms as number | null));
  }

  // The frame source that stands for what the user sees: Toxen3 draws its visualizer in an OffscreenCanvas worker,
  // so its visualizer scenarios use the worker's frames when there are any
  const frames = (app: App, scenario: string, source?: string): FrameSummary | null => {
    const all = of(app, "frames", (r) => r.scenario === scenario);
    let chosen = source ? all.filter((r) => r.source === source) : all;
    if (!source && app === "toxen3") {
      const worker = all.filter((r) => r.source === "worker-rAF");
      chosen = scenario.startsWith("vis-") && scenario !== "vis-none" && worker.length ? worker : all.filter((r) => r.source === "rAF");
    }
    return chosen.length ? frameSummary(chosen) : null;
  };
  const frameResults: Dataset["frames"] = {};
  const scenarios = [...new Set(records.filter((r) => r.kind === "frames").map((r) => r.scenario as string))];
  for (const scenario of scenarios) {
    for (const app of APPS) (frameResults[scenario] ??= {})[app] = frames(app, scenario);
    if (scenario.startsWith("vis-") && frameResults[scenario].toxen3?.source === "worker-rAF") {
      (frameResults[`${scenario}@page`] ??= {}).toxen3 = frames("toxen3", scenario, "rAF");
    }
  }

  const samples: Dataset["samples"] = {};
  const sampleLabels = [...new Set(records.filter((r) => r.kind === "sample").map((r) => r.label as string))];
  const groups: Record<string, (label: string) => boolean> = {
    "idle-500": (l) => l.startsWith("idle-vis-"),
    ...Object.fromEntries(sampleLabels.filter((l) => !l.startsWith("idle-vis-")).map((l) => [l, (x: string) => x === l])),
  };
  for (const [group, match] of Object.entries(groups)) {
    for (const app of APPS) {
      const list = of(app, "sample", (r) => match(r.label as string));
      for (const field of SAMPLE_FIELDS) ((samples[group] ??= {})[field] ??= {})[app] = summarize(list.map((r) => r[field] as number));
    }
  }

  const devices = Object.fromEntries(APPS.map((app) => [
    app,
    [...new Set(of(app, "sample").flatMap((r) => (r.devices as string[] | undefined) ?? []))].sort(),
  ])) as Record<App, string[]>;

  return { runs: records.length, coldstart, times, frames: frameResults, samples, devices };
}

const software = collect(await readRecords(args.raw));
const gpu = collect(await readRecords(args["raw-gpu"]));

async function directorySize(path: string | undefined): Promise<{ bytes: number; files: number } | null> {
  if (!path) return null;
  let bytes = 0;
  let files = 0;
  const walk = async (dir: string) => {
    for await (const entry of Deno.readDir(dir)) {
      const full = `${dir}/${entry.name}`;
      const info = await Deno.lstat(full);
      if (info.isDirectory) await walk(full);
      else {
        bytes += info.size;
        files++;
      }
    }
  };
  try {
    await walk(path);
  } catch {
    return null;
  }
  return { bytes, files };
}

async function command(cmd: string, cmdArgs: string[]): Promise<string> {
  try {
    const output = await new Deno.Command(cmd, { args: cmdArgs, stdout: "piped", stderr: "null" }).output();
    return new TextDecoder().decode(output.stdout).trim();
  } catch {
    return "";
  }
}

const cpuinfo = await Deno.readTextFile("/proc/cpuinfo");
const machine = {
  cpu: cpuinfo.match(/model name\s*:\s*(.+)/)?.[1] ?? "unknown",
  threads: navigator.hardwareConcurrency,
  memoryGB: Math.round(parseInt((await Deno.readTextFile("/proc/meminfo")).match(/MemTotal:\s+(\d+)/)?.[1] ?? "0") / 1048576),
  gpu: (await command("lspci", [])).split("\n").filter((l) => /VGA|3D/.test(l)).map((l) => l.replace(/^\S+\s+/, "")).join("; "),
  kernel: await command("uname", ["-r"]),
  software: "Xvfb 1920x1080x24: no GPU; Chromium composites in software, Flutter renders through Mesa llvmpipe (GLX)",
  gpuDisplay: "gamescope --backend headless 1280x768 at 60 Hz with its own Xwayland: GLX/EGL on the GPU",
};

const install = {
  toxen3: await directorySize(args["toxen3-dir"]),
  toxen4: await directorySize(args["toxen4-dir"]),
};

const results = {
  generated: new Date().toISOString(),
  suiteSeconds: args["suite-seconds"] ? parseInt(args["suite-seconds"]) : null,
  versions: { toxen3: args["toxen3-version"] ?? null, toxen4: args["toxen4-version"] ?? null },
  machine,
  software,
  gpu,
  install,
};
await Deno.writeTextFile(`${args.out}/results.json`, JSON.stringify(results, null, 2) + "\n");

//#endregion

//#region Markdown

type Better = "lower" | "higher";

function fmt(value: number, digits: number): string {
  return isFinite(value) ? value.toFixed(digits) : "n/a";
}

function timeCell(s: Summary | null | undefined, digits = 0): string {
  if (!s) return "n/a";
  return s.n > 1 ? `${fmt(s.median, digits)} (${fmt(s.min, digits)}-${fmt(s.max, digits)})` : fmt(s.median, digits);
}

function difference(t3: number | null | undefined, t4: number | null | undefined, better: Better): string {
  if (t3 == null || t4 == null || !isFinite(t3) || !isFinite(t4)) return "n/a";
  if (t3 === t4) return "same";
  if (t3 === 0) return better === "lower" ? "Toxen4 worse" : "Toxen4 better";
  const change = ((t4 - t3) / Math.abs(t3)) * 100;
  if (Math.abs(change) < 1) return "same";
  const ratio = t4 / t3;
  const good = better === "lower" ? change < 0 : change > 0;
  const factor = ratio === 0 ? "" : ratio >= 1 ? `${fmt(ratio, 2)}x, ` : `1/${fmt(1 / ratio, 2)}, `;
  return `${change > 0 ? "+" : ""}${fmt(change, 0)}% (${factor}${good ? "better" : "worse"})`;
}

const DATASETS: [string, Dataset][] = [["software", software], ["GPU", gpu]];
const HEADER = "| Toxen3 | Toxen4 | Toxen4 vs Toxen3 | Toxen3 GPU | Toxen4 GPU | Toxen4 vs Toxen3 GPU |";
const RULE = "|---|---|---|---|---|---|";

/**
 * The six value cells of one row: for each dataset, both apps and the difference.
 */
function cells<T>(pick: (d: Dataset) => PerApp<T> | undefined, cell: (v: T | null | undefined) => string, value: (v: T) => number, better: Better): string {
  return DATASETS.map(([, d]) => {
    const row = pick(d) ?? {};
    const a = row.toxen3;
    const b = row.toxen4;
    return `${cell(a)} | ${cell(b)} | ${difference(a ? value(a) : null, b ? value(b) : null, better)}`;
  }).join(" | ");
}

function runs(pick: (d: Dataset) => PerApp<Summary> | undefined): string {
  return DATASETS.map(([, d]) => `${pick(d)?.toxen3?.n ?? 0}/${pick(d)?.toxen4?.n ?? 0}`).join(", ");
}

const lines: string[] = [];
const push = (...items: string[]) => lines.push(...items);

push(
  "# Toxen3 vs Toxen4 performance",
  "",
  `Generated ${results.generated} by \`tool/perf_compare/run.sh\`${results.suiteSeconds ? ` (suite took ${Math.round(results.suiteSeconds / 60)} min)` : ""}. ` +
    `Toxen3 ${results.versions.toxen3 ?? "?"} (installed Electron release) vs Toxen4 ${results.versions.toxen4 ?? "?"} (Flutter release build).`,
  "",
  `Machine: ${machine.cpu} (${machine.threads} threads, ${machine.memoryGB} GB RAM), ${machine.gpu || "GPU unknown"}, Linux ${machine.kernel}.`,
  "",
  `- Software columns: ${machine.software}.`,
  `- GPU columns: ${machine.gpuDisplay}.${gpu.runs ? "" : " No GPU run in this report (n/a)."}`,
  "- Window 1280x768, audio to the snd-aloop loopback, no network, scratch home, the same invented library for both apps.",
  "",
  "Times are median (min-max) in ms. n is measured runs as Toxen3/Toxen4 for software, then GPU. The difference is Toxen4 relative to Toxen3; " +
    "\"1/2.00\" means half of Toxen3's value.",
  "",
);

push("## Startup and close (unmodified apps, measured from outside)", "", `| Metric ${HEADER} n |`, `|---${RULE}---|`);
const coldLabels: Record<string, string> = {
  windowMappedMs: "spawn -> first window mapped",
  mainWindowMappedMs: "spawn -> main window mapped",
  firstFrameMs: "spawn -> first non-blank frame",
  firstAudioMs: "spawn -> autoplayed song audible",
  closeMs: "close request -> process tree gone",
};
for (const library of [500, 2000]) {
  for (const field of COLD_FIELDS) {
    const pick = (d: Dataset) => d.coldstart[`${field}@${library}`];
    push(`| ${coldLabels[field]} (${library} songs) | ${cells(pick, (v) => timeCell(v), (v) => v.median, "lower")} | ${runs(pick)} |`);
  }
}
push("");

push("## Interaction times (2000-song library, visualizer off)", "", `| Metric ${HEADER} n |`, `|---${RULE}---|`);
const timeLabels: Record<string, string> = {
  "play": "play a song from the list (paused) -> position moving",
  "next": "next song -> its position moving",
  "search-filter": "search + Enter -> filtered list drawn",
  "search-clear": "clear search -> full list drawn",
  "panel-open-music": "open Music panel -> animations done",
  "panel-close-music": "close Music panel -> animations done",
  "panel-open-settings": "open Settings panel -> animations done",
  "panel-close-settings": "close Settings panel -> animations done",
};
for (const metric of TIME_METRICS) {
  const pick = (d: Dataset) => d.times[metric];
  push(`| ${timeLabels[metric]} | ${cells(pick, (v) => timeCell(v, 1), (v) => v.median, "lower")} | ${runs(pick)} |`);
}
push("");

push(
  "## Frame pacing",
  "",
  "Intervals between consecutive frames, pooled over every record of the scenario. Toxen3: `requestAnimationFrame` " +
    "timestamps in the page, and in the visualizer's OffscreenCanvas worker for the visualizer rows (its page thread is " +
    "listed separately); Toxen4: `FrameTiming` raster-finish times. Both are capped at 60 Hz, so the percentiles and " +
    "janky share say more than the average. Toxen4's last row per scenario is its own per-frame work (UI thread build, " +
    "raster thread), p95.",
  "",
  `| Scenario | Metric ${HEADER}`,
  `|---|---${RULE}`,
);
const frameLabel = (s: string) => {
  const [scenario, page] = s.split("@");
  const base = scenario === "idle" ? "idle, paused: frames drawn unasked (Toxen3: n/a, rAF itself asks for frames)"
    : scenario === "playing-novis" ? "playing, visualizer off (2000 songs)"
    : scenario === "scroll" ? "scrolling the 2000-song list"
    : scenario.startsWith("vis-") ? `playing, visualizer ${scenario.slice(4)}`
    : scenario.startsWith("panel-") ? `${scenario.slice(6).replace("-", " ")} panel animation`
    : scenario;
  return page ? `${base} (Toxen3 page thread)` : base;
};
const frameOrder = (s: string) =>
  s.startsWith("panel-") ? 0 : s === "scroll" ? 1 : s === "idle" ? 2 : s === "playing-novis" ? 3 : s === "vis-none" ? 4 : 5;
const scenarioKeys = [...new Set(DATASETS.flatMap(([, d]) => Object.keys(d.frames)))]
  .sort((a, b) => frameOrder(a) - frameOrder(b) || a.localeCompare(b));
for (const scenario of scenarioKeys) {
  const label = frameLabel(scenario);
  const pick = (d: Dataset) => d.frames[scenario];
  const rows: [string, (f: FrameSummary) => number, Better, (f: FrameSummary | null | undefined) => string][] = [
    ["avg FPS", (f) => f.avgFps, "higher", (f) => f ? `${fmt(f.avgFps, 1)} (${f.frames})` : "n/a"],
    ["1% low FPS", (f) => f.low1Fps, "higher", (f) => f ? fmt(f.low1Fps, 1) : "n/a"],
    ["interval p50/p95/p99 ms", (f) => f.p95Ms, "lower", (f) => f ? `${fmt(f.p50Ms, 1)}/${fmt(f.p95Ms, 1)}/${fmt(f.p99Ms, 1)}` : "n/a"],
    ["janky (> 25 ms) %", (f) => f.jankPercent, "lower", (f) => f ? fmt(f.jankPercent, 1) : "n/a"],
  ];
  for (const [metric, value, better, cell] of rows) push(`| ${label} | ${metric} | ${cells(pick, cell, value, better)} |`);
  const work = (f: FrameSummary | null | undefined) => f?.buildP95Ms !== undefined ? `${fmt(f.buildP95Ms, 2)} / ${fmt(f.rasterP95Ms ?? NaN, 2)}` : "-";
  if (DATASETS.some(([, d]) => d.frames[scenario]?.toxen4?.buildP95Ms !== undefined)) {
    push(`| ${label} | Toxen4 build / raster p95 ms | ${DATASETS.map(([, d]) => `- | ${work(d.frames[scenario]?.toxen4)} | -`).join(" | ")} |`);
  }
}
push("(n frames in brackets after the average.)", "");

push(
  "## Resources",
  "",
  "Whole process tree (every process in the app's session): CPU in % of one core from utime+stime over the sample, " +
    "memory summed over `/proc/<pid>/smaps_rollup` at its end. \"idle (500 songs)\" is the median of the paused samples " +
    "taken before each visualizer run.",
  "",
  `| State | Metric ${HEADER}`,
  `|---|---${RULE}`,
);
const sampleLabel = (s: string) => ({
  "idle-500": "idle, paused (500 songs)",
  "idle": "idle, paused (2000 songs)",
  "playing-novis": "playing, visualizer off (2000 songs)",
  "after-ui": "playing, after the UI steps (2000 songs)",
}[s] ?? (s.startsWith("vis-") ? `playing, visualizer ${s.slice(4)} (500 songs)` : s));
const sampleRank = (s: string) => s === "idle-500" ? 0 : s === "idle" ? 1 : s === "playing-novis" ? 2 : s.startsWith("vis-") ? 3 : 4;
const groupKeys = [...new Set(DATASETS.flatMap(([, d]) => Object.keys(d.samples)))].sort((a, b) => sampleRank(a) - sampleRank(b) || a.localeCompare(b));
for (const group of groupKeys) {
  for (const [field, metric, digits] of [["cpuPercent", "CPU % of one core", 1], ["rssMB", "RSS MB", 0], ["pssMB", "PSS MB", 0]] as const) {
    push(`| ${sampleLabel(group)} | ${metric} | ${cells((d) => d.samples[group]?.[field], (v) => timeCell(v, digits), (v) => v.median, "lower")} |`);
  }
  const counts = (d: Dataset, app: App) => {
    const p = d.samples[group]?.processes?.[app];
    const t = d.samples[group]?.threads?.[app];
    return p && t ? `${fmt(p.median, 0)} / ${fmt(t.median, 0)}` : "n/a";
  };
  push(`| ${sampleLabel(group)} | processes / threads | ${DATASETS.map(([, d]) => `${counts(d, "toxen3")} | ${counts(d, "toxen4")} | -`).join(" | ")} |`);
}
push("");
push(
  "Devices the process trees had open while sampled (audio must only be the Loopback card, `pcmC<loopback>D0p`):",
  "",
  ...DATASETS.flatMap(([name, d]) => APPS.map((app) => `- ${name}, ${app}: ${d.devices[app].length ? d.devices[app].map((x) => `\`${x}\``).join(", ") : "none recorded"}`)),
  "",
);

push("## Install size", "", "| Metric | Toxen3 | Toxen4 | Toxen4 vs Toxen3 |", "|---|---|---|---|");
const mb = (x: { bytes: number } | null) => x ? `${fmt(x.bytes / 1048576, 1)} MB` : "n/a";
push(`| install folder, apparent size (Toxen3: /opt/toxen3, Toxen4: release bundle) | ${mb(install.toxen3)} | ${mb(install.toxen4)} | ${difference(install.toxen3?.bytes, install.toxen4?.bytes, "lower")} |`);
push(`| files | ${install.toxen3?.files ?? "n/a"} | ${install.toxen4?.files ?? "n/a"} | - |`);
push("");

await Deno.writeTextFile(`${args.out}/results.md`, lines.join("\n"));
console.log(`Wrote ${args.out}/results.json and results.md`);

//#endregion
