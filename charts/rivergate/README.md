# Rivergate application chart

This chart deploys the Rivergate API, background worker, migration job, and authenticated dashboard. It is separate from the `rivergate-operator` chart. PostgreSQL, Redis, TLS, and key material are supplied by the operator; the chart does not create them or place credentials in Helm values.

## Required preparation

1. Publish versioned application and dashboard images. The API image must contain `rivergate-server`, `rivergate-worker`, and `rivergate-migrate`; the dashboard image is built from `rivergate/dashboard/Dockerfile`.
2. Provision PostgreSQL and Redis. Rivergate is configured for PostgreSQL `verify-full` and Redis TLS by default.
3. Create a Kubernetes Secret named by `database.existingSecret`, with runtime `username`/`password` and a separately privileged migration `migration_username`/`migration_password`.
4. Create the Redis Secret named by `redis.existingSecret` with its configured password key.
5. Create the root-key Secret named by `keyMaterial.rootKeySecret`. It must contain the exact active marker and versioned root-key files expected by Rivergate's local key provider.
6. Create the audit signing Secret named by `keyMaterial.auditSigningKeySecret` with the configured key name. Keep signing-key recovery material separately protected.
7. Set `publicURL`, database/Redis hosts, image tags, TLS ingress settings, and any exact dynamic-credential `host:port` allowlist entries for the deployment.

Do not pass passwords, root keys, or audit signing keys through `--set`, values files, ConfigMaps, or source control. Use Kubernetes Secret encryption at rest or an external secret/CSI provider. Root and signing-key Secret volumes are mounted only into non-root init containers, which copy the files into memory-backed volumes with the owner-only permissions required by Rivergate. The resulting root-key directory is mounted read-only to API and worker; the dashboard, migration job, and Operator do not receive root keys. The audit signing key is mounted read-only to the worker only. API, worker, migration, and dashboard use separate service accounts with Kubernetes API token automount disabled.

## Install

```sh
helm upgrade --install rivergate ./charts/rivergate \
  --namespace rivergate --create-namespace \
  --set publicURL=https://rivergate.example.com \
  --set ingress.enabled=true \
  --set ingress.host=rivergate.example.com \
  --set ingress.tls.secretName=rivergate-tls
```

The migration job runs as a Helm pre-install/pre-upgrade hook and uses the separately configured migration database user. Review database grants before deployment. Schema rollback is not automatic; take a verified database backup and root-key recovery copy before upgrades. Use a database migration user only for this job and a restricted runtime user for API/worker. The current application does not yet install database grants or RLS policies automatically.

When rotating the active root key, preserve all old versions required to unwrap stored keys, update the root-key Secret, and roll both API and worker Pods. The chart's init copy is a snapshot for each Pod; Secret updates do not refresh its memory-backed key directory.

The dashboard image is built with `docker build -t rivergate-dashboard:dev ./rivergate/dashboard`. It serves static files and proxies `/api`, `/auth`, and `/health` to the internal API service, keeping browser sessions same-origin. Ingress TLS must terminate at the configured public URL. The API requires HTTPS for `worker.healthURL`; the worker health listener itself is plain HTTP, so leave this value empty unless an internal TLS proxy is configured. Do not expose the API, worker health, or metrics Services publicly. Metrics Services are ClusterIP and should be scraped only from an authorized monitoring namespace.

## Current support boundary

This chart is an initial deployment package, not a production-readiness claim. `helm lint` and `helm template` passed on 2026-12-05; no live Kubernetes installation has been exercised yet. External database/Redis failover, backup/restore, schema upgrade compatibility, network egress policy, metrics access policy, workload resource sizing, and recovery procedures must be reviewed and exercised for the target cluster before production use. It does not provision PostgreSQL/Redis, configure WORM audit export or notifications, or install the Kubernetes Operator.
