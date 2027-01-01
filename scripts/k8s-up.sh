#!/usr/bin/env bash
#
# Runs the whole KApp backend and the admin portal on a local Kubernetes cluster (kind), with nothing of
# ours: a MongoDB and a fake Microsoft sign-in inside the cluster. deploy/k8s/README.md explains it.
#
#   scripts/k8s-up.sh               # creates the cluster, builds the images and starts everything
#   scripts/k8s-up.sh --no-build    # the same, with the images already built
#   scripts/k8s-down.sh             # deletes the cluster and its data
#
# Then: the gateway at http://localhost:8080, the portal at http://localhost:4300, the fake sign-in at
# http://localhost:8090/kapp. The ports are Compose's, so stop the Compose stack first.
#
# The passwords are generated on this computer into deploy/k8s/.env.local (ignored by git) and go to the
# cluster as Secrets through a pipe. Nothing here prints them.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MICRO="$ROOT/app/backend/microservices"
K8S="$ROOT/deploy/k8s"
ENV_FILE="$K8S/.env.local"
CLUSTER=kapp
JVM_SERVICES=(api-gateway auth-service user-service semaphore-service schedule-service map-service
  notification-service lost-and-found-service report-service)

for tool in docker kind kubectl openssl; do
  command -v "$tool" > /dev/null || { echo "$tool is not installed. On macOS: brew install kind kubectl" >&2; exit 1; }
done
docker info > /dev/null 2>&1 || { echo "Docker is not running." >&2; exit 1; }

if [ "${1:-}" != "--no-build" ]; then
  for service in "${JVM_SERVICES[@]}"; do
    echo "Building $service..."
    docker build -q -f "$MICRO/$service/Dockerfile" -t "kapp/$service:kind" "$MICRO" > /dev/null
  done
  echo "Building web-admin..."
  docker build -q -f "$ROOT/app/frontend/web-admin/Dockerfile" -t kapp/web-admin:kind "$ROOT" > /dev/null
fi

if ! kind get clusters 2> /dev/null | grep -qx "$CLUSTER"; then
  kind create cluster --config "$K8S/kind-config.yaml"
fi
# Every command names the context, so that nothing here can ever reach another cluster.
kc() { kubectl --context "kind-$CLUSTER" "$@"; }

echo "Loading the images into the cluster..."
for service in "${JVM_SERVICES[@]}" web-admin; do
  kind load docker-image "kapp/$service:kind" --name "$CLUSTER" > /dev/null 2>&1 \
    || { echo "Could not load kapp/$service:kind. Is it built?" >&2; exit 1; }
done

if [ ! -f "$ENV_FILE" ]; then
  echo "Writing deploy/k8s/.env.local: secrets generated on this computer, for this cluster alone."
  (umask 077; bash "$ROOT/scripts/generate-dev-secrets.sh" --local-db k8s > "$ENV_FILE" 2> /dev/null)
  bash "$ROOT/scripts/generate-jwt-keys.sh" "$ENV_FILE" > /dev/null
fi

# KEY=value lines for the named variables. The file is sourced, not read by kubectl, because it quotes
# its values and kubectl would keep the quotes.
lines() {
  (
    set -a; . "$ENV_FILE"; set +a
    for key in "$@"; do
      [ -n "${!key:-}" ] || { echo "$key is empty in $ENV_FILE. Delete the file and run again." >&2; exit 1; }
      printf '%s=%s\n' "$key" "${!key}"
    done
  )
}
apply_secret() { # <name> <keys...>
  local name=$1
  shift
  # Checked first, values thrown away: a failure inside the pipe would leave a Secret with keys missing.
  lines "$@" > /dev/null
  kc create secret generic "$name" -n kapp --from-env-file=<(lines "$@") --dry-run=client -o yaml \
    | kc apply -f - > /dev/null
}
apply_files() { # <configmap> <file>
  kc create configmap "$1" -n kapp --from-file="$2" --dry-run=client -o yaml | kc apply -f - > /dev/null
}

kc apply -f "$K8S/base/namespace.yaml" > /dev/null
apply_secret kapp-secrets MONGO_{AUTH,USER,SEMAPHORE,MAP,NOTIFICATION,LOST_AND_FOUND,REPORT}_URI \
  KAPP_INTERNAL_TOKEN KAPP_LOST_AND_FOUND_CODE_SECRET KAPP_JWT_PRIVATE_KEY KAPP_JWT_PUBLIC_KEY
apply_secret kapp-mongo MONGO_ROOT_USER MONGO_ROOT_PASSWORD \
  MONGO_{AUTH,USER,SEMAPHORE,MAP,NOTIFICATION,LOST_AND_FOUND,REPORT}_PASSWORD
apply_files kapp-mongo-init "$MICRO/mongo-init/rs-init.js"
apply_files kapp-fake-oidc "$MICRO/fake-oidc/config.json"

# A second run with rebuilt images keeps the tag "kind", so Kubernetes would not notice on its own.
existing=$(kc get deployment -n kapp -o name)
kc apply -k "$K8S/local" > /dev/null
if [ -n "$existing" ]; then
  kc rollout restart deployment -n kapp > /dev/null
fi

echo "Waiting for everything to be ready (the first time takes several minutes)..."
kc rollout status statefulset/mongo -n kapp --timeout=10m
for deployment in fake-oidc "${JVM_SERVICES[@]}" web-admin; do
  kc rollout status "deployment/$deployment" -n kapp --timeout=10m
done

kc get pods -n kapp
cat <<DONE

KApp is running on Kubernetes.

  API (gateway)    http://localhost:8080
  Admin portal     http://localhost:4300
  Fake sign-in     http://localhost:8090/kapp   (estudiante, profesor or administrativo, no password)

Stop and delete it with: scripts/k8s-down.sh
DONE
