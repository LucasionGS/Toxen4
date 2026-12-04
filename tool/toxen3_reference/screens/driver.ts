/**
 * What a Toxen3 screen's steps can drive. `capture_screens.ts` implements it; `screens/<area>.ts` files use it.
 *
 * A screen starts from a fresh profile with the fixture library on the device, the screen's `settings` from
 * `tool/fixtures/parity_screens.json` in `localStorage`, Toxen3 started up, and its startup state (the Music panel open
 * on the web build) left as is, and the spec's song playing with its position frozen. A simulated pointer keeps the UI
 * active unless the steps call `goIdle`. The steps then put the app into the screen's state. After the steps, the
 * capture waits for images and fonts and takes the screenshot with time-based CSS animations stopped.
 */
import type { Page } from "playwright-core";

/**
 * Toxen3's own classes, exposed on `globalThis.__toxen3` by `capture_screens.ts` (found in the minified bundle by the
 * code that uses them, nothing else is changed).
 */
export interface Toxen3Globals {
  // deno-lint-ignore no-explicit-any
  Toxen: any;
  // deno-lint-ignore no-explicit-any
  Settings: any;
  // deno-lint-ignore no-explicit-any
  Playlist: any;
}

/**
 * One entry of `tool/fixtures/parity_screens.json`.
 */
export interface ScreenSpec {
  id: string;
  title: string;
  design: string;
  size: [number, number];
  owner: string;
  mobile?: boolean;
  /**
   * Settings both apps start the screen with. Toxen3 reads them from `localStorage` at startup, Toxen4's runner sets
   * them before the screen's setup.
   */
  settings?: Record<string, unknown>;
  /**
   * The fixture song playing, and where. `position` unit is in seconds. Absent = nothing plays.
   */
  play?: { uid: string; position: number };
}

export interface ScreenDriver {
  readonly page: Page;
  readonly spec: ScreenSpec;

  /**
   * Runs [fn] in the page with Toxen3's globals and returns its result. [fn] is sent as source, so it can only use
   * its arguments.
   */
  toxen<R, A = undefined>(fn: (globals: Toxen3Globals, arg: A) => R | Promise<R>, arg?: A): Promise<R>;

  /**
   * Plays the fixture song [uid] and seeks to [position] (seconds). The position is frozen when the screenshot is
   * taken.
   */
  play(uid: string, position: number): Promise<void>;

  /**
   * Opens the sidepanel on the section [id] (`songPanel`, `playlist`, `effects`, `importSong`, `settings`, `stats`,
   * `changelogs`, `subtitleEditor`, `editSong`, `themeEditor`).
   */
  openSection(id: string): Promise<void>;

  /**
   * Closes the sidepanel.
   */
  closePanel(): Promise<void>;

  /**
   * Clicks the first element matching [selector] (whose text contains [options.text], when given) by dispatching the
   * event, so the real pointer doesn't move and nothing ends up hovered. `right` sends `contextmenu` instead.
   * @throws When no element matches.
   */
  click(selector: string, options?: { text?: string; right?: boolean }): Promise<void>;

  /**
   * Closes every toast, such as the "Desktop Only" errors the web build shows where the desktop app would act.
   */
  dismissToasts(): Promise<void>;

  /**
   * Scrolls the Music section's list by [pixels].
   * @throws When the Music section isn't open or its list doesn't scroll.
   */
  scrollPanel(pixels: number): Promise<void>;

  /**
   * Sets a `localStorage` key (tab memory and the like), read when the component mounts.
   */
  setLocalStorage(key: string, value: string): Promise<void>;

  /**
   * Adds the fixture playlists to Toxen3 (the signed-out web build has none) and makes [active] the current one.
   */
  addPlaylists(active?: string): Promise<void>;

  /**
   * Waits for [ms] of real time, for React updates and transitions to finish. Default is 600.
   */
  settle(ms?: number): Promise<void>;

  /**
   * Stops the simulated pointer movement and waits until Toxen3's own 3 s timer marks the UI idle (`body.inactive`).
   */
  goIdle(): Promise<void>;
}

/**
 * The steps of one screen. Runs after startup; must leave the app in the screen's state.
 */
export type ScreenSteps = (driver: ScreenDriver) => Promise<void>;
