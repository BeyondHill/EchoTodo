#!/usr/bin/env bash
set -Eeuo pipefail
[[ $# == 3 && "$3" =~ ^[0-9a-f]{40}$ ]] || exit 64
repo=$1 component=$2 sha=$3
case "$component" in
  server) paths=(apps/server contracts deploy/ci/Server.Dockerfile deploy/ci/healthcheck.go deploy/ci/assert-current.sh);;
  web) paths=(apps/web contracts .dockerignore package.json pnpm-lock.yaml pnpm-workspace.yaml deploy/ci/Web.Dockerfile deploy/ci/nginx-web.conf deploy/ci/assert-current.sh);;
  *) exit 64;;
esac
git -C "$repo" fetch --quiet origin refs/heads/master:refs/remotes/origin/master
git -C "$repo" merge-base --is-ancestor "$sha" origin/master
if ! git -C "$repo" diff --quiet "$sha" origin/master -- "${paths[@]}"; then
  echo "Refusing obsolete $component release: newer component changes exist on NAS master." >&2
  exit 1
fi
echo "current_component=$component sha=$sha"
