#!/bin/sh
# Run from the server module directory in docker-develop's Go runtime.
set -eu

config=configs/config.docker-develop.local.yaml
if [ ! -f "$config" ]; then
    echo "Missing $config; provision the dedicated development database and private configuration first." >&2
    exit 1
fi

# Reuse the existing runtime and module cache without downloading anything.
export GOPROXY=off GOSUMDB=off GOTOOLCHAIN=local CGO_ENABLED=0
mkdir -p .cache/docker-develop
go build -mod=readonly -buildvcs=false -o .cache/docker-develop/ ./cmd/api ./cmd/migrate
.cache/docker-develop/migrate -config "$config" -command up
exec .cache/docker-develop/api -config "$config"
