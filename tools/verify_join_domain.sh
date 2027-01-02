#!/usr/bin/env bash
# Run the fixed-port Join fixture in a private Linux namespace.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
godot="$(realpath "$(command -v "${GODOT:-godot}")")"
fixture="$(mktemp -d)"
trap 'rm -rf "$fixture"' EXIT

printf '127.0.0.1 localhost join.example.test\n' > "$fixture/hosts"
sed 's/^hosts:.*/hosts: files/' /etc/nsswitch.conf > "$fixture/nsswitch.conf"
openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
  -subj '/CN=join.example.test' -addext 'subjectAltName=DNS:join.example.test' \
  -keyout "$fixture/key.pem" -out "$fixture/cert.pem" > "$fixture/openssl.log" 2>&1 || {
    cat "$fixture/openssl.log" >&2
    exit 1
  }

# The privileged commands configure only the temporary namespaces. Game and
# relay processes run as the invoking user with fresh user data and cache.
timeout --kill-after=5s 120s sudo -n unshare --net --mount --propagation private --pid --fork --kill-child --mount-proc \
  bash -euc '
    ip link set lo up
    sysctl -qw net.ipv4.ip_unprivileged_port_start=0
    mount --bind "$3/hosts" /etc/hosts
    mount --bind "$3/nsswitch.conf" /etc/nsswitch.conf
    mount --bind "$3/cert.pem" /etc/ssl/certs/ca-certificates.crt
    exec setpriv --reuid="$1" --regid="$2" --init-groups --no-new-privs --reset-env env \
      XDG_DATA_HOME="$3/data" XDG_CONFIG_HOME="$3/config" XDG_CACHE_HOME="$3/cache" \
      FLAGORIA_JOIN_DOMAIN_FIXTURE="$3" \
      "$4" --headless --path . --script res://tests/join_domain_probe.gd -- --seed 42
  ' bash "$(id -u)" "$(id -g)" "$fixture" "$godot"
