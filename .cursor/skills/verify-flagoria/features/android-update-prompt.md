# Android update prompt
Drive: drives/android_update_prompt.gd

Source: Scripts/shell/android_test_release.gd
Source: Scripts/shell/android_update_prompt.gd

A published Android build checks once at startup for a newer release with an APK. Test builds can update to a newer test or stable release. Stable builds check GitHub’s latest stable release, which stays discoverable as new test releases are published. **Later** dismisses the prompt. **Update** opens the download and dismisses the prompt.

- Unit proof in `test_android_test_release` covers channel eligibility, numeric version ordering, and invalid responses and build tags. Time cost is under 1 s in verify.
- The display drive injects an offline download handler and captures `update-prompt-landscape` at 960×540 and `update-prompt-portrait` at 1080×1920. Both captures show the system-themed card and its two buttons inside the viewport. The drive presses **Later** and **Update**, checks that both dismiss the prompt, and verifies that only **Update** requests the fake stable APK URL. Time cost is approximately 10 s.
