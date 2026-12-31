# Releasing Rot Can Wait

A push to main, a pull request targeting main or a manual run of **Build and release Rot Can Wait** builds a test package. Download the **local-package** artifact from the Actions run. Only pushing a new version tag publishes a GitHub Release. Steam Workshop updates are separate.

## Prepare a release

1. Set `modversion` in `RotCanWait/Contents/mods/RotCanWait/42.0/mod.info` to the new version without the leading `v`. Keep the mod ID and Workshop ID unchanged.
2. Move the relevant changes from `[Unreleased]` in `CHANGELOG.md` into a dated section. Use the actual release date. Keep the installation template's `{VERSION}` placeholder.
3. Run the package check from the repository root with Python 3.10 or later. No third-party Python packages are required.

Example changelog entry:

```markdown
## [1.0.1] - 2027-01-15

### Fixed

- Describe the fix and its impact on players.
```

Example local check:

```sh
python scripts/build_release.py --tag v1.0.1
```

Inspect the ZIP, SHA-256 file and release notes in `dist/`. Test the package in the game before tagging.

## Publish

Merge the changes into main and wait for the build to pass. From a clean checkout of the tested commit, confirm the version and run:

```sh
git switch main
git pull --ff-only
git log -1 --oneline
git tag -a v1.0.1 -m "Rot Can Wait v1.0.1"
git push origin v1.0.1
```

Replace the example version everywhere. The tag must point to a commit containing the workflow. Push one tag at a time. The workflow uses the built-in GitHub token. The repository must allow GitHub Actions to create releases.

- Stable tags use `vX.Y.Z`. Use `vX.Y.Z-alpha.1`, `vX.Y.Z-beta.1` or `vX.Y.Z-rc.1` for prereleases. Match the suffix in mod.info and the changelog.
- The release includes the local ZIP and its checksum. GitHub provides source archives separately.
- The workflow skips publishing the existing v1.0.0 release. It never edits an existing release or moves a tag.
- If a run fails, inspect the Actions log and check Releases for an unfinished draft before retrying. Use a new version for corrections to a published release.
