#!/usr/bin/env bash
# Stamp the Android build version and prepare stable release notes before export.
set -euo pipefail

channel="$1"
case "$channel" in
  test)
    tag="$(git tag -l | ./tools/next_test_tag.sh)"
    ;;
  stable)
    tag="${2:-}"
    if [[ ! "$tag" =~ ^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]; then
      echo "::error::Stable version must use vMAJOR.MINOR.PATCH (for example v2.0.0)." >&2
      exit 1
    fi
    if git show-ref --verify --quiet "refs/tags/$tag"; then
      echo "::error::Tag $tag already exists." >&2
      exit 1
    fi
    previous="$(git tag --merged "$GITHUB_SHA" --sort=-version:refname \
      | awk '/^v[0-9]+\.[0-9]+\.[0-9]+$/ && !seen++')"
    range="${previous:+$previous..}$GITHUB_SHA"
    echo "Stable notes range: $range"
    mkdir -p Builds/android
    git log --format='- %s (%h)' "$range" > Builds/android/stable-notes.md
    ;;
  *)
    echo "::error::Android channel must be test or stable." >&2
    exit 1
    ;;
esac

# Both channels share the application ID and signing key, and Android requires
# a higher version code to update. Continue to increment it for each run.
code=$((GITHUB_RUN_NUMBER + 1))
sed -i "s|^version/code=.*|version/code=$code|" export_presets.cfg
sed -i "s|^version/name=.*|version/name=\"${tag#v}\"|" export_presets.cfg
sed -i "s|^config/version=.*|config/version=\"$tag\"|" project.godot
printf 'Android release: channel=%s tag=%s version_name=%s version_code=%s\n' \
  "$channel" "$tag" "${tag#v}" "$code"
printf 'tag=%s\nchannel=%s\n' "$tag" "$channel" >> "$GITHUB_OUTPUT"
