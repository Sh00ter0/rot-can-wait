# Releasing Rot Can Wait

A push to main, a pull request targeting main or a manual run of **Build and release Rot Can Wait** builds a test package. Download the **local-package** artifact from the Actions run. Only pushing a new version tag publishes a GitHub Release. Steam Workshop updates are separate.

## Prepare a release

1. Set `modversion` in `RotCanWait/Contents/mods/RotCanWait/42.0/mod.info` to the new version without the leading `v`. Set the same version in `RotCanWait/Contents/mods/RotCanWait_Uninstaller/42.0/mod.info`. Keep both mod IDs and the Workshop ID unchanged.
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

Changing modversion on main only builds a preview. A pushed release tag must point to a commit in the history of origin/main. Earlier commits on main are eligible. A tag on an unmerged feature commit fails before packaging, compatibility checks or publication. After a squash or rebase, tag the resulting commit on main. Tags run the workflow stored at the tagged revision, so this check only applies to revisions containing it.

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

## Steam compatibility gate

The [Steam compatibility workflow](.github/workflows/compatibility.yml) runs daily at 06:00 UTC, on relevant branch pushes, on pull requests into main and on manual request. To run it now, open **Actions → Steam compatibility → Run workflow**. The README badge tracks the main branch.

Every new release tag also runs the check against the tagged commit. Both packaging and compatibility must pass before publication. No Steam account, personal token or dedicated server is required. The runner needs outbound access to GitHub, PyPI and Steam. Allow the built-in GitHub token to create issues and releases.

### Reading a result

- **Pass:** the report shows the public server depot manifest, changed SHA-256 fingerprints, method signatures and test counts. A changed file alone is informational. Review the diff before replacing the baseline.
- **Compatibility failure:** inspect the failing method or crop in the job summary. Main and release runs open a single tracking issue labelled `bug`. Close it after verifying the fix. Pull requests and other branches do not create issues.
- **Infrastructure failure:** setup, network or Steam download errors block publishing without opening a compatibility issue. Retry the failed run after restoring connectivity. Do not move an existing release tag.

The baseline identifies depot 380871 by manifest rather than the client build ID. Only hashes and crop identifiers are tracked. Steam files remain in the temporary runner directory. The report artifact expires in 14 days. The checks run server Lua with simulated game services, not the Java engine, networking, graphics or real world saves.

### Reproduce locally on Windows

From the repository root in PowerShell with Python 3.12 x64:

```powershell
$work = Join-Path $env:TEMP 'rot-can-wait-check'
py -3.12 -m venv "$work/venv"
$python = "$work/venv/Scripts/python.exe"
& $python -m pip install --only-binary=:all: --require-hashes -r tests/compatibility/requirements.txt
./scripts/fetch_farming.ps1 -WorkDir $work
if ($LASTEXITCODE -ne 0) { throw 'Steam download failed' }
& $python scripts/check_compatibility.py "$work/server/media/lua/server/Farming" --manifest (Get-Content "$work/manifest-id.txt") --report "$work/compatibility.txt"
```

For an offline check, pass the path to the installed game's `media/lua/server/Farming` directory instead. Reuse the temporary directory to validate cached files. For an independent check of a new manifest use a fresh directory.

The download script pins SteamRE DepotDownloader 3.4.0 for Windows x64 and checks the archive against the Microsoft WinGet SHA-256. It requests only the public dedicated server Farming scripts. Review changes in `tests/compatibility/baseline.json` manually. Never commit game scripts or Steam cache files.
