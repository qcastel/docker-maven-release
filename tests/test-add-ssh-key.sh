#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"

# Avoid external network calls and starting an agent during the regression test.
printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/ssh-agent"
cat > "$tmp/bin/ssh-keyscan" <<'EOF'
#!/bin/sh
printf "%s\n" "$*" >> "$SCAN_LOG"
EOF
chmod +x "$tmp/bin/"*
export PATH="$tmp/bin:$PATH"
export SCAN_LOG="$tmp/scans"
ssh-keygen -q -t ed25519 -N "" -f "$tmp/key"
export SSH_PRIVATE_KEY
SSH_PRIVATE_KEY=$(base64 < "$tmp/key" | tr -d '\n')

run_setup() {
  export SSH_ROOT_FOLDER="$tmp/$1"
  export SSH_IGNORE_DEFAULT_HOSTS="$2" SSH_EXTRA_KNOWN_HOST="$3"
  : > "$SCAN_LOG"
  bash "$root/add-ssh-key.sh"
}

check_github() {
  local config fingerprints
  config=$(ssh -G -F "$SSH_ROOT_FOLDER/config" github.com 2>/dev/null)
  grep -Eq '^stricthostkeychecking (yes|true)$' <<< "$config"
  grep -Fx "userknownhostsfile $SSH_ROOT_FOLDER/github_known_hosts" <<< "$config"
  grep -Fx "globalknownhostsfile /dev/null" <<< "$config"
  grep -Eq '^updatehostkeys (no|false)$' <<< "$config"
  fingerprints=$(ssh-keygen -lf "$SSH_ROOT_FOLDER/github_known_hosts")
  grep -F "SHA256:+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU" <<< "$fingerprints"
  grep -F "SHA256:p2QAMXNIC1TJYWeIOttrVc98/R1BUFWu3/LiyKgUfQM" <<< "$fingerprints"
  grep -F "SHA256:uNiVztksCsDhcc0u9e8BujQXVUpKZIDTMczCvj3tD2s" <<< "$fingerprints"
  [[ $(wc -l < "$SSH_ROOT_FOLDER/github_known_hosts") -eq 3 ]]
  if grep -Fi github.com "$SCAN_LOG"; then
    echo "GitHub must not be scanned" >&2
    return 1
  fi
  [[ $(ssh-keygen -y -f "$SSH_ROOT_FOLDER/id_rsa" | cut -d " " -f 1) == ssh-ed25519 ]]
}

run_setup default "" ""
check_github
grep -Fx -- "-t rsa gitlab.com" "$SCAN_LOG"
grep -Fx -- "-t rsa bitbucket.org" "$SCAN_LOG"
config=$(ssh -G -F "$SSH_ROOT_FOLDER/config" gitlab.com 2>/dev/null)
grep -Eq '^stricthostkeychecking (no|false)$' <<< "$config"

# Running twice must not duplicate pinned entries.
run_setup default "" "github.com"
check_github

run_setup opted_out true "private.example.com"
[[ ! -e "$SSH_ROOT_FOLDER/github_known_hosts" ]]
[[ $(cat "$SCAN_LOG") == "-t rsa private.example.com" ]]
config=$(ssh -G -F "$SSH_ROOT_FOLDER/config" github.com 2>/dev/null)
grep -Eq '^stricthostkeychecking (no|false)$' <<< "$config"

run_setup explicit true "GitHub.com"
check_github
[[ ! -s "$SCAN_LOG" ]]

echo "SSH setup regression tests passed."
