# Releasing

Releases are cut on a Mac signed in to Xcode with the Apple account that owns the Developer ID, and to GitHub with `gh`. No signing keys or Apple credentials are stored on GitHub.

1. In a pull request, change the number in `VERSION` and add a section for it to `CHANGELOG.md`. Merge it once CI passes. A published version is never overwritten, so every release needs a new number.
2. Check out the latest `main` with no local changes and run `Scripts/release.sh` (or `make release`). It builds the app, signs it with Developer ID, notarizes it with Apple, staples it and checks it. It leaves `TokenTracker-<version>.zip` in `dist/` and uploads nothing.
3. Run `Scripts/publish.sh` (or `make publish`). It publishes the zip as a GitHub release with the changelog section as its notes, then downloads it again and checks it's the same file. `Scripts/publish.sh --check` does everything up to the upload.

The newest version is always at https://github.com/tristandeschler/ai-usage-tracker/releases/latest/download/TokenTracker.zip. Installed copies find it within a day through the in-app updater.
