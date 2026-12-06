/**
 * Drives Toxen4 for the performance comparison, the counterpart of `toxen3_driver.ts`.
 *
 * - `coldstart`: launches the unmodified release bundle (`lib/main.dart`) `--runs` times (plus a warm-up) and times it
 *   from outside through `apphost.py`, exactly as Toxen3 is.
 * - `ui` and `vis`: launch the bench bundle (`toxen4_bench.dart`, which boots the app like `main.dart` and then runs
 *   the plan in-process). Its `PERF_EVENT` lines are raw records already; its `PERF_SAMPLE` lines make `apphost.py`
 *   sample the process tree.
 *
 * Toxen4 keeps its settings in `$XDG_DATA_HOME/dev.ionnet.toxen`, so the scratch home in the environment decides what
 * it reads.
 *
 * Usage: deno run -A --config tool/perf_compare/deno.json tool/perf_compare/toxen4_driver.ts MODE --library DIR
 *   --songs N --raw FILE --work DIR --release BINARY --bench BINARY [--runs N] [--style ID] [--audio-device DEV]
 */
import { parseArgs } from "@std/cli/parse-args";
import { AppHost, coldStarts, type HostEvent, RawWriter } from "./host.ts";

const args = parseArgs(Deno.args, {
  string: ["library", "songs", "raw", "work", "runs", "style", "release", "bench", "audio-device", "version"],
});
const mode = String(args._[0] ?? "");
const library = required("library");
const songs = parseInt(required("songs"));
const work = required("work");
const raw = new RawWriter(required("raw"), "toxen4");
const audioDevice = args["audio-device"];
const dataHome = Deno.env.get("XDG_DATA_HOME") ?? "";
if (!dataHome.includes("/build/")) throw new Error(`XDG_DATA_HOME is ${dataHome}. Run this through run.sh, which sets a scratch home under build/.`);

/**
 * How long a bench plan may take. Unit is in ms.
 */
const PLAN_TIMEOUT_MS = 10 * 60_000;

function required(name: string): string {
  const value = args[name];
  if (typeof value !== "string" || !value) throw new Error(`Pass --${name}.`);
  return value;
}

/**
 * Writes Toxen4's settings for one launch, the same keys `toxen3_driver.ts` writes for Toxen3 (Toxen4 reads Toxen3's
 * format). Written fresh every launch.
 */
async function writeSettings(style: string): Promise<void> {
  const dir = `${dataHome}/dev.ionnet.toxen`;
  await Deno.mkdir(dir, { recursive: true });
  const settings = {
    libraryDirectory: library,
    lastShownChangeNotesVersion: args.version ?? "",
    visualizerStyle: style,
    volume: 50,
  };
  await Deno.writeTextFile(`${dir}/settings.json`, JSON.stringify(settings, null, 2));
}

function hostOptions(name: string, binary: string) {
  return { command: [binary], eventsFile: `${work}/${name}.events.jsonl`, logFile: `${work}/${name}.log`, audioDevice };
}

/**
 * Runs one bench plan and copies its records and samples into the raw file.
 */
async function runBench(plan: string, style: string): Promise<void> {
  await writeSettings(style);
  Deno.env.set("TOXEN_PERF_PLAN", plan);
  const name = plan.replace(":", "-");
  const host = await AppHost.start(hostOptions(name, required("bench")));
  try {
    const last = await Promise.race([
      host.waitFor("app", PLAN_TIMEOUT_MS, (e) => ["done", "error"].includes(appData(e).kind as string)),
      host.waitFor("exited", PLAN_TIMEOUT_MS),
    ]);
    for (const event of host.events) {
      if (event.event === "app") {
        const record = appData(event);
        if (record.kind !== "done") await raw.write(record);
      }
      else if (event.event === "sample") {
        const { label, seconds, cpuPercent, rssMB, pssMB, processes, threads, devices } = event;
        await raw.write({ kind: "sample", label, seconds, cpuPercent, rssMB, pssMB, processes, threads, devices, library: songs });
      }
    }
    if (last.event === "exited" || appData(last).kind === "error") {
      throw new Error(`The bench stopped early (${JSON.stringify(last)}). See ${work}/${name}.log.`);
    }
    await host.close();
  } finally {
    await host.kill();
  }
}

function appData(event: HostEvent): Record<string, unknown> {
  return (event.data ?? {}) as Record<string, unknown>;
}

await Deno.mkdir(work, { recursive: true });
switch (mode) {
  case "coldstart":
    await coldStarts({
      runs: parseInt(args.runs ?? "5"),
      library: songs,
      raw,
      prepare: () => writeSettings("none"),
      host: () => hostOptions(`coldstart-${songs}`, required("release")),
    });
    break;
  case "ui":
    console.log("  running the ui plan in the bench");
    await runBench("ui", "none");
    break;
  case "vis":
    console.log(`  running the visualizer plan (${required("style")}) in the bench`);
    await runBench(`vis:${required("style")}`, required("style"));
    break;
  default:
    throw new Error(`Unknown mode "${mode}". Use coldstart, ui or vis.`);
}
