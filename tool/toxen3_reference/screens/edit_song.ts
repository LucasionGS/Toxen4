/**
 * Edit song and theme editor screens (P16).
 */
import type { ScreenSteps } from "./driver.ts";

export const EDIT_SONG_SCREENS: Record<string, ScreenSteps> = {
  // `Toxen.editSong` on the playing song, as its context menu's "Edit info" does
  "d-edit-song": async (driver) => {
    await driver.toxen(({ Toxen }) => {
      // deno-lint-ignore no-explicit-any
      Toxen.editSong(Toxen.songList.find((item: any) => item.uid === "pAuroraDrift0001"));
    });
    await driver.settle();
  },
  // Settings > Visuals > Edit Theme with the default theme. The web build can't list theme folders and shows two
  // "Desktop Only" toasts, which the desktop app doesn't
  "l-theme-editor": async (driver) => {
    await driver.toxen(async ({ Toxen }) => {
      Toxen.setMode("ThemeEditor");
      await Toxen.sidePanel.show(true);
    });
    await driver.settle();
    await driver.dismissToasts();
  },
};
