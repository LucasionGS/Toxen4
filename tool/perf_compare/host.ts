/**
 * The Deno side of `apphost.py`: starts one app through it, follows its events, asks for samples and closes the app.
 * Shared by `toxen3_driver.ts` and `toxen4_driver.ts`, so both apps are started, watched, sampled and closed the same
 * way.
 */
import { TextLineStream } from "@std/streams/text-line-stream";

/**
 * One line `apphost.py` printed. `t` is epoch ms.
 */
export interface HostEvent {
  event: string;
  t: number;
  [key: string]: unknown;
}

export interface HostOptions {
  command: string[];
  /**
   * `apphost.py` appends every event here.
   */
  eventsFile: string;
  logFile: string;
  /**
   * Capture side of the silent loopback, so `audioOnset` events are reported.
   */
  audioDevice?: string;
}

const TOOL_DIR = new URL(".", import.meta.url).pathname;

/**
 * Where the raw results of one driver run go, one JSON object per line.
 */
export class RawWriter {
  constructor(private readonly path: string, private readonly app: string) { }

  /**
   * Appends one record, tagged with the app.
   */
  public async write(record: Record<string, unknown>): Promise<void> {
    await Deno.writeTextFile(this.path, JSON.stringify({ app: this.app, ...record }) + "\n", { append: true });
  }
}

export class AppHost {
  public readonly events: HostEvent[] = [];
  private readonly _waiters = new Set<() => void>();
  private readonly _process: Deno.ChildProcess;
  private readonly _stdin: WritableStreamDefaultWriter<Uint8Array>;
  private _ended = false;
  public readonly ended: Promise<void>;

  private constructor(process: Deno.ChildProcess) {
    this._process = process;
    this._stdin = process.stdin.getWriter();
    this.ended = this._read();
  }

  /**
   * Starts the app through `apphost.py` and returns once the `spawn` event arrived.
   */
  public static async start(opts: HostOptions): Promise<AppHost> {
    const args = [`${TOOL_DIR}apphost.py`, "--out", opts.eventsFile, "--log", opts.logFile];
    if (opts.audioDevice) args.push("--audio-device", opts.audioDevice);
    const process = new Deno.Command("python3", {
      args: [...args, "--", ...opts.command],
      stdin: "piped",
      stdout: "piped",
      stderr: "inherit",
    }).spawn();
    const host = new AppHost(process);
    await host.waitFor("spawn", 10_000);
    return host;
  }

  private async _read(): Promise<void> {
    const lines = this._process.stdout.pipeThrough(new TextDecoderStream()).pipeThrough(new TextLineStream());
    for await (const line of lines) {
      if (!line.startsWith("{")) continue;
      try {
        this.events.push(JSON.parse(line));
      } catch {
        continue;
      }
      for (const wake of this._waiters) wake();
    }
    await this._process.status;
    this._ended = true;
    for (const wake of this._waiters) wake();
  }

  /**
   * Time of the first event named `name`, relative to `spawn`, or `null` if it never came.
   */
  public sinceSpawn(name: string): number | null {
    const spawn = this.events.find((e) => e.event === "spawn");
    const event = this.events.find((e) => e.event === name);
    return spawn && event ? event.t - spawn.t : null;
  }

  /**
   * Waits for the first event (at or after index `from`) named `name` that matches `match`.
   * @throws When it doesn't come within `timeoutMs` or apphost ends first.
   */
  public waitFor(name: string, timeoutMs: number, match?: (event: HostEvent) => boolean, from = 0): Promise<HostEvent> {
    return new Promise((resolve, reject) => {
      const check = () => {
        const found = this.events.slice(from).find((e) => e.event === name && (!match || match(e)));
        if (found) {
          done();
          resolve(found);
        }
        else if (this._ended) {
          done();
          reject(new Error(`The app ended before "${name}" arrived.`));
        }
      };
      const timer = setTimeout(() => {
        done();
        reject(new Error(`"${name}" didn't arrive within ${timeoutMs} ms.`));
      }, timeoutMs);
      const done = () => {
        clearTimeout(timer);
        this._waiters.delete(check);
      };
      this._waiters.add(check);
      check();
    });
  }

  private async _send(line: string): Promise<void> {
    await this._stdin.write(new TextEncoder().encode(line + "\n"));
  }

  /**
   * Samples CPU and memory of the app's process tree for `seconds` and returns the `sample` event.
   */
  public async sample(label: string, seconds: number): Promise<HostEvent> {
    const from = this.events.length;
    await this._send(`sample ${label} ${seconds}`);
    return await this.waitFor("sample", seconds * 1000 + 10_000, (e) => e.label === label, from);
  }

  /**
   * Sends WM_DELETE_WINDOW and returns the `closed` (or `closeTimeout`) event once the process tree is gone.
   */
  public async close(): Promise<HostEvent> {
    const from = this.events.length;
    await this._send("close");
    const event = await Promise.race([
      this.waitFor("closed", 30_000, undefined, from),
      this.waitFor("closeTimeout", 30_000, undefined, from),
    ]);
    await this.ended;
    return event;
  }

  /**
   * Kills the app's whole session without timing anything.
   */
  public async kill(): Promise<void> {
    if (this._ended) return;
    await this._send("kill").catch(() => { });
    await this.ended;
  }
}

/**
 * Resolves after `ms`.
 */
export function wait(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

export interface ColdStartOptions {
  runs: number;
  library: number;
  raw: RawWriter;
  /**
   * Writes the settings and anything else a fresh launch needs.
   */
  prepare: () => Promise<void>;
  host: () => HostOptions;
  /**
   * How long to leave the app running before closing it. Unit is in ms.
   */
  settleMs?: number;
}

/**
 * Starts and closes the app `opts.runs` times after one warm-up launch, timing everything from outside: window
 * mapped, first non-blank frame, first audio of the autoplayed song, and the close.
 */
export async function coldStarts(opts: ColdStartOptions): Promise<void> {
  for (let run = 0; run <= opts.runs; run++) {
    await opts.prepare();
    const host = await AppHost.start(opts.host());
    try {
      await host.waitFor("firstFrame", 60_000);
      await host.waitFor("audioOnset", 30_000).catch(() => null);
      await wait(opts.settleMs ?? 3000);
      const closed = await host.close();
      const record = {
        kind: "coldstart",
        library: opts.library,
        run,
        warmup: run === 0,
        windowMappedMs: host.sinceSpawn("windowMapped"),
        mainWindowMappedMs: host.sinceSpawn("mainWindowMapped"),
        firstFrameMs: host.sinceSpawn("firstFrame"),
        firstAudioMs: host.sinceSpawn("audioOnset"),
        closeMs: closed.event === "closed" ? closed.ms : null,
      };
      console.log(`  ${run === 0 ? "warm-up" : `run ${run}`}: map ${fmt(record.mainWindowMappedMs)}, frame ${fmt(record.firstFrameMs)}, audio ${fmt(record.firstAudioMs)}, close ${fmt(record.closeMs as number | null)} ms`);
      await opts.raw.write(record);
    } catch (error) {
      await host.kill();
      throw error;
    }
  }
}

function fmt(value: number | null): string {
  return value === null ? "n/a" : value.toFixed(0);
}
