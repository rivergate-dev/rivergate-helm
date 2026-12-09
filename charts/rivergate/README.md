# Rivergate application chart

This chart deploys the Rivergate API, background worker, migration job, and authenticated dashboard. It is separate from the `rivergate-operator` chart. PostgreSQL, Redis, TLS, and key material are supplied by the operator; the chart does not create them or place credentials in Helm values.

## Required preparation

1. Publish versioned application and dashboard images. The API image contains `rivergate-api`, `rivergate-worker`, `rivergate-migrate`, and `rivergate-platform-restore`; the dashboard image is built from `rivergate/dashboard/Dockerfile`.
2. Provision PostgreSQL and Redis. Rivergate is configured for PostgreSQL `verify-full` and Redis TLS by default.
3. Create a Kubernetes Secret named by `database.existingSecret`, with runtime `username`/`password` and a separately privileged migration `migration_username`/`migration_password`.
4. Create the Redis Secret named by `redis.existingSecret` with its configured password key.
5. For local root-key custody, create the root-key Secret named by `keyMaterial.rootKeySecret`. It must contain the active marker and versioned root-key files expected by Rivergate. To use AWS KMS, Google Cloud KMS or Azure Key Vault, configure `rootKey.provider`, `rootKey.keyID`, `rootKey.keyVersion`, and any retained references instead; grant access to the API and worker service accounts through their cloud workload identity annotations. Provider credentials do not belong in Helm values.
6. Create the audit signing Secret named by `keyMaterial.auditSigningKeySecret` with the configured key name. Keep signing-key recovery material separately protected.
7. Set `publicURL`, database/Redis hosts, image tags, TLS ingress settings, and any exact dynamic-credential `host:port` allowlist entries for the deployment.

New secret versions use hybrid ANUBIS envelope encryption by default. Set `anubisCryptoMode` to `classical`, `post-quantum` or `hybrid` to select the mode for new writes; every version stores its own algorithm metadata, so key rotation and reads continue to honor the mode used when it was encrypted.

Do not pass passwords, root keys, or audit signing keys through `--set`, values files, ConfigMaps, or source control. Use Kubernetes Secret encryption at rest or an external secret/CSI provider. Root and signing-key Secret volumes are mounted only into non-root init containers, which copy the files into memory-backed volumes with the owner-only permissions required by Rivergate. The resulting root-key directory is mounted read-only to API and worker; the dashboard, migration job, and Operator do not receive root keys. The audit signing key is mounted read-only to the worker only. API, worker, migration, and dashboard use separate service accounts with Kubernetes API token automount disabled.

For cloud root KMS providers, configure `rootKey.serviceAccountAnnotations` with the workload identity annotations required by your cluster and provider. `rootKey.retainedKeys` is serialized to `ROOT_KMS_RETAINED_KEYS`; retain old provider key references until all wrapped child keys have been rewrapped and recovery copies no longer need them. Follow the core [external root KMS guide](../../rivergate/docs/operations/external-root-kms.md) for AWS, Google Cloud and Azure permissions and identity setup.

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

## Optional platform recovery storage

Platform recovery backups are disabled by default and separate from OSIRIS organization observability. To enable them:

1. Create a dedicated 32-byte random key and store it in a Kubernetes Secret, with Kubernetes Secret encryption at rest enabled. Do not pass it through Helm values:

   ```sh
   openssl rand -out /tmp/rivergate-platform-backup-key 32
   kubectl -n rivergate create secret generic rivergate-platform-backup-key \
     --from-file=backup_key=/tmp/rivergate-platform-backup-key
   rm /tmp/rivergate-platform-backup-key
   ```

2. Configure a persistent storage class that supports `ReadWriteMany`, or provide an existing claim with read/write access to all API and worker Pods. The chart creates a PVC using the configured access modes when `existingClaim` is empty.
3. Enable backups and configure the key Secret and schedule:

   ```yaml
   platform:
     backup:
       enabled: true
       keySecret: rivergate-platform-backup-key
       keyName: backup_key
       interval: 24h
       retention: 14
       existingClaim: "" # or the name of a pre-provisioned RWX claim
       restoreDatabase: "" # optional empty rivergate_restore_* database
   ```

The API and worker Pods copy the mounted key into a memory-backed volume with mode `0600` and share the private backup directory. If `restoreDatabase` is set, provision an isolated empty database created from `template0` and grant the runtime role object-creation rights there. Backups include encrypted PostgreSQL and sanitized configuration snapshots; root and audit signing key bytes remain separately held. The chart does not replicate backups to another failure domain or provide object storage.

## Current support boundary

This chart is an initial deployment package, not a production-readiness claim. It can configure encrypted platform filesystem backups and isolated restore checks, but it does not provide cross-region replication, object-storage backup targets, external database/Redis failover, WORM audit export or notification delivery. Schema upgrade compatibility, network egress policy, metrics access, workload sizing, backup custody and recovery procedures must be reviewed and exercised for the target cluster before production use. The chart does not install the Kubernetes Operator.
