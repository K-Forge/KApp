#!/usr/bin/env bash
# Deletes the local kind cluster that scripts/k8s-up.sh created, with its database, and the secrets
# generated for it. The images stay in Docker.
set -euo pipefail

command -v kind > /dev/null || { echo "kind is not installed, so there is no cluster to delete." >&2; exit 0; }
kind delete cluster --name kapp
rm -f "$(dirname "$0")/../deploy/k8s/.env.local"
