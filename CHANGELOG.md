# Changelog

## 0.2.0 - not released yet

New

- One switch gives every SVG in your home folder an icon you can see. New files get theirs by themselves.
- Press Space on an SVG in Finder to see it on a background that fits. You turn this on in Settings.
- Updates install by themselves, and SVGlance can be installed with Homebrew.
- Signed and checked by Apple, so macOS no longer warns you.
- A new icon, and a new look for the whole app.
- Finder icons that fit the drawing: light drawings on a dark tile, dark drawings on a light one.
- A new viewer with zoom, drag, trackpad gestures, keyboard shortcuts and menus. It follows the file when you save it in
  your editor, and you can drop files on it.
- Copy as PNG, copy the SVG code, and choose the size when you export.
- Leave folders out, take the icons away again, and hide the menu bar icon.

Better

- Icons are made about 25 times faster and take a tenth of the space. Files that already have the right icon are skipped.
- A broken or harmful file can no longer stop the app. Icons are drawn by a separate helper in a sandbox.
- Files up to 50 MB open in the viewer, and large files no longer freeze the app.
- SVGlance no longer makes itself the app for SVG files on its own. You choose, in Settings.
- Giving a file an icon no longer changes its modified date.
- Icons you picked yourself are left alone, and iCloud files are not downloaded.
- Files with a mistake say which line it is on, and keep the normal icon.
- Drawings are shown exactly as they are. Earlier versions could stretch or move some of them.

After updating from 0.1, choose Turn On once. The old list of folders is not used anymore.

## 0.1.5 - 2026-06-23

- Simplified the menu bar popover around approving folders and setting SVGlance as the SVG viewer.
- Added visible indexing progress and clearer finished/empty/limited scan messages.
- Updated approved-folder scans to process top-level SVG files first before best-effort subfolder indexing.
- Limited watcher refreshes to the changed folder and refreshed Finder after custom icon updates.
- Made the popover close when clicking outside the app or pressing Escape.
- Redesigned the direct SVG viewer with a full-size titlebar, collapsible material sidebar, floating SF Symbol controls, and transparent PNG export without preview-only chrome.

## 0.1.4 - 2026-06-19

- Added a lightweight GitHub Releases update checker in the menu bar app.
- Added a daily background update check that prompts users when a newer DMG is available.
- Added Vercel Analytics hooks and a `/download` handoff page to track download intent.
- Made the website beta status more visible.

## 0.1.3 - 2026-06-19

- Added a menu-bar "Share Feedback" shortcut that opens the website feedback form.
- Updated the landing page layout, comparison demo, beta copy, and feedback form.
- Prepared the DMG packaging flow for a styled installer background.

## 0.1.2 - 2026-06-17

- Clarified the large-folder scan cap message.

## 0.1.1 - 2026-06-17

- Moved approved-folder SVG scanning and Finder icon generation off the main app thread.
- Added scan cancellation, throttling, and batch limits so large folders do not freeze SVGlance.
- Reduced generated Finder icon size for faster icon updates.
- Polished landing page background, app icon contrast, social links, and before/after comparison.

## 0.1.0 - 2026-06-17

- Initial public release preparation.
- Added SVG viewer with checkerboard background, scaling, zoom, rotation, reset, and transparent PNG export.
- Added Finder icon treatment for SVG files in approved folders.
- Added approved folder onboarding, folder watching, folder management, and reset controls.
- Added Quick Look preview and thumbnail extensions for SVG content types.
- Added app icon, MIT license, privacy documentation, and release scripts.
