---
name: update-pictures
description: Compares an addon's screenshots in the README and on CurseForge with how it looks in the game now, and replaces outdated ones. Use after changing a window, tooltip, banner, overlay, or glow, before a release, or when the user says "update the pictures", "update the screenshots", or asks if they're up to date.
---

# Update the pictures

Read the `see-game` skill first and follow its capture commands, OS troubleshooting, visual checklist, and read-only rules (only look; never click or type in the game).

Before starting, check the repository for its local screenshot list and framing notes (such as `docs/screenshots.md`, `docs/curseforge-page.md`, or image links in `README.md`), including any composite images or local mirror folders (for example, an optional OneDrive folder—skip it if not present on this machine).

## 1. Find what's out of date

For each screenshot in the repo (typically under `images/`), check what UI code changed since it was last saved:

```sh
git log -1 --format=%h -- images/<file>.png
git diff <that commit> -- '*.lua' '*.xml'
```

Read the changes and list only the pictures they visibly affect. Internal calculations or non-visible changes don't count. If nothing visible changed, say so and stop.

## 2. Take new ones

1. Confirm the live game has the current addon code (already live if linked; otherwise install/sync first), and ask the user to `/reload` (or restart for `.toc` or image/texture changes).
2. Tell the user what to open for the first picture, and wait for them to say it's ready. Go one at a time in the repo's shot-list order.
3. Capture the whole window using the `see-game` skill, find the addon UI in it, and crop the picture out of that same file (its screen position can move between shots). Match the old picture's framing—and its size if UI scale hasn't changed. For tooltips, pass `--wait 5` (macOS) or `-Wait 5` (Windows).
4. Inspect the crop. Retake it if an edge is cut off or if chat, player names, or unrelated UI leaked in.

## 3. Compare

Open the old and new pictures and compare by eye. Different items, counts, and background scenery don't matter—don't do pixel diffs. Check for changed text, buttons, layout, and colors, and verify visual polish:

- Elements line up cleanly across rows and columns.
- Reasonable padding between text and button, dropdown, input, and panel borders.
- Nothing is cut off, clipped, or overlapping (including across different class/race layouts).
- Sections and controls follow a clear, logical flow and match WoW Forever's native look.

- **Looks the same:** keep the old one.
- **Looks different:** show the user both, and say what changed in one line.
- **Looks wrong:** it's a bug in the addon. Report it, and don't save the picture.

## 4. Replace

Once the user approves, copy the new images into the repo's image folder (and any optional local mirror listed in the repo's screenshot doc, plus any composite images that depend on them). Check that `README.md` and `docs/curseforge-page.md` descriptions still match. Commit only when asked.

CurseForge is public, so ask before changing it, and wait until the version shown in the pictures is live for players to download. In the browser on CurseForge, replace each picture in the gallery while keeping its title, caption, and star. If the description embeds gallery images by link, point those links at the new images before deleting the old ones, then reload and verify the page.

Finish by saying which pictures changed, which didn't, and which still need taking.
