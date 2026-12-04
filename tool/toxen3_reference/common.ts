/**
 * Helpers shared by the Toxen3 reference scripts.
 */

const BROWSER_PATHS = ["/usr/bin/chromium", "/usr/bin/google-chrome", "/usr/bin/google-chrome-stable"];

/**
 * Returns the first browser binary that exists, preferring the `CHROME` environment variable.
 */
export async function findBrowser(): Promise<string> {
  const candidates = [Deno.env.get("CHROME"), ...BROWSER_PATHS].filter((path): path is string => !!path);
  for (const path of candidates) {
    if (await Deno.stat(path).then(() => true).catch(() => false)) return path;
  }
  throw new Error(`No Chromium or Chrome found. Set CHROME to the browser binary (tried ${candidates.join(", ")}).`);
}

/**
 * Resolves a path relative to the Toxen4 repository root, whatever the current directory is.
 */
export function repoPath(...parts: string[]): string {
  const root = new URL("../../", import.meta.url).pathname;
  return root + parts.join("/");
}

/**
 * Returns the path of the Toxen3 checkout, from `TOXEN3` or the default location next to this repository.
 */
export function toxen3Path(): string {
  return Deno.env.get("TOXEN3") ?? new URL("../../../Toxen3", import.meta.url).pathname.replace(/\/$/, "");
}

/**
 * Encodes bytes as base64 without building one giant argument list.
 */
export function toBase64(bytes: Uint8Array): string {
  let binary = "";
  for (let i = 0; i < bytes.length; i += 0x8000) {
    binary += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  }
  return btoa(binary);
}
