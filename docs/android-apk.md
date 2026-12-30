# Android test builds

A manual run of the `android-apk` workflow on `main` exports a debug-signed Android APK and publishes it as a GitHub pre-release tagged and named `v<next-minor>-test.<N>`, for example `v1.4.0-test.3`. `<next-minor>` is the highest `vX.Y.Z` release tag with the minor bumped (`v1.3.1` gives `v1.4.0`); `<N>` is one more than the highest existing test number for that version, starting at 1. `tools/next_test_tag.sh` computes the tag (`git tag -l | ./tools/next_test_tag.sh`). The release notes link the commit and, when there is one, the pull request it came from. Pushes to `main` do not publish a release.

These are test builds, debug-exported and signed with the project's stable test key. The signing job reads the stable test key from the `android-test-signing` environment and fails if a signing secret is missing. Each build gets a higher Android version code (the workflow run number plus one), so a newer build installs over an older one. The workflow logs the APK's signing certificate SHA-256 and fails if it does not match the configured key.

Closing a GitHub milestone also publishes the next Android test pre-release from `main`. Closing milestones requires triage or write access to the repository.

Builds use the Godot 4.7.2 prebuilt Android template (target SDK 36, Android 16) and run on Android 7.0 (API 24) and newer.

## Install on a phone

Published Android test builds check for updates at launch. When the game finds a newer test APK, choose **Update** to open its download or **Later** to dismiss the prompt. Download and open the APK, then confirm the install in Android. Updating in place requires the same signing key and a higher Android version code.

1. On the phone, open the repository's **Releases** page and pick the newest pre-release.
2. Under **Assets**, tap `flagoria-<tag>-<sha>.apk` (for example `flagoria-v1.4.0-test.3-f3ea9bd.apk`; the short SHA also appears in the release notes) to download it.
3. Open the downloaded file. Android asks to allow installs from this source (the browser or file manager): enable **Install unknown apps** for it in the prompt or under *Settings > Apps > Special app access > Install unknown apps*.
4. Confirm the install and launch Flagoria.

Builds published before the stable key was introduced were each signed with a different throwaway key. If one of those is installed, uninstall it once before installing a stable-key build. After that, newer builds install in place and keep the app's data.

## Run a build manually

Open **Actions > android-apk > Run workflow** on protected `main`. An environment reviewer approves the release jobs. The signing job checks the pinned SHA-512 digests for the Godot editor and export-template archives on every run, including cache hits. The publish job downloads the signed APK and creates the pre-release.

### Configure signing

Before enabling the workflow, create the `android-test-signing` GitHub environment. Restrict its deployment branches to `main`, require a maintainer reviewer, and disable bypassing its protection rules. Store the existing stable key as the environment secrets `ANDROID_TEST_KEYSTORE_BASE64`, `ANDROID_TEST_KEYSTORE_PASSWORD` and `ANDROID_TEST_KEY_ALIAS`. Remove the old repository-level `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD` and `ANDROID_KEY_ALIAS` secrets as part of the migration. Pull request builds use the independent debug workflow below.

## Pull request debug builds

The `pr-debug-apk` workflow exports a debug APK for each pull request whose change reaches the game: gameplay as `tools/play_review_paths.py` decides it (or the `needs-play-review` label), shipped assets and scripts (`art/`, `Scripts/`, `addons/`, `structures/`, `Mobs/`, top-level `.gd`/`.tscn`/`.tres`), `project.godot`, `export_presets.cfg` or the workflow itself. Docs, tests, tools and other CI changes skip the build.

- **Package:** `org.flagoria.game.debug`, named "Flagoria (debug)". It installs next to the test build instead of replacing it and has its own save data.
- **Version:** the version code is the workflow run number; the version name is `pr<number>-<short sha>`.
- **Architecture:** arm64-v8a only, to keep the APK smaller.
- **Signing:** a standard Android debug keystore generated in the run. No secrets are used, so fork pull requests build the same way. Each run has its own key, so uninstall the previous "Flagoria (debug)" before installing a newer one.
- **Download:** the APK is a workflow artifact, `flagoria-pr<number>-debug-apk`, kept for 7 days. Open the pull request's **Checks > pr-debug-apk > Summary** while signed in to GitHub, download the zip, unzip it and open the APK. No release is created.
