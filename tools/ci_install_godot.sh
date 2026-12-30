#!/usr/bin/env bash
# Single CI path to install Godot 4.7.2 (and optional export templates).
# Called from .github/actions/install-godot after actions/cache restore.
# Do not duplicate curl/unzip Godot installs in workflow YAML.
set -euo pipefail

GODOT_VERSION="${GODOT_VERSION:-4.7.2}"
INSTALL_TEMPLATES="${FLAGORIA_CI_GODOT_TEMPLATES:-0}"
VERIFY_SHA512="${FLAGORIA_CI_GODOT_VERIFY_SHA512:-0}"
CACHE_ROOT="${FLAGORIA_GODOT_CACHE_DIR:-${HOME}/.cache/flagoria-godot/${GODOT_VERSION}}"
WORKSPACE="${GITHUB_WORKSPACE:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

bin_name="Godot_v${GODOT_VERSION}-stable_linux.x86_64"
zip_name="${bin_name}.zip"
base_url="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable"

mkdir -p "${CACHE_ROOT}"

fetch_archive() {
  local asset="$1" destination="$2"
  if [[ ! -f "${CACHE_ROOT}/${destination}" ]]; then
    echo "ci_install_godot: downloading ${asset}"
    curl -fsSL -o "${CACHE_ROOT}/${destination}.part" "${base_url}/${asset}"
    mv "${CACHE_ROOT}/${destination}.part" "${CACHE_ROOT}/${destination}"
  fi
}

template_name="Godot_v${GODOT_VERSION}-stable_export_templates.tpz"
template_archive="export_templates.tpz"
if [[ "${VERIFY_SHA512}" == "1" ]]; then
  # Only archives are trusted after verification. Never run or copy cached extracts.
  fetch_archive "${zip_name}" "${zip_name}"
  (cd "${CACHE_ROOT}" && sha512sum -c "${WORKSPACE}/docker/godot-${GODOT_VERSION}-linux.sha512")
  if [[ "${INSTALL_TEMPLATES}" == "1" ]]; then
    template_archive="${template_name}"
    fetch_archive "${template_name}" "${template_archive}"
    (cd "${CACHE_ROOT}" && sha512sum -c "${WORKSPACE}/tools/godot-${GODOT_VERSION}-templates.sha512")
  fi
fi

editor_path="${CACHE_ROOT}/${bin_name}"
if [[ "${VERIFY_SHA512}" == "1" || ! -x "${editor_path}" ]]; then
  fetch_archive "${zip_name}" "${zip_name}"
  extract="$(mktemp -d)"
  trap 'rm -rf "${extract}"' EXIT
  unzip -q "${CACHE_ROOT}/${zip_name}" -d "${extract}"
  if [[ "${VERIFY_SHA512}" == "1" ]]; then
    editor_path="${extract}/${bin_name}"
  else
    install -m 755 "${extract}/${bin_name}" "${editor_path}"
  fi
else
  echo "ci_install_godot: using cached binary ${editor_path}"
fi

if command -v sudo >/dev/null 2>&1 && [[ ! -w /usr/local/bin ]]; then
  sudo install -m 755 "${editor_path}" /usr/local/bin/godot
else
  install -m 755 "${editor_path}" /usr/local/bin/godot
fi
godot --version

if [[ "${INSTALL_TEMPLATES}" == "1" ]]; then
  tpl_cache="${CACHE_ROOT}/export_templates"
  dest="${HOME}/.local/share/godot/export_templates/${GODOT_VERSION}.stable"
  if [[ "${VERIFY_SHA512}" == "1" ]]; then
    # Extract the validated archive into a fresh destination every run.
    rm -rf "${dest}"
    mkdir -p "${dest}"
    unzip -q -j "${CACHE_ROOT}/${template_archive}" 'templates/android_*' 'templates/version.txt' -d "${dest}"
  else
    if [[ ! -f "${tpl_cache}/version.txt" ]]; then
      fetch_archive "${template_name}" "${template_archive}"
      mkdir -p "${tpl_cache}"
      unzip -q -j "${CACHE_ROOT}/${template_archive}" 'templates/android_*' 'templates/version.txt' -d "${tpl_cache}"
    else
      echo "ci_install_godot: using cached export templates"
    fi
    mkdir -p "${dest}"
    cp -a "${tpl_cache}/." "${dest}/"
  fi
  ls "${dest}"
fi
