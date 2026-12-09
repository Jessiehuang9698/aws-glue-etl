# IAM policies

The shared Terraform root consumes three managed-policy templates:

- `runtime-storage-policy.json.tftpl`
- `runtime-glue-policy.json.tftpl`
- `runtime-workflow-policy.json.tftpl`

Runtime permissions use managed policies because IAM limits the aggregate size
of all inline policies on a role to 10,240 bytes. The migrated legacy inline
policy remains intentionally small during the transition.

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

DEV retains the existing physical publisher role and inline-policy names during
the shared-root migration to avoid unnecessary IAM replacement. Their Terraform
resource addresses and permissions are generic even though the legacy AWS names
still contain `atlas`.