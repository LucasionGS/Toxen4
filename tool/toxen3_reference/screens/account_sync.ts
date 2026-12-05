/**
 * Accounts and sync screens (P5). Toxen3 starts signed out with no network, so the signed-in screens store an invented
 * user in `localStorage` (what `User.getCurrentUser` reads) before the section mounts. The sync engine isn't started
 * for it, so Settings > Sync reads "Sync is off", as in Toxen4's parity run.
 */
import type { ScreenDriver, ScreenSteps } from "./driver.ts";

/**
 * Fake account of the fixture profile. The token is not a real one.
 */
const FAKE_USER = {
  id: 1,
  name: "Demo Listener",
  email: "demo@example.invalid",
  token: "parity-fixture-token",
  premium: true,
  premium_expire: null,
  storage_used: 0,
  storage_quota: 10 * 1024 * 1024 * 1024,
  roles: [],
};

/**
 * Stores the fake user and opens Settings on [tab].
 */
const settingsFor = (tab: string): ScreenSteps => async (driver: ScreenDriver) => {
  await driver.setLocalStorage("user", JSON.stringify(FAKE_USER));
  await driver.setLocalStorage("settings-tab-index", tab);
  await driver.openSection("settings");
  await driver.dismissToasts();
};

export const ACCOUNT_SYNC_SCREENS: Record<string, ScreenSteps> = {
  // The user button of the app bar, signed out
  "n-login-modal": async (driver) => {
    await driver.click(".appBar__userButton");
    await driver.settle(800);
  },
  "n-account-tab": settingsFor("Account"),
  "n-sync-tab": settingsFor("Sync"),
  // Paper Satellites and Lantern Season in both places, Glass Orchard only in the cloud. The web build shows no icon for
  // cloud-only songs, since every web song is one
  "n-music-sync-badges": async (driver) => {
    await driver.setLocalStorage("user", JSON.stringify(FAKE_USER));
    await driver.openSection("songPanel");
    await driver.toxen(({ Toxen }) => {
      const places: Record<string, { local: boolean; cloud: boolean }> = {
        pPaperSatell0002: { local: true, cloud: true },
        pGlassOrchard004: { local: false, cloud: true },
        pLanternSeason07: { local: true, cloud: true },
      };
      for (const [uid, location] of Object.entries(places)) {
        // deno-lint-ignore no-explicit-any
        const song = Toxen.songList.find((item: any) => item.uid === uid);
        song.location = location;
      }
      Toxen.songPanel.update();
    });
    await driver.settle();
  },
};
