# Tests and Releases on GitHub: Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** A push to `main` is tested; a push to `release/x.x.x` is tested, described, packaged, released and put on the website.

**Architecture:** One reusable workflow runs the tests. The release workflow calls it, then uses small scripts that also run on a Mac by hand: one packages the DMG, one edits `CHANGELOG.md`. The website finds the latest DMG by itself when it is built.

**Tech Stack:** GitHub Actions, Xcode 27.3, bash 3.2, Python 3 (standard library only), Claude Code in print mode, Next.js 16.5 on Netlify.

**Spec:** [2027-01-01-continuous-release-design.md](../specs/2027-01-01-continuous-release-design.md)

## Global Constraints

- Runner `xcode-27`, with `DEVELOPER_DIR=/Applications/Xcode_27.3.app/Contents/Developer`.
- The DMG is always named `PlumaPlot.dmg`, its tag `v<x.y.z>`. The website relies on both.
- Secrets: `ANTHROPIC_API_KEY`, `NETLIFY_BUILD_HOOK`, `CERTIFICATE`, `CERTIFICATE_PASSWORD`, `NOTARY_KEY`, `NOTARY_KEY_ID`, `NOTARY_ISSUER_ID`. Only the step that needs one gets it.
- Text from branch names, commits and the agent reaches shell code only through environment variables or files.
- No new dependencies in the app or the website.

## Review Focus

- A release that is retried after its changelog was committed: one section for the version, not two (Task 1).
- The release branch gets a new commit while the release runs: the DMG must match the tagged code (Task 3).
- The last release's tag isn't in `main`'s history, after a squash merge: the changelog still starts there (Task 3).
- GitHub answers with an error or an unknown redirect: the website build fails, and doesn't hide the button (Task 4).
- Claude answers with an error or nothing: no release (Task 3).

---

### Task 1: Changelog file

**Files:** Create `scripts/changelog.py`, `scripts/test_changelog.py`

**Produces:** `python3 scripts/changelog.py CHANGELOG.md 1.2.0 2027-01-01 notes.md`, and
`with_section(changelog: str, version: str, date: str, notes: str) -> str`

- [x] Write tests: a new file gets the title `# Changelog` and `## 1.2.0 (2027-01-01)`; a new version goes above older ones; the same version again replaces its section and leaves the others; `1.2.0` doesn't match `11.2.0` or `1.2.01`; empty notes raise `ValueError`.
- [x] Run `python3 -m unittest discover -s scripts`: fails, no module.
- [x] Write the script. Run again: passes.

### Task 2: DMG

**Files:** Create `scripts/build-dmg.sh`, `.gitignore` (`.DS_Store`, `build/`)

**Produces:** `scripts/build-dmg.sh <version> <build number>` makes `build/PlumaPlot.dmg`

- [x] Release build for `generic/platform=macOS`, signed with a Developer ID and notarized if `SIGNING_TEAM` is set, ad hoc otherwise, without the debugging entitlement (`CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO`), with `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` from the arguments.
- [x] The script checks its result by opening the DMG: version, both architectures, valid signature, sandbox on, link to Applications, license.
- [x] Run `scripts/build-dmg.sh 9.8.7 42`: ends with the path of the DMG. Run with `1.2` and with nothing: refused.

### Task 3: Workflows

**Files:** Create `.github/workflows/tests.yml`, `.github/workflows/release.yml`, `.github/changelog-prompt.md`

- [x] `tests.yml`: on `push` to `main` and `workflow_call`; runs `scripts` tests and the full suite with `-parallel-testing-enabled NO` and only the app optimized; keeps the result bundle if it fails.
- [x] `release.yml`: on `push` to `release/**`; jobs `check`, `tests`, `changelog`, `dmg`, `publish` as in the spec; `concurrency` per branch, newest wins.
- [x] `publish` stops if anything but `CHANGELOG.md` differs between the tested commit and the branch.
- [x] `changelog` finds the last release by its tag name, not by history, and stops unless `is_error` is false and the text isn't empty.
- [x] Check with actionlint, and run the shell parts against a throwaway repository.

### Task 4: Website

**Files (in `../PlumaPlot-Web`):** Create `lib/release.ts`, `lib/release.test.ts`, `netlify.toml`. Modify `lib/site.ts`, `app/page.tsx`, `app/globals.css`, `package.json`, `README.md`, `tsconfig.json` if needed. The placeholder `public/downloads/PlumaPlot.zip` is no longer used.

**Produces:** `readRelease(status: number, location: string | null): Release | null`, `type Release = { version: string; url: string }`, `latestRelease(): Promise<Release | null>`

- [x] Write tests: 302 to `…/releases/download/v1.2.0/PlumaPlot.dmg` gives version and address; 404 gives `null`; 500, 302 without an address, and another address throw.
- [x] Run `npm test`: fails. Write `lib/release.ts`, asked once per build. Run again: passes.
- [x] Button, version and, until `isNotarized`, how to open the app the first time; no button without a release.
- [x] `npm run types` and `npm run build` pass; look at the page with and without a release, in light and dark mode.

### Task 5: Setup guide

**Files:** Create `docs/releasing.md`

- [x] One-time setup of GitHub, Anthropic and Netlify in order, how to make a release, and what to do if one fails.
