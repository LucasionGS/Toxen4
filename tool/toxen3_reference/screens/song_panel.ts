/**
 * Song panel screens (P13).
 */
import type { ScreenSteps } from "./driver.ts";

export const SONG_PANEL_SCREENS: Record<string, ScreenSteps> = {
  "d-music": async (driver) => {
    await driver.openSection("songPanel");
  },
  // Queue: Paper Satellites, then Lantern Season (`PlayQueue.addToQueue`). Selected: Glass Orchard (Ctrl+click)
  "d-music-queue": async (driver) => {
    await driver.openSection("songPanel");
    await driver.toxen(({ Toxen }) => {
      for (const uid of ["pPaperSatell0002", "pLanternSeason07"]) {
        // deno-lint-ignore no-explicit-any
        const song = Toxen.songList.find((item: any) => item.uid === uid);
        if (!Toxen.songQueue.includes(song)) Toxen.songQueue.push(song);
        song.inQueue = true;
      }
      Toxen.songQueuePanel?.update();
      Toxen.songPanel.update();
    });
    await driver.settle();
    await driver.toxen(({ Toxen }) => {
      // deno-lint-ignore no-explicit-any
      Toxen.songList.find((item: any) => item.uid === "pGlassOrchard004").select(true);
    });
    await driver.settle();
  },
  // Scrolled 60 px, so the rows curve at both ends
  "d-music-wheel": async (driver) => {
    await driver.openSection("songPanel");
    await driver.scrollPanel(60);
  },
  // Right click on the Glass Orchard row
  "x-song-menu": async (driver) => {
    await driver.openSection("songPanel");
    await driver.click(".song-element", { text: "Glass Orchard", right: true });
  },
};
