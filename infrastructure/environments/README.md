# Environment configuration

DEV and PROD use the same Terraform code in `infrastructure/terraform`.

DEV initialization and planning:

```powershell
terraform init -reconfigure -backend-config=backend-dev.hcl
terraform plan -var-file=dev.tfvars
```

PROD is initialized and deployed only by the protected GitHub Actions workflow:

```powershell
terraform init -reconfigure -backend-config=backend-prod.hcl
terraform plan -var-file=prod.tfvars
```

Do not run a production apply locally. Review the production state migration
from the former per-dataset workflows before the first shared-root deployment.

The old roots used different Terraform addresses for the same DQ script object,
so this one migration cannot be represented by a shared `moved` block. After
initializing the correct backend and before planning, run exactly one command:

DEV:

```powershell
terraform state mv aws_s3_object.atlas_dq_script aws_s3_object.std_dq_script
```

PROD, through the protected deployment workflow:

```powershell
terraform state mv aws_s3_object.std_quality_script aws_s3_object.std_dq_script
```

Inspect `terraform state list` before running either command. Never run both
commands against the same state.