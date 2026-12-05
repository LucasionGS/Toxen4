/**
 * Screenshots every visualizer case on the web renderers and compares it with the desktop render.
 *
 * Serves a build of `web_visualizer_check.dart` (CanvasKit from the JS build, skwasm from the `--wasm` build) with the
 * cross-origin isolation headers, plus `tool/fixtures` at `/fixtures/`. For each case the page draws the fixed spectrum
 * and the driver screenshots it, then compares the PNG with the right half of `docs/parity-screens/phase4/visualizers/<id>.png`
 * (ImageMagick `compare`, mean absolute error as a fraction of full scale). It also counts the non-black pixels, so a
 * blank render shows up.
 *
 * Build first:
 *   flutter build web --release -t tool/web_visualizer_check/web_visualizer_check.dart -o build/web_vis_js
 *   flutter build web --release --wasm -t tool/web_visualizer_check/web_visualizer_check.dart -o build/web_vis_wasm
 *
 * Usage: `deno run -A tool/web_visualizer_check/web_visualizer_check.ts [--build build/web_vis_js] [--out build/web_vis_out/canvaskit]
 *   [--cases id1,id2] [--expect canvaskit|skwasm] [--echo regex]`
 * `--echo` prints the page's console messages that match the regex, for debugging a case.
 * Set `CHROME` to the browser binary when it isn't found on the usual paths. Writes `<out>/<id>.png` and `<out>/report.json`.
 */
import { serveDir } from "jsr:@std/http@1/file-server";
import { chromium, type Page } from "npm:playwright-core@1.57.0";

/** MAE (fraction of full scale) above which a render is flagged as different from the desktop one. */
const MAE_FLAG = 0.02;
/** Non-black fraction below which a render counts as blank when the reference isn't. */
const BLANK_FRACTION = 0.0001;
const BROWSER_PATHS = ["/usr/bin/chromium", "/usr/bin/google-chrome", "/usr/bin/google-chrome-stable"];
const REFERENCE_DIR = "docs/parity-screens/phase4/visualizers";
const READY_TIMEOUT_MS = 120_000;
const CASE_TIMEOUT_MS = 120_000;

interface CaseResult {
  id: string;
  ok: boolean;
  error?: string;
  recordMs?: number;
  totalMs?: number;
  mae?: number;
  litFraction?: number;
  referenceLitFraction?: number;
  verdict: "match" | "differs" | "blank" | "error";
  /** Set when the first render was flagged and the second one matched. */
  firstRenderVerdict?: string;
  firstRenderMae?: number;
}

const args = parseArgs(Deno.args);
const buildDir = args.build ?? "build/web_vis_js";
const outDir = args.out ?? "build/web_vis_out/canvaskit";
const echo = args.echo ? new RegExp(args.echo) : undefined;
const only = args.cases?.split(",").filter((name) => name.length > 0);

/**
 * Parses `--name value` pairs.
 */
function parseArgs(argv: string[]): Record<string, string> {
  const parsed: Record<string, string> = {};
  for (let i = 0; i < argv.length; i += 2) {
    const name = argv[i];
    if (!name.startsWith("--") || i + 1 >= argv.length) throw new Error(`Bad argument ${name}. Use --build, --out, --cases or --expect.`);
    parsed[name.slice(2)] = argv[i + 1];
  }
  return parsed;
}

/**
 * Returns the first browser binary that exists, preferring the `CHROME` environment variable.
 */
async function findBrowser(): Promise<string> {
  const candidates = [Deno.env.get("CHROME"), ...BROWSER_PATHS].filter((path): path is string => !!path);
  for (const path of candidates) {
    if (await Deno.stat(path).then(() => true).catch(() => false)) return path;
  }
  throw new Error(`No Chromium or Chrome found. Set CHROME to the browser binary (tried ${candidates.join(", ")}).`);
}

/**
 * Runs ImageMagick and returns its stdout and stderr together (`compare` prints its metric on stderr).
 */
async function magick(command: string[]): Promise<string> {
  const output = await new Deno.Command(command[0], { args: command.slice(1), stdout: "piped", stderr: "piped" }).output();
  return new TextDecoder().decode(output.stdout) + new TextDecoder().decode(output.stderr);
}

/**
 * Fraction of pixels that aren't pure black.
 */
async function litFraction(path: string): Promise<number> {
  const output = await magick(["magick", path, "-alpha", "off", "-colorspace", "Gray", "-threshold", "0", "-format", "%[fx:mean]", "info:"]);
  return parseFloat(output);
}

/**
 * Mean absolute error between two PNGs as a fraction of full scale, or 1 when they can't be compared.
 */
async function meanError(a: string, b: string): Promise<number> {
  // Example:
  // 1234.5 (0.0188)
  const match = /\(([\d.e+-]+)\)/.exec(await magick(["compare", "-metric", "MAE", a, b, "null:"]));
  return match ? parseFloat(match[1]) : 1;
}

const server = Deno.serve({ hostname: "127.0.0.1", port: 0, onListen: () => {} }, async (request) => {
  const url = new URL(request.url);
  const fixtures = url.pathname.startsWith("/fixtures/");
  const response = fixtures
    ? await serveDir(new Request(new URL(url.pathname.slice("/fixtures".length), url), request), { fsRoot: "tool/fixtures", quiet: true })
    : await serveDir(request, { fsRoot: buildDir, quiet: true });
  response.headers.set("Cross-Origin-Opener-Policy", "same-origin");
  response.headers.set("Cross-Origin-Embedder-Policy", "require-corp");
  return response;
});

await Deno.mkdir(outDir, { recursive: true });
const browser = await chromium.launch({
  executablePath: await findBrowser(),
  args: ["--mute-audio", "--use-angle=swiftshader", "--enable-unsafe-swiftshader"],
});


/**
 * Draws a case on the page, screenshots it and compares it with the desktop render.
 */
async function renderOnce(id: string): Promise<CaseResult> {
  const reply = await Promise.race([
    page.evaluate((caseId) => (globalThis as unknown as { toxenCheck: { render(id: string): Promise<string> } }).toxenCheck.render(caseId), id),
    new Promise<string>((resolve) => setTimeout(() => resolve(JSON.stringify({ id, ok: false, error: "timed out" })), CASE_TIMEOUT_MS)),
  ]);
  const parsed = JSON.parse(reply) as { ok: boolean; error?: string; recordMs?: number; totalMs?: number };
  const result: CaseResult = { id, ok: parsed.ok, error: parsed.error, recordMs: parsed.recordMs, totalMs: parsed.totalMs, verdict: "error" };
  if (!parsed.ok) return result;
  const path = `${outDir}/${id}.png`;
  await page.screenshot({ path });
  // The committed references are Toxen3 (left) and Toxen4 (right) side by side
  const reference = `${outDir}/reference/${id}.png`;
  await Deno.mkdir(`${outDir}/reference`, { recursive: true });
  await magick(["magick", `${REFERENCE_DIR}/${id}.png`, "-crop", "1920x1080+1920+0", "+repage", reference]);
  result.litFraction = await litFraction(path);
  result.referenceLitFraction = await litFraction(reference);
  result.mae = await meanError(path, reference);
  result.verdict = result.litFraction < BLANK_FRACTION && result.referenceLitFraction >= BLANK_FRACTION
    ? "blank"
    : result.mae > MAE_FLAG ? "differs" : "match";
  return result;
}

const results: CaseResult[] = [];
const consoleErrors: string[] = [];
const requested = new Set<string>();
let caseIds: string[] = [];
let renderer = "unknown";
let page: Page;
try {
  page = await browser.newPage({ viewport: { width: 1920, height: 1080 }, deviceScaleFactor: 1 });
  page.on("pageerror", (error) => consoleErrors.push(`pageerror: ${error.message}`));
  page.on("console", (message) => {
    if (echo?.test(message.text())) console.log(`  page: ${message.text()}`);
    if (message.type() === "error" || message.type() === "warning") consoleErrors.push(`${message.type()}: ${message.text()}`);
  });
  page.on("request", (request) => {
    const name = new URL(request.url()).pathname.split("/").pop() ?? "";
    if (/skwasm|canvaskit/.test(name)) requested.add(name);
  });

  await page.goto(`http://127.0.0.1:${server.addr.port}/`);
  await page.waitForFunction(() => (globalThis as { toxenCheck?: { ready?: boolean } }).toxenCheck?.ready === true, undefined, {
    timeout: READY_TIMEOUT_MS,
  });
  renderer = [...requested].some((name) => name.includes("skwasm")) ? "skwasm" : [...requested].some((name) => name.includes("canvaskit")) ? "canvaskit" : "unknown";
  console.log(`Renderer files requested: ${[...requested].join(", ")} -> ${renderer}`);
  if (args.expect && args.expect !== renderer) throw new Error(`Expected the ${args.expect} renderer, got ${renderer}.`);

  caseIds = await page.evaluate(() => (globalThis as unknown as { toxenCheck: { cases(): string[] } }).toxenCheck.cases());
  for (const id of caseIds) {
    if (only && !only.includes(id)) continue;
    let result = await renderOnce(id);
    if (result.verdict === "blank" || result.verdict === "differs") {
      // A style that makes a GPU resource on first use may draw it from the second frame on
      const retry = await renderOnce(id);
      if (retry.verdict === "match") {
        result = { ...retry, firstRenderVerdict: result.verdict, firstRenderMae: result.mae };
      }
    }
    results.push(result);
    console.log(`${id.padEnd(40)} ${result.verdict.padEnd(8)} mae=${result.mae?.toFixed(4) ?? "-"}${result.firstRenderVerdict ? ` (first render ${result.firstRenderVerdict}, mae=${result.firstRenderMae?.toFixed(4)})` : ""} lit=${result.litFraction?.toFixed(4) ?? "-"}/${result.referenceLitFraction?.toFixed(4) ?? "-"}${result.error ? ` ${result.error}` : ""}`);
  }
} finally {
  await browser.close();
  await server.shutdown();
}

const counts: Record<string, number> = {};
for (const result of results) counts[result.verdict] = (counts[result.verdict] ?? 0) + 1;
await Deno.writeTextFile(`${outDir}/report.json`, JSON.stringify({ renderer, counts, consoleErrors: [...new Set(consoleErrors)].slice(0, 50), results }, null, 2));
console.log(`\n${renderer}: ${JSON.stringify(counts)} of ${results.length} cases (report: ${outDir}/report.json)`);
for (const error of [...new Set(consoleErrors)].slice(0, 10)) console.log(`console: ${error}`);
if (results.some((result) => result.verdict === "error" || result.verdict === "blank")) Deno.exit(1);
