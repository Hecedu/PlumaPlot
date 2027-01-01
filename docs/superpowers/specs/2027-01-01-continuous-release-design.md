# Tests and releases on GitHub

**Intent.** Ship a version by pushing a branch. Every push to `main` is tested, and every `release/x.x.x` branch
becomes a tagged release with a changelog and a DMG, which the website then serves. Approved on 2027-01-01. The
first releases are unsigned, as Apple still has to confirm the membership in the Developer Program.

## Approaches

For where it runs:

1. **GitHub Actions, on GitHub's Macs (picked).** The `xcode-27` runner has the Xcode this project uses.
2. Xcode Cloud. Can't easily run the changelog agent.
3. A runner on one's own Mac. The same graphics chip as in development, but the Mac has to be on, and a public
   repository could run strangers' code on it.

For how the website gets the DMG:

1. **It links to the file in the latest GitHub release (picked).** Nothing to copy, and the website stays small.
   Needs the app's repository to be public.
2. The DMG is a file of the website. Works with a private repository, but uses Netlify's bandwidth and puts every
   version through a deploy.

For signing:

1. **Unsigned until the secrets from Apple are there, then signed (picked).** Releases can start now, and nothing in the
   workflow has to change later. Unsigned, macOS blocks the app until it is allowed in System Settings, so the website
   and the release say how.
2. Only with Developer ID and notarization. The app always opens without a detour, but the first release has to wait.
3. Never signed. No fee, but the detour stays.

## On a push to `main`

The full test suite, in one process and with hidden windows. Window tests fail at random next to each other in
several processes.

## On a push to `release/1.2.0`

Each step only starts if the ones before it worked. The changelog and the DMG are made at the same time.

1. **Check.** The name has three numbers, 1.2.0 isn't released yet, and the secrets are there.
2. **Test.** The same as on `main`.
3. **Changelog.** Claude reads the commits and changes since the last release, and writes what matters to people who
   use the app. Nobody has to approve it. It can only read the repository, and has no access to publishing.
4. **DMG.** Version 1.2.0, for Apple silicon and Intel, with the app, a link to Applications and the license.
   Signed with a Developer ID and notarized by Apple if all secrets for it are there. Only some of them is an error.
5. **Publish.** `CHANGELOG.md` is committed to the branch. The tag `v1.2.0`, the GitHub release and the DMG then appear
   together, so there is never a tag without an installer.
6. **Website.** Netlify is told to build it again.
7. **Back to `main`.** A pull request brings the changelog there. Merging it is up to a person.

- **Fixing a failed release:** push the fix to the same branch. A newer push replaces a release still in progress.
- **After the release,** further pushes to that branch only say that it is out already. A fix needs a new version.
- The version comes from the branch. The one in the Xcode project is only for development.

## The website

- Each build asks GitHub for the latest DMG. The button links to that exact version, and the version is shown under it.
- If GitHub can't be reached, the build fails and the website stays as it was.
- Before the first release there is no button.
- Under it is how to open the app the first time, until `isNotarized` is turned on in `lib/site.ts`.

## Non-goals

Updates inside the app, the Mac App Store, tests for pull requests, beta versions.
