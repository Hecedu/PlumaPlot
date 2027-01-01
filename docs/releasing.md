# Releasing PlumaPlot

- A push to `main` runs all tests.
- A push to `release/1.2.0` runs all tests, has Claude write the changelog, builds the DMG, releases it on GitHub as
  `v1.2.0`, and has Netlify build the website again with the new download.

Until the secrets from Apple are there (step 7 below), the app is released unsigned. macOS then blocks it until Open
Anyway is chosen in System Settings > Privacy & Security, which the website and the release explain. Macs managed by an
organization may not allow it at all.

The [design](superpowers/specs/2027-01-01-continuous-release-design.md) says why it works this way.

## Releasing a version

```bash
git switch main && git pull
git switch -c release/1.2.0
git push -u origin release/1.2.0
```

Watch it under Actions on GitHub. At the end there is a pull request with the changelog. Merge it into `main`.

The version comes from the name of the branch, so nothing has to be changed in Xcode.

## If something fails

| What | What to do |
| --- | --- |
| A test, or the build | Push a fix to the same branch. It starts over, and nothing is out yet. |
| A test that fails at random, or the changelog | Re-run failed jobs, on the page of the run. |
| Apple doesn't notarize the DMG | The log of the **DMG** job has Apple's reasons. If it only took longer than 45 minutes, which can happen with a new account, re-run failed jobs later. |
| **Website** | The release is out, but the website still has the last one. Re-run failed jobs. |
| The build on Netlify | The website stays as it was. Its log says why. Then Trigger deploy there. |
| **Changelog to main** | The release is out. Open the pull request by hand, and check step 3 below. |
| A mistake in a release | Release a new version. Its text can be edited on GitHub. |

If a test failed, its run has `Tests.xcresult` to download and open in Xcode.

## Setting it up, once

### 1. The app on GitHub

Everything in the repository and its history becomes public. That is needed so that anyone can get the DMG.

Commit what is in progress, merge it into `main`, and then, in the folder of the app:

```bash
gh repo create Hecedu/PlumaPlot --public --source . --remote origin
```

Don't push `main` yet if the tests should wait. Otherwise:

```bash
git push -u origin main
```

If the repository gets another name, change `repository` in the website's `lib/site.ts`.

### 2. The key for the changelog

Make an API key in the [Claude Console](https://platform.claude.com/settings/keys). The account needs credit: each
changelog may use up to $5, and usually needs much less. The command asks for the key:

```bash
gh secret set ANTHROPIC_API_KEY --repo Hecedu/PlumaPlot
```

### 3. The pull request with the changelog

In the app's repository on GitHub: Settings > Actions > General > Workflow permissions. Turn on **Allow GitHub Actions
to create and approve pull requests**, and save.

### 4. The website on GitHub

In the folder of the website:

```bash
git init -b main && git add . && git commit -m "Add the PlumaPlot web page"
```

```bash
gh repo create Hecedu/PlumaPlot-Web --private --source . --remote origin --push
```

This one can be private or public.

### 5. Netlify

1. In [Netlify](https://app.netlify.com), add a new project and import an existing one from GitHub. Let Netlify use
   `PlumaPlot-Web`, and choose it.
2. Keep `main` as the branch to deploy. The build command, folder and Node version come from `netlify.toml`, so leave
   those fields as they are. No environment variables are needed.
3. Deploy. The page has no download button until the first release.
4. Go to Project configuration > Developer settings > Continuous deployment > Build hooks, and select Add build hook.
   Name it `PlumaPlot release` and choose `main`.
5. Copy its address. Whoever has it can start builds, so keep it secret. The command asks for it:

```bash
gh secret set NETLIFY_BUILD_HOOK --repo Hecedu/PlumaPlot
```

From now on Netlify builds the page when `main` of the website changes, and when the app is released. Nothing has to be
uploaded there.

### 6. The first release

Push `release/1.0.0` as above. Then download the DMG from the website on a Mac, and open the app the
way the page describes.

### 7. Signing, later

This can wait until Apple has confirmed the membership. From the next release on, the app is then signed and notarized,
and opens without the detour. Nothing in the workflow has to change, but all five secrets have to be there.

First, accept the agreements in the
[developer account](https://developer.apple.com/account). Only the account holder can make this certificate.

**The certificate** shows who made the app.

1. In Xcode: Settings > Accounts. Add the Apple Account if it isn't there, select the team, and click Manage
   Certificates.
2. Click + and choose **Developer ID Application**.
3. Control-click the new certificate, choose Export Certificate, give it a password, and save it on the desktop as
   `PlumaPlot.p12`.

```bash
base64 -i ~/Desktop/PlumaPlot.p12 | gh secret set CERTIFICATE --repo Hecedu/PlumaPlot
```

```bash
gh secret set CERTIFICATE_PASSWORD --repo Hecedu/PlumaPlot
```

**The key** lets the release send the DMG to Apple.

1. In [App Store Connect](https://appstoreconnect.apple.com/access/integrations/api): Users and Access > Integrations >
   App Store Connect API > Team Keys. The first time, request access.
2. Generate a key with the role Developer, and download it. That works only once.
3. The page also shows the ID of the key, and above the keys the issuer ID. The last two commands ask for them.

```bash
gh secret set NOTARY_KEY --repo Hecedu/PlumaPlot < ~/Downloads/AuthKey_THE_KEY_ID.p8
```

```bash
gh secret set NOTARY_KEY_ID --repo Hecedu/PlumaPlot
```

```bash
gh secret set NOTARY_ISSUER_ID --repo Hecedu/PlumaPlot
```

Keep both files in a safe place, such as a password manager, and delete them from the desktop and downloads. Whoever has
them can sign software in your name. They must never be in the repository.

**The website.** After the first signed release, set `isNotarized` to `true` in the website's `lib/site.ts` and push it, to
remove the help with opening the app.

## Good to know

- **The certificate** is valid for some years. Apps released before it ends still open afterwards. Make a new one in time
  and replace the two secrets.
- **Xcode.** `tests.yml` and `release.yml` name the version, 27.3. Change both when the project moves to a newer one.
  GitHub's [list](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md) has those
  that are there.
- **The DMG alone,** on one's own Mac: `scripts/build-dmg.sh 1.2.0 1`. Without the settings at its top, it isn't notarized.
