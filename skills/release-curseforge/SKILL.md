---
name: release-curseforge
description: Release a World of Warcraft addon to CurseForge via GitHub Actions and BigWigs packager, including drafting release notes and README/CurseForge page updates for user review before publishing. Use when the user invokes /release-curseforge or asks to create a release, cut a new version, bump the version, or push a build to CurseForge.
---

# Release to CurseForge

Standard release workflow for WoW Forever addon repos (like Canteen) that ship through GitHub Actions and BigWigs' packager. Repos can either maintain a local `.github/workflows/release.yml` or call the reusable `crabbiepants/wow-forever-devkit/.github/workflows/release-curseforge.yml@main` workflow.

## Before you tag

1. Check the repo's own `docs/releasing.md` (if it has one), `docs/next.md` (any untested live-game items), and `.github/workflows/release.yml` for project-specific rules.
2. Confirm the last release was approved on CurseForge, if known.
3. Check the diff since the last tag (`git log --oneline <last-tag>..HEAD`) so the release notes cover every player-facing change.
4. Confirm the `CF_API_KEY` secret exists in the GitHub repo (`gh secret list`). Never print, commit, or paste the token value anywhere. (Without `CF_API_KEY`, BigWigs' packager can skip uploading while still appearing to succeed unless the workflow explicitly checks for it.)
5. Check `.toc` metadata: `## Version` and `## X-Curse-Project-ID` must be set.
6. If any visible UI changed since the last screenshots, run the `update-pictures` skill before releasing.

## Step 1: Draft and review release notes and page updates (approval gate)

Before bumping, tagging, or changing anything on CurseForge, check the current copy and present drafts to the user for review:

1. Read `README.md`, `docs/curseforge-page.md` (if present), and the live CurseForge description page so manual edits made on CurseForge are not clobbered.
2. Look at `README.md` and the CurseForge description holistically so they cover all notable features and changes without repeating the same points awkwardly.
3. Present all three items clearly to the user for review:
   - **Release notes** (plain, short, player-facing bullets, no em dashes) that will go into `CHANGELOG.md`, the packaged release file uploaded by BigWigs, and the release file's notes on the CurseForge page.
   - **Proposed `README.md` updates** (or explicitly confirm none are needed).
   - **Proposed CurseForge description page updates** (`docs/curseforge-page.md` and the live CF description, plus any screenshot updates if UI changed, or explicitly confirm none are needed).
4. **Wait for the user's approval** (or edits) before committing, tagging, or updating CurseForge.

## Step 2: Release steps

1. **Apply the approved updates:** bump `## Version` in `<AddonName>.toc` (for example, `1.2` -> `1.3`), update `CHANGELOG.md` with only the newest version under `## <version>`, apply any approved `README.md` and `docs/curseforge-page.md` edits, and update repo status docs (such as `docs/next.md`).
2. **Run the full test suite:** run `luac -p` syntax checks, the repo's standalone Lua regression tests, and the pinned `wow-ui-sim` smoke tests (report explicitly if Docker isn't available; for `OneMoreQuest`, run its AddonSim suite per the named exception). Stop if anything fails.
3. **Verify live AddOns sync:** if `_forever_/Interface/AddOns/<AddonName>` is linked to the repo, it is already up to date; if unlinked, sync only the distributable files so the local game matches the released `.toc` version. Tell the user a full game restart is needed because `.toc` changed.
4. **Optional dry-run:** if the repo's `release.yml` supports `workflow_dispatch`, you can practice the packaging checks without uploading via `gh workflow run release.yml`.
5. **Commit and push `main`** (straight-line history, no force push, never `--no-verify`).
6. **Tag and push `v<version>`** (for example, `git tag v1.3 && git push origin main v1.3`) so GitHub Actions and BigWigs' packager build the release zip and upload it with its changelog to CurseForge.
7. **Watch the GitHub Actions run** (`gh run watch <id> --exit-status`).
8. **Verify the upload log** (`gh run view <id> --log`): confirm the zip contains only distributable addon files (matching `.pkgmeta` / `AGENTS.md`) and the packager printed `Success!` for the CurseForge upload.

### What stops a bad release & recovery

A good release workflow blocks upload if:
- The tag doesn't match `## Version` in `<AddonName>.toc`.
- `CHANGELOG.md` has no notes for that version.
- `CF_API_KEY` is missing.
- Any test or syntax check fails.
- The built zip contains anything beyond the distributable addon files.

If the workflow failed **before uploading**, fix the issue, push to `main`, delete the tag locally and on GitHub, and push the tag again. If a file **did reach CurseForge**, never reuse or move that tag—cut a new version number instead.

## Step 3: After upload and CurseForge approval

CurseForge's API uploads only the zip and file changelog; description text and gallery screenshots must be updated in the browser on the CurseForge author site (skip unofficial tools that copy browser cookies/logins):

- Check the uploaded **release file on CurseForge** and verify its release notes/changelog rendered cleanly on the CF file page (update them directly on the CF file page if needed).
- Wait until the uploaded version is approved and downloadable before publishing new description text or screenshots for it.
- Check the live **CurseForge description page** first so manual edits on CF aren't overwritten, apply the approved updates from `docs/curseforge-page.md` (and gallery screenshots per `update-pictures`), then reload the page to confirm (CF can briefly show cached text).
- On the author site's **Source** tab, ensure it points to the GitHub repo URL.
- Update `docs/next.md` with the approved status and commit/push when asked.

## Rules

- Always present proposed release notes, `README.md` updates, and CurseForge page updates to the user for review before tagging or editing live pages.
- Do not push a `v*` tag unless the user asks for a release.
- Never force push or move a tag once a file has reached CurseForge; use a new version number instead.
- Do not add alpha/beta tag workflows unless the user asks for them.
- If a repo doesn't have `.github/workflows/release.yml` or `.pkgmeta` yet, report what's missing instead of guessing.
