/**
 * The invented song library both sides of the parity screenshots use: tones, solid and gradient backgrounds, a TST
 * subtitle file, a storyboard and two playlists. Nothing here comes from a real library.
 *
 * The files are written in Toxen3's desktop layout (one folder per song, named after its uid, with `info.json`, and
 * `playlists.json` at the root), which Toxen4's `LocalSongStorage` reads as is and `capture_screens.ts` copies into
 * Toxen3's device storage. Every byte is generated from the definitions below, so two runs write identical files.
 *
 * Usage: `deno run -A --config tool/toxen3_reference/deno.json tool/toxen3_reference/fixture_library.ts [--out DIR]`
 * Default output: `build/parity_screens/fixtures/library`.
 */
import { parseArgs } from "@std/cli/parse-args";
import { repoPath } from "./common.ts";

/**
 * Where the pristine library is written. Runs copy it instead of using it, so a run that repairs `info.json` can't
 * change the next one.
 */
export const FIXTURE_LIBRARY_DIR = repoPath("build/parity_screens/fixtures/library");

/**
 * Sample rate of the generated tones. Unit is in Hz. Low on purpose: the captures are silent, and it keeps the files
 * small.
 */
const SAMPLE_RATE = 8000;

/**
 * Background images are this size. Both apps scale them to cover.
 */
const IMAGE_WIDTH = 1280;
const IMAGE_HEIGHT = 720;

export interface FixtureBackground {
  file: string;
  /**
   * One colour for a solid fill, two or three for a diagonal gradient from the top-left corner.
   */
  colors: string[];
}

export interface FixtureSong {
  uid: string;
  artist?: string;
  title: string;
  /**
   * Unit is in seconds.
   */
  duration: number;
  /**
   * Frequency of the tone. Unit is in Hz.
   */
  toneHz: number;
  background?: FixtureBackground;
  subtitles?: { file: string; text: string };
  storyboard?: { file: string; text: string };
  /**
   * Extra `info.json` fields (song-level visual settings).
   */
  info?: Record<string, unknown>;
}

export interface FixturePlaylist {
  id: string;
  name: string;
  songList: string[];
}

/**
 * Where most screens start playback. Unit is in seconds (`01:21`, as in `preview1.png`).
 */
export const DEFAULT_POSITION = 81;

/**
 * A TST file with file-wide options, a per-cue style and a style event, around [DEFAULT_POSITION].
 */
const NEON_TIDEPOOL_TST = `@fontSize = 30
@outlineColor = #1fa2a6

00:01:10,000 | 00:01:17,000
Lanterns drift across the harbour

00:01:17,000 | 00:01:26,000
@bold
@color = #ffd166
Waves fold into neon light
and carry us home

@reset
@italic
@verticalPosition = 30

00:01:26,000 | 00:01:34,000
Hold the tide a little longer
`;

/**
 * A storyboard with a text, a pulse and a corner pulse running at [DEFAULT_POSITION].
 */
const GLASS_ORCHARD_TSB = `bpm: 120
bpmOffset: 0
version: 1
author: Parity fixtures
storyboard:
  - start: 60
    end: 120
    component: text
    data:
      text: Glass Orchard
      fontSize: 72
      font: Arial
      color: [255, 255, 255, 255]
      y: 160
  - start: 60
    end: 120
    component: pulse
    data:
      color: [255, 120, 200, 255]
      intensity: 0.6
      beatScale: "1/1"
  - start: 60
    end: 120
    component: cornerPulseSingle
    data:
      color: [80, 200, 255, 255]
      intensity: 0.8
      pos_topLeft: true
      pos_bottomRight: true
`;

/**
 * The songs, in no particular order (both apps sort them by artist).
 */
export const FIXTURE_SONGS: FixtureSong[] = [
  {
    uid: "pAuroraDrift0001",
    artist: "Nova Lumen",
    title: "Aurora Drift",
    duration: 222,
    toneHz: 220,
    background: { file: "aurora.png", colors: ["#2b1055", "#7597de", "#1fa2a6"] },
  },
  {
    uid: "pPaperSatell0002",
    artist: "Kite Harbor",
    title: "Paper Satellites",
    duration: 187,
    toneHz: 247,
    background: { file: "satellites.png", colors: ["#33415c"] },
  },
  {
    uid: "pNeonTidepool003",
    artist: "The Quiet Engines",
    title: "Neon Tidepool",
    duration: 165,
    toneHz: 262,
    background: { file: "tidepool.png", colors: ["#0f2027", "#2c5364"] },
    subtitles: { file: "lyrics.tst", text: NEON_TIDEPOOL_TST },
  },
  {
    uid: "pGlassOrchard004",
    artist: "Mira Sol",
    title: "Glass Orchard",
    duration: 201,
    toneHz: 294,
    background: { file: "orchard.png", colors: ["#42275a", "#734b6d"] },
    storyboard: { file: "storyboard.tsb", text: GLASS_ORCHARD_TSB },
  },
  {
    uid: "pMidnightFerry05",
    artist: "Echo Atlas",
    title: "Midnight Ferry",
    duration: 176,
    toneHz: 330,
  },
  {
    uid: "pCopperSkyline06",
    artist: "Velvet Static",
    title: "Copper Skyline",
    duration: 154,
    toneHz: 349,
    background: { file: "skyline.png", colors: ["#b24592", "#f15f79"] },
    info: {
      floatingTitle: true,
      floatingTitlePosition: "center",
      floatingTitleOverrideVisualizer: true,
      floatingTitleUnderline: true,
    },
  },
  {
    uid: "pLanternSeason07",
    artist: "Hollow Pines",
    title: "Lantern Season",
    duration: 233,
    toneHz: 392,
    background: { file: "lantern.png", colors: ["#5a3d2b"] },
  },
  {
    uid: "pStillWater00008",
    title: "Still Water",
    duration: 128,
    toneHz: 440,
    background: { file: "still.png", colors: ["#134e5e", "#71b280"] },
  },
];

export const FIXTURE_PLAYLISTS: FixturePlaylist[] = [
  { id: "pPlaylistEvening", name: "Evening Drive", songList: ["pAuroraDrift0001", "pPaperSatell0002", "pNeonTidepool003", "pCopperSkyline06"] },
  { id: "pPlaylistFocus01", name: "Night Focus", songList: ["pGlassOrchard004", "pMidnightFerry05", "pLanternSeason07"] },
];

/**
 * The song every screen plays unless it names another.
 */
export const DEFAULT_SONG = FIXTURE_SONGS[0].uid;

/**
 * Fixed `lastModified` of the playlists, so `playlists.json` is the same every run. Unix ms.
 */
const PLAYLIST_MODIFIED = 1767225600000;

//#region Files

/**
 * The media file name of a song.
 */
export function mediaFile(song: FixtureSong): string {
  return `${song.artist ? `${song.artist} - ` : ""}${song.title}.wav`;
}

/**
 * The song's `info.json` as Toxen3 writes it: compact, only the set keys.
 */
export function songInfo(song: FixtureSong): Record<string, unknown> {
  const info: Record<string, unknown> = { uid: song.uid };
  if (song.artist) info.artist = song.artist;
  info.title = song.title;
  info.paths = {
    dirname: song.uid,
    media: mediaFile(song),
    background: song.background?.file ?? null,
    subtitles: song.subtitles?.file ?? null,
    storyboard: song.storyboard?.file ?? null,
  };
  Object.assign(info, song.info ?? {});
  info.hash = "0";
  info.duration = song.duration * 1000;
  return info;
}

/**
 * `playlists.json` in Toxen3's desktop format.
 */
export function playlistsJson(): string {
  const playlists = FIXTURE_PLAYLISTS.map((playlist) => ({
    id: playlist.id,
    name: playlist.name,
    songBackground: {},
    songList: playlist.songList,
    lastModified: PLAYLIST_MODIFIED,
  }));
  return JSON.stringify(playlists, null, 2);
}

/**
 * Every file of a song: path relative to its folder, and the bytes.
 */
export async function songFiles(song: FixtureSong): Promise<Map<string, Uint8Array>> {
  const encoder = new TextEncoder();
  const files = new Map<string, Uint8Array>();
  files.set("info.json", encoder.encode(JSON.stringify(songInfo(song))));
  files.set(mediaFile(song), toneWav(song.toneHz, song.duration));
  if (song.background) files.set(song.background.file, await backgroundPng(song.background.colors));
  if (song.subtitles) files.set(song.subtitles.file, encoder.encode(song.subtitles.text));
  if (song.storyboard) files.set(song.storyboard.file, encoder.encode(song.storyboard.text));
  return files;
}

/**
 * Writes the whole library to [dir], replacing what was there.
 */
export async function writeFixtureLibrary(dir: string = FIXTURE_LIBRARY_DIR): Promise<void> {
  await Deno.remove(dir, { recursive: true }).catch((error) => {
    if (!(error instanceof Deno.errors.NotFound)) throw error;
  });
  for (const song of FIXTURE_SONGS) {
    const folder = `${dir}/${song.uid}`;
    await Deno.mkdir(folder, { recursive: true });
    for (const [name, bytes] of await songFiles(song)) {
      await Deno.writeFile(`${folder}/${name}`, bytes);
    }
  }
  await Deno.writeTextFile(`${dir}/playlists.json`, playlistsJson());
}

//#endregion

//#region WAV

/**
 * A mono 16-bit PCM WAV of a quiet sine at [hz] with its octave, [seconds] long.
 */
export function toneWav(hz: number, seconds: number): Uint8Array {
  const samples = SAMPLE_RATE * seconds;
  const bytes = new Uint8Array(44 + samples * 2);
  const view = new DataView(bytes.buffer);
  const ascii = (offset: number, text: string) => {
    for (let i = 0; i < text.length; i++) bytes[offset + i] = text.charCodeAt(i);
  };
  ascii(0, "RIFF");
  view.setUint32(4, 36 + samples * 2, true);
  ascii(8, "WAVE");
  ascii(12, "fmt ");
  view.setUint32(16, 16, true);
  view.setUint16(20, 1, true); // PCM
  view.setUint16(22, 1, true); // Mono
  view.setUint32(24, SAMPLE_RATE, true);
  view.setUint32(28, SAMPLE_RATE * 2, true);
  view.setUint16(32, 2, true);
  view.setUint16(34, 16, true);
  ascii(36, "data");
  view.setUint32(40, samples * 2, true);
  const step = (2 * Math.PI * hz) / SAMPLE_RATE;
  for (let i = 0; i < samples; i++) {
    const value = 0.25 * Math.sin(step * i) + 0.1 * Math.sin(2 * step * i);
    view.setInt16(44 + i * 2, Math.round(value * 32767), true);
  }
  return bytes;
}

//#endregion

//#region PNG

/**
 * A [IMAGE_WIDTH]x[IMAGE_HEIGHT] RGB PNG: one colour, or a diagonal gradient through two or three colours.
 */
export async function backgroundPng(colors: string[]): Promise<Uint8Array> {
  const stops = colors.map(parseHex);
  const rowBytes = 1 + IMAGE_WIDTH * 3;
  const raw = new Uint8Array(rowBytes * IMAGE_HEIGHT);
  const span = IMAGE_WIDTH + IMAGE_HEIGHT - 2;
  for (let y = 0; y < IMAGE_HEIGHT; y++) {
    const row = y * rowBytes;
    raw[row] = 0; // Filter: none
    for (let x = 0; x < IMAGE_WIDTH; x++) {
      const [r, g, b] = sampleGradient(stops, stops.length === 1 ? 0 : (x + y) / span);
      const offset = row + 1 + x * 3;
      raw[offset] = r;
      raw[offset + 1] = g;
      raw[offset + 2] = b;
    }
  }

  const header = new Uint8Array(13);
  const view = new DataView(header.buffer);
  view.setUint32(0, IMAGE_WIDTH);
  view.setUint32(4, IMAGE_HEIGHT);
  header[8] = 8; // Bit depth
  header[9] = 2; // Colour type: RGB
  const compressed = await zlib(raw);
  return concat([
    new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    pngChunk("IHDR", header),
    pngChunk("IDAT", compressed),
    pngChunk("IEND", new Uint8Array(0)),
  ]);
}

function parseHex(hex: string): [number, number, number] {
  const value = parseInt(hex.slice(1), 16);
  return [(value >> 16) & 0xff, (value >> 8) & 0xff, value & 0xff];
}

function sampleGradient(stops: [number, number, number][], t: number): [number, number, number] {
  if (stops.length === 1) return stops[0];
  const scaled = t * (stops.length - 1);
  const index = Math.min(Math.floor(scaled), stops.length - 2);
  const local = scaled - index;
  const a = stops[index];
  const b = stops[index + 1];
  return [0, 1, 2].map((channel) => Math.round(a[channel] + (b[channel] - a[channel]) * local)) as [number, number, number];
}

async function zlib(bytes: Uint8Array<ArrayBuffer>): Promise<Uint8Array> {
  const stream = new Blob([bytes]).stream().pipeThrough(new CompressionStream("deflate"));
  return new Uint8Array(await new Response(stream).arrayBuffer());
}

function pngChunk(type: string, data: Uint8Array): Uint8Array {
  const chunk = new Uint8Array(12 + data.length);
  const view = new DataView(chunk.buffer);
  view.setUint32(0, data.length);
  for (let i = 0; i < 4; i++) chunk[4 + i] = type.charCodeAt(i);
  chunk.set(data, 8);
  view.setUint32(8 + data.length, crc32(chunk.subarray(4, 8 + data.length)));
  return chunk;
}

const CRC_TABLE = (() => {
  const table = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    table[n] = c >>> 0;
  }
  return table;
})();

function crc32(bytes: Uint8Array): number {
  let crc = 0xffffffff;
  for (const byte of bytes) crc = CRC_TABLE[(crc ^ byte) & 0xff] ^ (crc >>> 8);
  return (crc ^ 0xffffffff) >>> 0;
}

function concat(parts: Uint8Array[]): Uint8Array {
  const out = new Uint8Array(parts.reduce((sum, part) => sum + part.length, 0));
  let offset = 0;
  for (const part of parts) {
    out.set(part, offset);
    offset += part.length;
  }
  return out;
}

//#endregion

if (import.meta.main) {
  const args = parseArgs(Deno.args, { string: ["out"] });
  const out = args.out ?? FIXTURE_LIBRARY_DIR;
  await writeFixtureLibrary(out);
  console.log(`Wrote ${FIXTURE_SONGS.length} songs and ${FIXTURE_PLAYLISTS.length} playlists to ${out}`);
}
