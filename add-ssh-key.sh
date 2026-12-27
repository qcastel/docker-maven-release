#!/usr/bin/env bash
set -e
eval $(ssh-agent -s)

GIT_SSH=/usr/bin/ssh

echo "Do a SSH add with the key under env 'SSH_PRIVATE_KEY'"
mkdir -p ${SSH_ROOT_FOLDER}/
echo "$SSH_PRIVATE_KEY" | base64 -d > ${SSH_ROOT_FOLDER}/id_rsa
chmod 600 ${SSH_ROOT_FOLDER}/id_rsa


# Use the published GitHub host keys rather than trusting a network scan.
# Keep them separate from the legacy known_hosts entries for other hosts.
if [[ -z "${SSH_IGNORE_DEFAULT_HOSTS}" || "${SSH_EXTRA_KNOWN_HOST,,}" == "github.com" ]]; then
  echo "Pin GitHub host keys in ${SSH_ROOT_FOLDER}/github_known_hosts"
  # https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/githubs-ssh-key-fingerprints
  cat > "${SSH_ROOT_FOLDER}/github_known_hosts" <<'EOF'
github.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl
github.com ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBEmKSENjQEezOmxkZMy7opKgwFB9nkt5YRrYMjNuG5N87uRgg6CLrbo5wAdT/y6v0mKV0U2w0WZ2YB/++Tpockg=
github.com ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQCj7ndNxQowgcQnjshcLrqPEiiphnt+VTTvDP6mHBL9j1aNUkY4Ue1gvwnGLVlOhGeYrnZaMgRK6+PKCUXaDbC7qtbW8gIkhL7aGCsOr/C56SJMy/BCZfxd1nWzAOxSDPgVsmerOBYfNqltV9/hWCqBywINIR+5dIg6JTJ72pcEpEjcYgXkE2YEFXV1JHnsKgbLWNlhScqb2UmyRkQyytRLtL+38TGxkxCflmO+5Z8CSSNY7GidjMIZ7Q4zMjA2n1nGrlTDkzwDCsw+wqFPGQA179cnfGWOWRVruj16z6XyvxvjJwbz0wQZ75XK5tKSb7FNyeIEs4TT4jk+S4dhPeAUC5y+bDYirYgM4GC7uEnztnZyaVWQ7B381AK4Qdrwt51ZqExKbQpTUNn+EjqoTwvqNj4kqx5QUCI0ThS/YkOxJCXmPUWZbhjpCg56i+2aB6CmK2JGhn57K5mj0MNdBXA4/WnwH6XoPWJzK5Nyu2zB3nAZp+S5hpQs+p1vN1/wsjk=
EOF
  chmod 600 "${SSH_ROOT_FOLDER}/github_known_hosts"
  cat > "${SSH_ROOT_FOLDER}/config" <<EOF
Host github.com
    StrictHostKeyChecking yes
    UserKnownHostsFile "${SSH_ROOT_FOLDER}/github_known_hosts"
    GlobalKnownHostsFile /dev/null
    UpdateHostKeys no

EOF
else
  : > "${SSH_ROOT_FOLDER}/config"
fi

# Preserve the existing behavior for other hosts. OpenSSH uses the first
# obtained value for StrictHostKeyChecking, so this must follow Host github.com.
cat >> "${SSH_ROOT_FOLDER}/config" <<'EOF'
Host *
    StrictHostKeyChecking no
EOF

#Whitelist some well-known git repositories management
if [[ -n "${SSH_IGNORE_DEFAULT_HOSTS}" ]]; then
  echo "Not whitelisting default hosts"
else
  echo "Whitelist  gitlab.com in ${SSH_ROOT_FOLDER}/known_hosts"
  ssh-keyscan -t rsa gitlab.com >> ${SSH_ROOT_FOLDER}/known_hosts
  echo "Whitelist  bitbucket.org in ${SSH_ROOT_FOLDER}/known_hosts"
  ssh-keyscan -t rsa bitbucket.org >> ${SSH_ROOT_FOLDER}/known_hosts
fi

# Add an extra one on demand
if [[ -n "${SSH_EXTRA_KNOWN_HOST}" && "${SSH_EXTRA_KNOWN_HOST,,}" != "github.com" ]]; then
  echo "Whitelist  ${SSH_EXTRA_KNOWN_HOST} in ${SSH_ROOT_FOLDER}/known_hosts"
  ssh-keyscan -t rsa ${SSH_EXTRA_KNOWN_HOST} >> ${SSH_ROOT_FOLDER}/known_hosts
fi
