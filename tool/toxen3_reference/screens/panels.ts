/**
 * Playlist, effects, controls and toast screens (P14). The fixture playlists are "Evening Drive" and "Night Focus".
 */
import type { ScreenSteps } from "./driver.ts";

export const PANELS_SCREENS: Record<string, ScreenSteps> = {
  // "Evening Drive" is the current playlist
  "d-playlist": async (driver) => {
    await driver.addPlaylists("Evening Drive");
    await driver.openSection("playlist");
  },
  "d-effects": async (driver) => {
    await driver.openSection("effects");
  },
  // Right click on the "Evening Drive" card
  "x-playlist-options": async (driver) => {
    await driver.addPlaylists("Evening Drive");
    await driver.openSection("playlist");
    await driver.click(".playlist-item", { text: "Evening Drive", right: true });
  },
  // Three toasts that stay open: info, warning, error (newest at the bottom)
  "x-toast": async (driver) => {
    await driver.closePanel();
    await driver.toxen(({ Toxen }) => {
      Toxen.log("Library reloaded: 8 tracks.");
      Toxen.warn("Paper Satellites has no background image.");
      Toxen.error("Unable to read lyrics.tst: the file is empty.");
    });
    await driver.settle(1000);
  },
  // Playlist options of "Night Focus", then Delete: the confirm dialog
  "x-confirm": async (driver) => {
    await driver.addPlaylists("Evening Drive");
    await driver.openSection("playlist");
    await driver.click(".playlist-item", { text: "Night Focus", right: true });
    await driver.click(".mantine-Modal-content button", { text: "Delete" });
    await driver.settle(600);
  },
};
