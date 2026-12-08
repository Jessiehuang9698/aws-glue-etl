# IAM policies

`runtime-policy.json.tftpl` is consumed by the shared Terraform root.

`dev-runtime-policy.json` and `prod-runtime-policy.json` are rendered copies for
manual AWS IAM updates and review. Deployment policies are kept in this folder
for the same reason. Terraform remains the source of truth for application
resources; manual policy installation must use the matching environment file.

Never attach a DEV policy to a PROD role or a PROD policy to a DEV role.

The PROD policy snapshots are intentionally transition-safe: they include both
the existing `artifacts/glue/` paths and the new shared-root `scripts/` paths,
plus both the old per-dataset workflows and the new shared workflows. Remove the
legacy permissions only after the shared production deployment is validated and
the old resources are retired through a separate reviewed change.