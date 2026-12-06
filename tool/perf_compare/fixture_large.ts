/**
 * Large invented libraries for the performance comparison, in the same Toxen3 desktop layout as
 * `../toxen3_reference/fixture_library.ts` (one folder per song named after its uid, `info.json`, `playlists.json` at
 * the root), which both apps read.
 *
 * Songs get invented artist and title combinations. The media and background files come from a small pool written
 * once and hard-linked into every song folder, so a 2000-song library costs a few MB of disk and generates in seconds.
 * Neither app writes to media or background files, so sharing them is safe.
 *
 * Usage: `deno run -A --config tool/perf_compare/deno.json tool/perf_compare/fixture_large.ts --songs 2000 --out DIR`
 */
import { parseArgs } from "@std/cli/parse-args";
import { backgroundPng, toneWav } from "../toxen3_reference/fixture_library.ts";

/**
 * Length of every pool tone. Unit is in seconds. Long enough for the 20 s visualizer runs.
 */
const SONG_SECONDS = 90;

const POOL_TONES_HZ = [220, 262, 330, 392];

const POOL_BACKGROUNDS = [
  ["#2b1055", "#7597de", "#1fa2a6"],
  ["#0f2027", "#2c5364"],
  ["#42275a", "#734b6d"],
  ["#b24592", "#f15f79"],
];

const ARTIST_WORDS = ["Nova", "Echo", "Velvet", "Hollow", "Kite", "Mira", "Quiet", "Copper", "Glass", "Lantern", "Paper", "Neon", "Amber", "Cobalt", "Silver", "Willow"];
const ARTIST_NOUNS = ["Lumen", "Atlas", "Static", "Pines", "Harbor", "Sol", "Engines", "Skyline", "Orchard", "Season", "Ferry", "Tide", "Circuit", "Meadow", "Signal", "Drift"];
const TITLE_WORDS = ["Aurora", "Midnight", "Paper", "Still", "Falling", "Distant", "Golden", "Hidden", "Silent", "Electric", "Broken", "Endless", "Crystal", "Velvet", "Burning", "Frozen", "Hollow", "Wandering", "Northern", "Fading"];
const TITLE_NOUNS = ["Drift", "Satellites", "Water", "Ferry", "Skyline", "Lanterns", "Rivers", "Echoes", "Gardens", "Signals", "Mirrors", "Harbours", "Horizons", "Tides", "Embers", "Stations", "Letters", "Streets", "Clouds", "Wires"];

/**
 * Deterministic generator so two runs write the same library (`mulberry32`).
 */
function random(seed: number): () => number {
  let state = seed >>> 0;
  return () => {
    state = (state + 0x6d2b79f5) >>> 0;
    let t = state;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

export interface LargeLibraryOptions {
  songs: number;
  out: string;
  /**
   * Where the shared media and background files are written. Default is `<out>/../pool`.
   */
  pool?: string;
}

/**
 * Writes a library of `opts.songs` invented songs to `opts.out`, replacing what was there.
 */
export async function writeLargeLibrary(opts: LargeLibraryOptions): Promise<void> {
  const pool = opts.pool ?? `${opts.out.replace(/\/+$/, "")}/../pool`;
  await Deno.mkdir(pool, { recursive: true });
  const tones: string[] = [];
  for (const hz of POOL_TONES_HZ) {
    const path = `${pool}/tone-${hz}.wav`;
    if (!await Deno.stat(path).then(() => true).catch(() => false)) await Deno.writeFile(path, toneWav(hz, SONG_SECONDS));
    tones.push(path);
  }
  const backgrounds: string[] = [];
  for (let i = 0; i < POOL_BACKGROUNDS.length; i++) {
    const path = `${pool}/background-${i}.png`;
    if (!await Deno.stat(path).then(() => true).catch(() => false)) await Deno.writeFile(path, await backgroundPng(POOL_BACKGROUNDS[i]));
    backgrounds.push(path);
  }

  await Deno.remove(opts.out, { recursive: true }).catch((error) => {
    if (!(error instanceof Deno.errors.NotFound)) throw error;
  });
  await Deno.mkdir(opts.out, { recursive: true });

  const next = random(opts.songs);
  const pick = <T>(list: T[]) => list[Math.floor(next() * list.length)];
  const uids: string[] = [];
  for (let i = 0; i < opts.songs; i++) {
    const uid = `perf${String(i).padStart(6, "0")}${Math.floor(next() * 0xffffff).toString(16).padStart(6, "0")}`;
    uids.push(uid);
    const artist = `${pick(ARTIST_WORDS)} ${pick(ARTIST_NOUNS)}`;
    const title = `${pick(TITLE_WORDS)} ${pick(TITLE_NOUNS)} ${i + 1}`;
    const media = `${artist} - ${title}.wav`;
    const background = i % 3 === 2 ? null : "background.png"; // Every third song has none
    const folder = `${opts.out}/${uid}`;
    await Deno.mkdir(folder);
    await Deno.link(tones[i % tones.length], `${folder}/${media}`);
    if (background) await Deno.link(backgrounds[i % backgrounds.length], `${folder}/${background}`);
    const info = {
      uid,
      artist,
      title,
      paths: { dirname: uid, media, background, subtitles: null, storyboard: null },
      hash: "0",
      duration: SONG_SECONDS * 1000,
    };
    await Deno.writeTextFile(`${folder}/info.json`, JSON.stringify(info));
  }

  const playlists = [
    { id: "perfPlaylistA001", name: "Evening Drive", songBackground: {}, songList: uids.filter((_, i) => i % 7 === 0), lastModified: 1767225600000 },
    { id: "perfPlaylistB002", name: "Night Focus", songBackground: {}, songList: uids.filter((_, i) => i % 11 === 0), lastModified: 1767225600000 },
  ];
  await Deno.writeTextFile(`${opts.out}/playlists.json`, JSON.stringify(playlists, null, 2));
}

if (import.meta.main) {
  const args = parseArgs(Deno.args, { string: ["songs", "out", "pool"] });
  if (!args.out) throw new Error("Pass the library folder with --out DIR.");
  const songs = parseInt(args.songs ?? "500");
  if (!(songs > 0)) throw new Error("--songs must be a positive number.");
  await writeLargeLibrary({ songs, out: args.out, pool: args.pool });
  console.log(`Wrote ${songs} songs to ${args.out}`);
}
