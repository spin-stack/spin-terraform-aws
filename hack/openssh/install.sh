#!/usr/bin/env bash
#
# Put the OpenSSH packages hack/openssh/Dockerfile built in place of the runner's own, and fail
# unless the runner then runs them: spin-stack/spin's hack/openssh/install.sh, copied as the
# Dockerfile is. In place, because spin finds ssh and ssh-keygen on the PATH.
#
# As root, from hack/fresh-install.sh openssh.
set -euo pipefail

# Absolute: apt-get takes a relative path to a package for a package name and a release.
debs=$(cd "${1:?usage: install.sh <the directory hack/openssh/Dockerfile wrote its packages to>}" && pwd)
version=$(dpkg-deb --field "${debs}"/openssh-server_*.deb Version)
upstream=${version#*:}
# What each binary says of itself: 1:10.6p2-1ubuntu1 is "OpenSSH_10.6p2 Ubuntu-1ubuntu1".
said="OpenSSH_${upstream%%-*} Ubuntu-${upstream#*-}"

# No maintainer script starts anything while these install: the runner's own sshd is disabled, as
# its image keeps it, and the tests start sshds of their own.
if [ ! -e /usr/sbin/policy-rc.d ]; then
  printf '#!/bin/sh\nexit 101\n' >/usr/sbin/policy-rc.d
  chmod 0755 /usr/sbin/policy-rc.d
  trap 'rm -f /usr/sbin/policy-rc.d' EXIT
fi
# A configuration file the image changed is kept, and no question asked about it.
DEBIAN_FRONTEND=noninteractive UCF_FORCE_CONFFOLD=1 apt-get install -y --no-install-recommends \
  -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold "${debs}"/*.deb

for bin in ssh sshd; do
  got=$("${bin}" -V 2>&1)
  [[ ${got} == "${said}"* ]] || { echo "$(command -v "${bin}") says ${got}, not ${said}" >&2; exit 1; }
done
keys=$(ssh -Q key)
grep -qx ssh-mldsa44-ed25519 <<<"${keys}" || { echo "${said} has no ssh-mldsa44-ed25519 key" >&2; exit 1; }
echo "OpenSSH is ${said}, with ssh-mldsa44-ed25519 keys"
