# KApp on Kubernetes

The same containers Docker Compose runs, as Kubernetes objects. Today there is one environment, **local**
(a [kind](https://kind.sigs.k8s.io) cluster on one computer); production waits for the university's decision
on a server (#59). The guide for learning it, in Spanish, is [docs/KUBERNETES-GUIA.md](../../docs/KUBERNETES-GUIA.md).

## Run it

Needs Docker with at least 6 GB of memory, `kind`, `kubectl` and `openssl`. Stop the Compose stack first: both
use the ports 8080, 8090 and 4300.

```bash
scripts/k8s-up.sh      # cluster, images, secrets, everything. Several minutes the first time
scripts/k8s-down.sh    # deletes the cluster, its database and its generated secrets
```

To walk the journeys against it:

```bash
cd app/backend/microservices
KAPP_E2E_ENV="$PWD/../../../deploy/k8s/.env.local" \
  ./mvnw -B -f ../e2e/pom.xml test -Dtest='*JourneyTest,OwnershipTest,AccessRulesTest'
```

The rest of `app/backend/e2e` tests the public edge and Compose's network, which this cluster does not have.

## What is here

| Path | Holds |
|---|---|
| `base/` | A Deployment and a Service per microservice and for the portal. No database, no secrets, nothing published |
| `base/jvm.yaml` | What the nine JVM services share: probes, memory, security and configuration |
| `local/` | MongoDB (replica set, one account per service), the fake Microsoft sign-in and the published ports |
| `kind-config.yaml` | The one-node cluster and the ports it opens on `127.0.0.1` |

Secrets never live in a manifest: `k8s-up.sh` generates them into `deploy/k8s/.env.local` (ignored by git) and
creates the `kapp-secrets` and `kapp-mongo` Secrets from it.

## Limits

- **Local only.** The fake sign-in lets anybody in by typing a name. It never goes into an overlay with real data.
- One replica of each. `semaphore`, `schedule` and `map` keep no session and can be scaled; `api-gateway`
  counts its rate limits in memory and `auth-service`'s limits assume one instance.
- No TLS, Ingress, NetworkPolicy, backups or the public edge (`app/backend/edge`). They belong to the
  production overlay, and depend on the server.
