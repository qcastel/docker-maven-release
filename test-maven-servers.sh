#!/usr/bin/env bash
# Requires bash, jq, base64 and GNU envsubst (gettext).
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

run_case() {
    local name=$1
    shift
    env -i PATH="$PATH" \
        SETTINGS_SERVER_TEMPLATE_FILE="$root/settings-server-template.xml" \
        SETTINGS_TEMPLATE_FILE="$root/settings-template.xml" \
        SETTINGS_FILE="$tmp/$name.xml" \
        SSH_ROOT_FOLDER="$tmp/ssh" \
        "$@" bash "$root/setup-maven-servers.sh" >"$tmp/$name.log" 2>&1
}

assert_credential() {
    local name=$1 tag=$2 value=$3
    if ! grep -Fq "<$tag>$value</$tag>" "$tmp/$name.xml"; then
        echo "FAIL: $name did not generate the expected $tag" >&2
        return 1
    fi
    if grep -Fq -- "$value" "$tmp/$name.log"; then
        echo "FAIL: $name exposed $tag in logs" >&2
        return 1
    fi
}

# These are deliberately dummy values, never real credentials.
run_case json \
    'MAVEN_SERVERS=[{"id":"test-json","username":"dummy-json-user","password":"dummy-json-password","privateKey":"dummy-json-key","passphrase":"dummy-json-passphrase"}]'
assert_credential json username dummy-json-user
assert_credential json password dummy-json-password
assert_credential json privateKey dummy-json-key
assert_credential json passphrase dummy-json-passphrase

run_case legacy \
    MAVEN_SERVERS='[]' \
    MAVEN_REPO_SERVER_ID=test-legacy \
    MAVEN_REPO_SERVER_USERNAME=dummy-legacy-user \
    MAVEN_REPO_SERVER_PASSWORD=dummy-legacy-password \
    SSH_PASSPHRASE=dummy-legacy-passphrase
assert_credential legacy username dummy-legacy-user
assert_credential legacy password dummy-legacy-password
assert_credential legacy passphrase dummy-legacy-passphrase
assert_credential legacy privateKey "$tmp/ssh/id_rsa"

echo "Maven server credential logging regression test passed."
