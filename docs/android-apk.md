# Android releases

The `android-apk` workflow builds two release channels on protected `main`.

- **Stable** publishes a GitHub release marked Latest. Supply an unused `vMAJOR.MINOR.PATCH` version, starting with `v2.0.0`. The release notes list commits since the highest stable tag reachable from the build commit, or the full history if no stable tag exists.
- **Test** publishes a GitHub pre-release with the next minor version and an incrementing test number. After `v2.0.0`, the first test tag is `v2.1.0-test.1`. The numbers come from `git tag -l | ./tools/next_test_tag.sh`. The notes link the source commit and its pull request when available.

Both channels ship debug exports with package ID `org.flagoria.game` and use the same signing key in the `android-test-signing` environment. Each build gets the workflow run number plus one as its Android version code, so newer builds can install over older ones. The workflow checks the APK signing certificate against the configured key.

A closed milestone triggers a test release. An eligible issue close can trigger the same test path when it completes a milestone. Pushes to `main` do not publish releases.

Builds use the Godot 4.7.2 prebuilt Android template (target SDK 36, Android 16) and run on Android 7.0 (API 24) and newer.

## Install on a phone

Published Android builds check for updates at launch. A test build can offer a newer test or stable release. A stable build offers newer stable releases only. Choose **Update** to open the download or **Later** to dismiss the prompt. Updating in place requires the same signing key and a higher Android version code.

If your test build only checks for test releases, install the first stable APK manually or update to a test build with stable release support if one was published ahead of it.

1. On the phone, open the repository's **Releases** page and choose the latest stable release or the test pre-release you want to install.
2. Under **Assets**, download `flagoria-<tag>-<sha>.apk`, such as `flagoria-v2.0.0-f3ea9bd.apk`.
3. Open the downloaded file. Android asks to allow installs from this source (the browser or file manager): enable **Install unknown apps** for it in the prompt or under *Settings > Apps > Special app access > Install unknown apps*.
4. Confirm the install and launch Flagoria.

Builds published before the stable key was introduced were each signed with a different throwaway key. If one of those is installed, uninstall it once before installing a stable-key build. After that, newer builds install in place and keep the app's data.

## Run a build manually

Open **Actions > android-apk > Run workflow** on protected `main`. Choose **test** (the default), or choose **stable** and enter the version tag. An environment reviewer approves the release jobs. The signing job checks the pinned SHA-512 digests for the Godot editor and export-template archives on every run, including cache hits. The publish job downloads the signed APK and creates the selected release.

### Configure signing

Before enabling the workflow, create the `android-test-signing` GitHub environment. Restrict its deployment branches to `main`, require a maintainer reviewer, and disable bypassing its protection rules. Store the existing stable key as the environment secrets `ANDROID_TEST_KEYSTORE_BASE64`, `ANDROID_TEST_KEYSTORE_PASSWORD` and `ANDROID_TEST_KEY_ALIAS`. Remove the old repository-level `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD` and `ANDROID_KEY_ALIAS` secrets as part of the migration. Pull request builds use the independent debug workflow below.

## Pull request debug builds

The `pr-debug-apk` workflow exports a debug APK for each pull request whose change reaches the game: gameplay as `tools/play_review_paths.py` decides it (or the `needs-play-review` label), shipped assets and scripts (`art/`, `Scripts/`, `addons/`, `structures/`, `Mobs/`, top-level `.gd`/`.tscn`/`.tres`), `project.godot`, `export_presets.cfg` or the workflow itself. Docs, tests, tools and other CI changes skip the build.

- **Package:** `org.flagoria.game.debug`, named "Flagoria (debug)". It installs alongside published builds and has its own save data.
- **Version:** the version code is the workflow run number; the version name is `pr<number>-<short sha>`.
- **Architecture:** arm64-v8a only, to keep the APK smaller.
- **Signing:** a standard Android debug keystore generated in the run. No secrets are used, so fork pull requests build the same way. Each run has its own key, so uninstall the previous "Flagoria (debug)" before installing a newer one.
- **Download:** the APK is a workflow artifact, `flagoria-pr<number>-debug-apk`, kept for 7 days. Open the pull request's **Checks > pr-debug-apk > Summary** while signed in to GitHub, download the zip, unzip it and open the APK. No release is created.
