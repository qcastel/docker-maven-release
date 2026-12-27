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

providers=(github.com gitlab.com bitbucket.org)

check_provider() {
  local host="$1" known_hosts="$SSH_ROOT_FOLDER/${1%%.*}_known_hosts"
  shift
  local config fingerprints fingerprint
  config=$(ssh -G -F "$SSH_ROOT_FOLDER/config" "$host" 2>/dev/null)
  grep -Eq '^stricthostkeychecking (yes|true)$' <<< "$config"
  grep -Fx "userknownhostsfile $known_hosts" <<< "$config"
  grep -Fx "globalknownhostsfile /dev/null" <<< "$config"
  grep -Eq '^updatehostkeys (no|false)$' <<< "$config"
  fingerprints=$(ssh-keygen -lf "$known_hosts")
  for fingerprint in "$@"; do
    grep -F "$fingerprint" <<< "$fingerprints"
  done
  [[ $(wc -l < "$known_hosts") -eq 3 ]]
  [[ $(ssh-keygen -F "$host" -f "$known_hosts" | grep -c "^$host ") -eq 3 ]]
}

check_github() {
  check_provider github.com \
    SHA256:+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU \
    SHA256:p2QAMXNIC1TJYWeIOttrVc98/R1BUFWu3/LiyKgUfQM \
    SHA256:uNiVztksCsDhcc0u9e8BujQXVUpKZIDTMczCvj3tD2s
}

check_gitlab() {
  check_provider gitlab.com \
    SHA256:eUXGGm1YGsMAS7vkcx6JOJdOGHPem5gQp4taiCfCLB8 \
    SHA256:HbW3g8zUjNSksFbqTiUWPWg2Bq1x8xdGUrliXFzSnUw \
    SHA256:ROQFvPThGrW4RuWLoL9tq9I9zJ42fK4XywyRtbOz/EQ
}

check_bitbucket() {
  check_provider bitbucket.org \
    SHA256:ybgmFkzwOSotHTHLJgHO0QN8L0xErw6vd0VhFA9m3SM \
    SHA256:FC73VB6C4OQLSCrjEayhMp9UMxS97caD/Yyi2bhW/J0 \
    SHA256:46OSHA1Rmj8E8ERTC6xkNcmGOw9oFxYr0WF6zWW8l1E
}

check_all_providers() {
  check_github
  check_gitlab
  check_bitbucket
  [[ ! -s "$SCAN_LOG" ]]
  [[ $(ssh-keygen -y -f "$SSH_ROOT_FOLDER/id_rsa" | cut -d " " -f 1) == ssh-ed25519 ]]
}

check_unpinned() {
  local host="$1" config
  [[ ! -e "$SSH_ROOT_FOLDER/${host%%.*}_known_hosts" ]]
  config=$(ssh -G -F "$SSH_ROOT_FOLDER/config" "$host" 2>/dev/null)
  grep -Eq '^stricthostkeychecking (no|false)$' <<< "$config"
}

run_setup default "" ""
check_all_providers

# Running twice must not duplicate pinned entries or scan built-in providers.
for host in "${providers[@]}"; do
  run_setup default "" "$host"
  check_all_providers
done

# A custom host still uses the legacy scanning behavior.
run_setup custom "" "private.example.com"
[[ $(cat "$SCAN_LOG") == "-t rsa -- private.example.com" ]]
for host in "${providers[@]}"; do
  "check_${host%%.*}"
done
config=$(ssh -G -F "$SSH_ROOT_FOLDER/config" private.example.com 2>/dev/null)
grep -Eq '^stricthostkeychecking (no|false)$' <<< "$config"

run_setup opted_out true "private.example.com"
[[ $(cat "$SCAN_LOG") == "-t rsa -- private.example.com" ]]
for host in "${providers[@]}"; do
  check_unpinned "$host"
done

# An explicit built-in host still gets pins even with the default opt-out.
for host in "${providers[@]}"; do
  run_setup "explicit-${host%%.*}" true "${host^^}"
  "check_${host%%.*}"
  [[ ! -s "$SCAN_LOG" ]]
  for other in "${providers[@]}"; do
    if [[ "$other" != "$host" ]]; then
      check_unpinned "$other"
    fi
  done
done

echo "SSH setup regression tests passed."
