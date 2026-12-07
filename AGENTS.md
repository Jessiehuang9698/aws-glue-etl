# AGENTS.md — AWS Glue ETL Project

## 1. Project Overview

This repository implements an AWS data lake and ETL platform using:

- AWS Glue and PySpark
- Amazon S3
- AWS Glue Data Catalog
- Amazon Athena
- AWS Step Functions
- Terraform
- GitHub Actions

The project demonstrates production-style data engineering practices:

- Multi-layer data lake architecture.
- Reusable PySpark ETL frameworks.
- Metadata-driven pipeline execution.
- Source-specific file parsing.
- Data quality validation and quarantine handling.
- Curated dimensional data models.
- Workflow orchestration.
- Infrastructure as Code.
- DEV and PROD environment isolation.
- CI/CD deployment.

The platform processes broker-related source datasets and builds standardized and curated data products.

### Primary objectives

1. Build a reliable Raw → Standardized → Curated data lake.
2. Support multiple source formats and ingestion patterns.
3. Reuse common ETL components.
4. Keep business transformation logic understandable.
5. Validate data before accepting it into the Standardized or Curated layer.
6. Support fast development without affecting production.
7. Make infrastructure and deployments reproducible.

---

## 2. AWS Environment

### 2.1 AWS account

| Setting | Value |
|---|---|
| AWS Account ID | `730335571595` |
| AWS Region | `ca-central-1` |
| Existing PROD S3 data lake bucket | `broker-730335571595-ca-central-1-an` |
| Proposed DEV S3 data lake bucket | `dev-broker-730335571595-ca-central-1-an` |
| Repository | `aws-glue-etl` |

Keep the existing PROD bucket and its contents unchanged. DEV must use a physically separate bucket in the same account and region. The proposed name uses the `dev-` prefix rather than `dev_` because S3 bucket names cannot contain underscores. Confirm name availability and ownership before provisioning; never fall back to PROD.

### 2.2 Data lake architecture

The data lake has three primary layers:

| Layer | Purpose |
|---|---|
| Raw | Original source data, preserved with minimal modification |
| Standardized | Parsed, cleaned, normalized and validated data |
| Curated | Business-ready datasets and dimensional models |

Additional prefixes support configuration, quarantine, scripts and Athena query results.

There is currently **no staging layer** in this project design.

### 2.3 Production S3 prefixes

Production resources retain their existing names.

```text
s3://broker-730335571595-ca-central-1-an/
│
├── raw/
├── std/
├── cur/
├── quarantine/
├── config/
├── scripts/
└── athena_results/
```

Check the existing Athena result configuration before creating or changing its prefix.

### 2.4 Development S3 prefixes

Use the same relative keys and subfolders as PROD in the dedicated DEV bucket.

```text
s3://dev-broker-730335571595-ca-central-1-an/
│
├── raw/
├── std/
├── cur/
├── quarantine/
├── config/
├── scripts/
└── athena_results/
```

For example, `raw/beacon_brokerages/beacon_brokerages.csv` has the same key in both environments; only the bucket differs. DEV scripts use `scripts/`, configuration uses `config/`, and the DEV Athena workgroup writes to `athena_results/` in the DEV bucket. No separate staging layer is introduced.

Scope DEV roles to the DEV bucket ARN and its object ARNs. Do not grant access to the PROD bucket or its objects. Separate buckets do not isolate a root or administrator identity.

---

## 3. Branch-Based Environment Strategy

Environment selection is based on the Git branch.

| Git branch | Environment | Naming |
|---|---|---|
| `main` | PROD | Existing production names |
| Any other branch | DEV | Non-S3 resource names use `dev_` where supported; S3 uses the dedicated DEV bucket and unchanged relative keys |

Examples:

| Resource | DEV | PROD |
|---|---|---|
| Glue Raw DB | `dev_broker_raw_db` | `broker_raw_db` |
| Glue Standardized DB | `dev_broker_std_db` | `broker_std_db` |
| Glue Curated DB | `dev_broker_cur_db` | `broker_cur_db` |
| Glue job | `dev_std_beacon` | `std_beacon` |
| Glue crawler | `dev_raw_beacon_crawler` | `raw_beacon_crawler` |
| Runtime role | `dev_broker_etl_runtime` | `broker_etl_runtime` |
| Deployment role | `dev_broker_etl_deploy` | `broker_etl_deploy` |
| Athena workgroup | `dev_broker_workgroup` | `broker_workgroup` |
| Step Functions | `dev_broker_etl_workflow` | `broker_etl_workflow` |

Production names must remain unchanged.

Do not introduce `prod_` prefixes into production resources.

### 3.1 Branch rules

- Any branch other than `main` is a DEV branch.
- Local development and testing must use DEV resources.
- Merge to `main` triggers the production deployment workflow.
- Production deployment must happen through GitHub Actions.
- Never deploy production infrastructure directly from a developer's local machine.
- Never use production credentials for local development.
- Check the current Git branch before making changes.
- If the branch cannot be determined, stop and ask.

### 3.2 DEV development workflow

DEV should be quick to deploy and test.

For a PySpark script-only change:

1. Edit the script in VS Code.
2. Run local checks where possible.
3. Upload the script to the DEV S3 scripts prefix.
4. Start the corresponding DEV Glue job.
5. Inspect CloudWatch logs.
6. Query DEV output using Athena.
7. Fix and repeat.

Do not run Terraform apply for every PySpark script change.

Use Terraform when infrastructure or Glue job configuration changes are required.

### 3.3 Production workflow

Production deployment must follow this process:

1. Complete development and testing in DEV.
2. Commit changes to a feature branch.
3. Create a pull request to `main`.
4. Review code and configuration changes.
5. Merge the approved pull request.
6. GitHub Actions deploys production resources.
7. Validate deployment and pipeline execution.

Use a GitHub Environment with approval protection for production deployment.

---

## 4. IAM Roles and Security

Separate deployment permissions from runtime permissions.

### 4.1 DEV roles

| Role | Responsibility |
|---|---|
| `dev_broker_etl_deploy` | Deploy DEV infrastructure and application artifacts |
| `dev_broker_etl_runtime` | Execute DEV Glue jobs and workflows |

### 4.2 PROD roles

| Role | Responsibility |
|---|---|
| `broker_etl_deploy` | Deploy production infrastructure and application artifacts |
| `broker_etl_runtime` | Execute production Glue jobs and workflows |

### 4.3 IAM isolation requirements

The DEV deployment and runtime roles must not have access to:

- The production S3 bucket and all objects in it.
- Production Glue databases and tables.
- Production Glue jobs and crawlers.
- Production Athena workgroups and query results.
- Production Step Functions resources.
- Production deployment role assumption.

The PROD roles must have only the permissions needed for production deployment or execution.

Do not use broad `AdministratorAccess` policies for application roles.

### 4.4 GitHub Actions authentication

Production deployment should use AWS IAM OIDC federation.

Requirements:

- Do not store long-lived AWS access keys in GitHub.
- Restrict the OIDC trust policy to the correct GitHub repository.
- Restrict production deployment trust to the `main` branch and intended GitHub Environment.
- Use GitHub Environment approval for production deployment.

Never expose AWS credentials, tokens, passwords or secrets in source code, logs or configuration files.

---

## 5. Terraform and Infrastructure Management

Terraform is the source of truth for infrastructure.

### 5.1 Terraform responsibilities

Manage the following resources through Terraform:

- Glue Catalog databases.
- S3 folder marker objects where required.
- IAM roles and policies.
- Glue jobs.
- Glue crawlers.
- Athena workgroups.
- Step Functions state machines.
- CloudWatch log groups and related infrastructure.
- Other required AWS resources.

Do not manually create Terraform-managed resources in the AWS Console unless explicitly instructed.

Do not manually delete Terraform-managed resources from the console.

### 5.2 Environment-specific variables

Use separate environment configuration files.

```text
infrastructure/terraform/
├── dev.tfvars
├── prod.tfvars
├── variables.tf
├── providers.tf
├── versions.tf
├── locals.tf
├── outputs.tf
├── s3.tf
├── glue.tf
├── iam.tf
├── athena.tf
└── step_functions.tf
```

Use Terraform variables for:

- Environment name.
- S3 bucket name.
- S3 prefixes.
- Glue database names.
- Resource naming.
- Glue job configuration.
- IAM role ARNs and names.
- Athena workgroup configuration.

Example DEV configuration:

```hcl
environment = "dev"

data_bucket_name = "dev-broker-730335571595-ca-central-1-an"

glue_database_names = {
  raw = "dev_broker_raw_db"
  std = "dev_broker_std_db"
  cur = "dev_broker_cur_db"
}

s3_prefixes = {
  raw            = "raw/"
  std            = "std/"
  cur            = "cur/"
  quarantine     = "quarantine/"
  config         = "config/"
  scripts        = "scripts/"
  athena_results = "athena_results/"
}
```

Example PROD configuration:

```hcl
environment = "prod"

data_bucket_name = "broker-730335571595-ca-central-1-an"

glue_database_names = {
  raw = "broker_raw_db"
  std = "broker_std_db"
  cur = "broker_cur_db"
}

s3_prefixes = {
  raw            = "raw/"
  std            = "std/"
  cur            = "cur/"
  quarantine     = "quarantine/"
  config         = "config/"
  scripts        = "scripts/"
  athena_results = "athena_results/"
}
```

Check the existing production Athena result configuration before changing it.

Validate the environment variable so that only `dev` and `prod` are accepted.

Terraform configuration must not silently fall back to production when an environment is missing. Reject a DEV plan that targets the PROD bucket, even for marker objects. The earlier shared-bucket DEV foundation must be revised before apply.

### 5.3 Resource naming

Use a shared naming convention.

```hcl
locals {
  resource_prefix = var.environment == "dev" ? "dev_" : ""
}
```

Use `dev_` for non-S3 DEV resource names where supported. Do not prepend it to bucket-relative keys or derive the bucket name from this prefix.

Production names must remain unchanged.

Do not hardcode environment-specific resource names throughout the Terraform code.

### 5.4 Terraform state separation

DEV and PROD must use separate Terraform states.

Example state keys:

```text
aws-glue-etl/dev/terraform.tfstate
aws-glue-etl/prod/terraform.tfstate
```

Use a dedicated Terraform state backend with state locking.

Do not use either data lake bucket as the Terraform state bucket unless explicitly approved and properly secured.

Do not rely on Terraform workspaces alone for security isolation.

Separate state files, IAM permissions and deployment workflows must work together.

### 5.5 Existing Terraform resources and state

Before changing Terraform resource definitions:

1. Inspect the existing Terraform configuration.
2. Inspect the current state.
3. Identify existing resource addresses.
4. Understand whether a change causes resource replacement.
5. Preserve existing production resources and state.

Do not blindly refactor resource addresses.

Do not import resources that do not exist.

Do not recreate the existing S3 bucket.

If a Terraform change could destroy or replace production resources, stop and explain the impact before proceeding.

### 5.6 Terraform execution rules

For DEV:

```powershell
terraform fmt
terraform validate
terraform plan -var-file=dev.tfvars
```

Review the complete plan before applying.

Only apply after the user explicitly approves.

For PROD, use GitHub Actions and the production state/configuration.

Never execute production apply locally.

A normal infrastructure change should not modify or destroy unrelated resources.

---

## 6. S3 Data Lake Design

### 6.1 Raw layer

Purpose:

- Preserve source data.
- Keep original file formats where practical.
- Maintain source traceability.
- Support reprocessing.
- Avoid business transformations.

Raw data should be immutable whenever possible.

Recommended structure:

```text
raw/
├── beacon/
├── atlas/
├── brokertrack/
└── broker_contacts/
```

DEV uses the corresponding `raw/` prefix.

### 6.2 Standardized layer

Purpose:

- Parse source files.
- Normalize column names and data types.
- Standardize dates and codes.
- Apply technical data quality checks.
- Produce queryable Parquet datasets.
- Preserve source traceability.

Recommended structure:

```text
std/
├── beacon/
├── atlas/
├── brokertrack/
└── broker_contacts/
```

DEV uses `std/`.

### 6.3 Curated layer

Purpose:

- Integrate standardized datasets.
- Apply business rules.
- Create dimensional models.
- Provide business-ready data products.

Recommended structure:

```text
cur/
├── dim_broker/
├── dim_broker_contact/
└── fact_broker_status/
```

DEV uses `cur/`.

### 6.4 Quarantine layer

Purpose:

- Isolate invalid records or files.
- Preserve rejected data for investigation.
- Store rejection reasons and processing metadata.
- Support controlled reprocessing.

Recommended structure:

```text
quarantine/
├── beacon/
├── atlas/
├── brokertrack/
└── broker_contacts/
```

DEV uses `quarantine/`.

Never silently discard rejected records.

### 6.5 Configuration and scripts

Store version-controlled configuration in GitHub.

Deploy configuration to the environment-specific S3 config prefix.

Store Glue scripts in the environment-specific scripts prefix.

Do not allow a DEV job to load production configuration or scripts.

---

## 7. Glue Data Catalog

Maintain separate Glue databases for each environment.

### PROD databases

```text
broker_raw_db
broker_std_db
broker_cur_db
```

### DEV databases

```text
dev_broker_raw_db
dev_broker_std_db
dev_broker_cur_db
```

Use the following mapping:

| Layer | Database |
|---|---|
| Raw | `broker_raw_db` |
| Standardized | `broker_std_db` |
| Curated | `broker_cur_db` |

DEV uses the same names with the `dev_` prefix.

Use crawlers or explicit table definitions to update the catalog.

Do not assume Glue Catalog enforces primary keys or foreign keys. Implement data quality checks in the ETL process.

Avoid unnecessary crawler runs. Run the Standardized crawler after successful DQ validation and publication.

---

## 8. Standardized ETL Framework

The Standardized layer supports two processing scenarios.

The current design does not use a staging layer.

### 8.1 Scenario A — Standard file formats

For ordinary CSV or other supported formats:

```text
Raw S3
  ↓
Raw Glue Crawler
  ↓
Raw Glue Catalog
  ↓
std_etl
  ↓
std_dq
  ├── PASS → Standardized S3
  └── FAIL → Quarantine / Fail pipeline
  ↓
Standardized Glue Crawler
  ↓
Standardized Glue Catalog
```

The framework should handle common processing tasks:

- Read source data.
- Validate required columns.
- Rename columns.
- Cast data types.
- Normalize strings.
- Parse dates.
- Apply configured transformations.
- Add audit metadata.
- Run data quality checks.
- Write valid and rejected records.
- Publish successful output.

### 8.2 Scenario B — Non-standard file formats

Some sources require source-specific parsing.

Examples:

- Fixed-width TXT files.
- Files with metadata rows before the header.
- Files with trailer records.
- Files with unusual date formats.
- Files with source-specific layouts.

Processing:

```text
Raw S3
  ↓
Source-specific Parser
  ↓
std_dq
  ├── PASS → Standardized S3
  └── FAIL → Quarantine / Fail pipeline
  ↓
Standardized Glue Crawler
  ↓
Standardized Glue Catalog
```

Use dedicated parser modules for non-standard sources.

Do not force every source into one generic parser.

### 8.3 Shared framework principle

Both scenarios should reuse common framework components.

Recommended components:

```text
glue/
├── framework/
│   ├── config_loader.py
│   ├── source_reader.py
│   ├── transformation_engine.py
│   ├── schema_validator.py
│   ├── data_quality.py
│   ├── quarantine.py
│   ├── publisher.py
│   └── audit_logger.py
│
├── parsers/
│   ├── atlas_fixed_width_parser.py
│   └── broker_contacts_parser.py
│
└── jobs/
    └── standardized/
        ├── std_beacon.py
        ├── std_atlas.py
        ├── std_brokertrack.py
        └── std_broker_contacts.py
```

Keep the shared framework generic and source-specific logic explicit.

Avoid building a complex transformation engine that hides business rules.

### 8.4 ETL and DQ separation

Keep ETL and DQ as logically separate steps.

**std_etl responsibilities:**

- Read Raw data.
- Parse and transform source data.
- Normalize column names and data types.
- Add audit metadata.
- Produce the transformed dataset for DQ validation.

**std_dq responsibilities:**

- Validate required fields.
- Check data types and formats.
- Check primary keys and duplicates.
- Check record counts where applicable.
- Identify invalid records.
- Produce a DQ result.
- Determine whether the dataset can be accepted.

The workflow must only treat a dataset as successfully published after DQ passes.

For the initial implementation, keep the architecture simple. Do not introduce a separate staging layer or additional publication infrastructure unless a future requirement justifies it.

If ETL writes directly to the final Standardized S3 location before DQ, ensure failed output cannot be mistaken for valid published data. Consider using a controlled write/publish step or a run-specific output location if needed.

---

## 9. Metadata-Driven Configuration

Use YAML configuration to describe datasets and pipeline behavior.

Configuration should be the source of truth for:

- Dataset name.
- Source format.
- Source location.
- Input database and table.
- Parser selection.
- Output database and table.
- Output location.
- Output format.
- Data quality ruleset.
- Primary key or business key.
- Enabled/disabled status.
- Pipeline scenario.
- Job name and other runtime settings where appropriate.

Example:

```yaml
version: 1

datasets:
  beacon:
    enabled: true

    source:
      format: csv
      header: true
      delimiter: ","

    pipeline:
      scenario: standard
      etl_job: std_beacon
      dq_job: std_dq

    input:
      database: broker_raw_db
      table: raw_beacon

    output:
      database: broker_std_db
      table: std_beacon
      path: s3://broker-730335571595-ca-central-1-an/std/beacon/
      format: parquet

    data_quality:
      ruleset: dq_beacon
      primary_key:
        - brk_id
      fail_on_error: true
```

Example non-standard dataset:

```yaml
datasets:
  atlas_broker_master:
    enabled: true

    source:
      format: fixed_width

    pipeline:
      scenario: non_standard
      parser: atlas_fixed_width_parser
      etl_job: std_atlas
      dq_job: std_dq

    output:
      database: broker_std_db
      table: std_atlas_broker_master
      format: parquet

    data_quality:
      ruleset: dq_atlas_broker_master
      primary_key:
        - broker_code
        - effective_date
      fail_on_error: true
```

Use environment-specific configuration values or environment-aware configuration resolution.

Do not hardcode production S3 paths in scripts.

Validate configuration before running a job.

The configuration loader must reject:

- Missing required fields.
- Unsupported source formats.
- Invalid parser names.
- Invalid output locations.
- Unknown environment values.
- Invalid DQ rule references.

Configuration must not contain credentials or secrets.

---

## 10. Data Quality Framework

Data quality is a core part of the ETL process.

### 10.1 Standardized data quality

Standardized DQ focuses on technical and source-level quality:

- Required columns exist.
- Required fields are not null.
- Data types are valid.
- Date formats are valid.
- Primary keys are not null.
- Duplicate keys are identified.
- Records follow source layout rules.
- Invalid records are identified and handled.
- Row counts are recorded.

### 10.2 Curated data quality

Curated DQ focuses on business integrity:

- Business keys are valid.
- Relationships between dimensions and facts are valid.
- Referential integrity is checked.
- Business rules are satisfied.
- Duplicate business entities are identified.
- Effective-date logic is correct.
- Aggregations reconcile with source data.

### 10.3 DQ execution and acceptance

The Standardized workflow must follow this sequence:

1. Read Raw data.
2. Execute `std_etl`.
3. Execute `std_dq`.
4. Record DQ results.
5. If critical checks pass, accept and publish the dataset to Standardized S3.
6. If checks fail, quarantine rejected data where appropriate and fail the pipeline when required.
7. Run the Standardized crawler after successful publication.

Do not treat an S3 prefix rename as an atomic transaction.

Do not mark failed data as successfully published.

### 10.4 DQ result metadata

Capture:

- Dataset name.
- Environment.
- Run ID.
- Execution timestamp.
- Rule name.
- Rule result.
- Total records.
- Valid records.
- Rejected records.
- Error details.
- Source file name.
- Processing job name.

### 10.5 Failure policy

Distinguish between record-level and dataset-level failures.

Record-level errors may be quarantined if the configured policy allows processing to continue.

Critical failures must stop publication.

Examples:

- Missing required source file.
- Unexpected source schema.
- Invalid primary key structure.
- Critical record count mismatch.
- Failed mandatory business rule.

Do not blindly retry a failed job without understanding the root cause.

---

## 11. Source Dataset Specifications

Source-specific assumptions must be documented and kept separate from generic framework logic.

Do not silently change source layouts or business mappings.

If a business rule is uncertain, document the assumption and request confirmation.

### 11.1 Beacon

Known fields include:

```text
brk_id
legal_name
trade_name
parent_brk_id
status
start_date
end_date
address_1
city
province
licence_no
language
legacy_code
postal_code
```

Important handling:

- Preserve broker IDs and postal codes as strings.
- Normalize column names.
- Trim unnecessary whitespace.
- Handle date formats carefully.
- Source dates are mostly `dd/MM/yyyy`, but some values use `MM/dd/yyyy`.
- Use safe date parsing such as `try_to_date` or equivalent Spark parsing logic.
- Ambiguous dates require source-owner confirmation.
- Province derivation from `licence_no` must be confirmed before being treated as a business rule.
- Confirm the grain of `brk_id` before enforcing uniqueness.

### 11.2 Atlas fixed-width TXT

Known file layout:

- 29 lines in the sample.
- 28 broker records.
- One trailer record beginning with `999999`.
- Each line contains 88 characters.

Field positions:

| Field | Start | End | Length |
|---|---:|---:|---:|
| BROKER_CODE | 1 | 6 | 6 |
| BROKERAGE_NAME | 7 | 46 | 40 |
| GROUP_CODE | 47 | 52 | 6 |
| STATUS | 53 | 53 | 1 |
| EFF_DT | 54 | 61 | 8 |
| TERM_DT | 62 | 69 | 8 |
| PROV | 70 | 71 | 2 |
| POSTAL | 72 | 77 | 6 |
| PHONE | 78 | 87 | 10 |
| LANG | 88 | 88 | 1 |

Implementation requirements:

- Parse by fixed positions.
- Exclude the trailer record.
- Validate record length.
- Preserve broker codes, postal codes and phone numbers as strings.
- Validate date fields.
- Do not assume sentinel dates without source documentation.
- Record invalid lines and their rejection reasons.

### 11.3 BrokerTrack

Known fields:

```text
brokerno
broker_name
contactname
email
phone
activeflag
start_date
```

Implementation requirements:

- Normalize broker number.
- Trim names and contact fields.
- Normalize email values.
- Normalize phone values without losing meaningful leading zeros.
- Parse ISO dates and formats such as `MMMM d yyyy`.
- Use safe date parsing.
- Treat active-flag mapping as a source/business rule requiring confirmation.

A possible mapping of `-1`/`Y` to ACTIVE and `0`/`N` to INACTIVE must not be treated as confirmed without validation.

### 11.4 Broker Contacts

Known sample characteristics:

- Rows 1–3 contain metadata.
- Row 4 contains the header.
- Data begins on row 5.
- Footer contains a summary such as `TOTAL CONTACTS: 22`.

Implementation requirements:

- Skip metadata rows.
- Use the correct header row.
- Exclude footer rows.
- Validate expected columns.
- Determine the correct business key before enforcing uniqueness.

---

## 12. Curated Data Model Framework

Curated processing should use a model-driven approach.

Curated transformations are more business-specific than Standardized transformations.

Do not attempt to implement all curated models through one generic transformation engine.

Use configuration to define model metadata and dependencies, and dedicated PySpark scripts for business logic.

Recommended structure:

```text
glue/
└── jobs/
    └── curated/
        ├── cur_dim_broker.py
        ├── cur_dim_broker_contact.py
        └── cur_fact_broker_status.py
```

Example configuration:

```yaml
models:
  dim_broker:
    enabled: true

    script: cur_dim_broker.py

    sources:
      - database: broker_std_db
        table: std_beacon

      - database: broker_std_db
        table: std_atlas

      - database: broker_std_db
        table: std_brokertrack

    output:
      database: broker_cur_db
      table: dim_broker
      format: parquet

    data_quality:
      ruleset: dq_dim_broker
      fail_on_error: true
```

Curated framework responsibilities:

- Load model configuration.
- Validate dependencies.
- Resolve input tables.
- Execute the model-specific transformation.
- Apply curated DQ checks.
- Publish successful output.
- Record audit metadata.

Each model script should contain readable business transformation logic.

Document business assumptions and unresolved reconciliation questions.

---

## 13. Glue Job Configuration

Manage Glue job configuration through Terraform.

Important settings include:

- Job name.
- Glue version.
- IAM runtime role.
- Script location.
- Worker type.
- Number of workers.
- Timeout.
- Maximum retries.
- Maximum concurrent runs.
- Job run queuing.
- Default arguments.
- Temporary directory.
- Environment configuration.

Use separate DEV and PROD job definitions or environment-aware Terraform resources.

Example:

```hcl
resource "aws_glue_job" "std_beacon" {
  name     = "${local.resource_prefix}std_beacon"
  role_arn = aws_iam_role.runtime.arn

  glue_version      = "5.0"
  worker_type       = "G.1X"
  number_of_workers = 2

  timeout     = 30
  max_retries = 1

  execution_property {
    max_concurrent_runs = 1
  }

  job_run_queuing_enabled = true

  command {
    name            = "glueetl"
    script_location = "s3://${var.data_bucket_name}/${var.s3_prefixes.scripts}std_beacon.py"
    python_version  = "3"
  }
}
```

This is an example only. Inspect the existing project before changing resource definitions.

Do not assume job run queuing removes AWS account or job concurrency limits.

Use appropriate worker sizes and concurrency settings based on actual workload requirements.

---

## 14. Step Functions Orchestration

Use AWS Step Functions to orchestrate multi-step workflows.

The orchestration layer should coordinate:

- Configuration loading.
- Configuration validation.
- Raw crawler execution when needed.
- Standardized ETL.
- Standardized DQ.
- Standardized crawler execution after successful publication.
- Curated model execution.
- Curated DQ.
- Failure handling.
- Notifications and audit reporting.

### 14.1 Standardized workflow

```text
Start
  ↓
Load dataset configuration
  ↓
Validate configuration
  ↓
Identify processing scenario
  ↓
Run std_etl
  ↓
Run std_dq
  ↓
DQ result
  ├── PASS → Accept/publish → Run Standardized crawler
  └── FAIL → Quarantine where appropriate → Fail workflow
  ↓
End
```

Use Map states where multiple independent datasets can run in parallel.

Control concurrency to avoid exhausting Glue capacity.

### 14.2 Curated workflow

Curated models may have dependencies.

For example:

```text
std_beacon ───────┐
std_atlas ────────┼──> dim_broker
std_brokertrack ──┘
                         ↓
                   dim_broker_contact
                         ↓
                   fact_broker_status
```

Do not run dependent models before their upstream data is ready.

Use explicit dependencies in configuration or workflow definitions.

### 14.3 Reliability

Use:

- Appropriate retry policies.
- Catch blocks.
- Timeout settings.
- Failure notifications.
- Execution IDs.
- Idempotent processing.
- Clear success and failure status.

Do not retry permanent data or schema failures indefinitely.

---

## 15. Athena and Data Investigation

Use Athena to inspect data and validate outputs.

Data engineering work requires understanding the actual data, not only the source schema.

Use Athena for:

- Source profiling.
- Row counts.
- Null analysis.
- Duplicate detection.
- Value distribution analysis.
- Standardized output validation.
- Curated model reconciliation.

Organize SQL scripts:

```text
sql/
├── profiling/
│   ├── beacon_profile.sql
│   ├── atlas_profile.sql
│   └── brokertrack_profile.sql
│
├── standardized_validation/
│   ├── beacon_validation.sql
│   └── atlas_validation.sql
│
└── curated_validation/
    └── dim_broker_validation.sql
```

Example queries:

```sql
SELECT *
FROM broker_raw_db.raw_beacon
LIMIT 100;
```

```sql
SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT brk_id) AS distinct_brokers,
    COUNT_IF(brk_id IS NULL) AS null_broker_ids
FROM broker_std_db.std_beacon;
```

```sql
SELECT
    brk_id,
    COUNT(*) AS record_count
FROM broker_std_db.std_beacon
GROUP BY brk_id
HAVING COUNT(*) > 1;
```

Use the corresponding DEV database names and DEV Athena workgroup when working on non-main branches.

Do not query production data by default during DEV testing.

---

## 16. PySpark Coding Standards

Write clear, maintainable and testable PySpark code.

Requirements:

- Use descriptive variable and function names.
- Keep functions focused on one responsibility.
- Avoid duplicated transformation logic.
- Avoid unnecessary Spark actions.
- Avoid collecting large datasets to the driver.
- Use DataFrame transformations rather than Python row-by-row processing.
- Avoid hardcoded S3 paths.
- Avoid hardcoded database and table names where configuration should be used.
- Use explicit schemas where practical.
- Handle nulls and invalid values deliberately.
- Preserve identifiers as strings where appropriate.
- Use structured logging.
- Add audit columns consistently.
- Make processing idempotent.
- Keep business rules documented.

Recommended audit columns:

```text
source_system
source_file_name
etl_run_id
etl_processed_timestamp
etl_job_name
```

Use UTC timestamps for audit metadata unless a business requirement specifies otherwise.

Do not log sensitive data or full records unnecessarily.

---

## 17. Testing Strategy

Use multiple testing levels.

### 17.1 Unit tests

Test individual functions:

- File parsing.
- Date parsing.
- Column normalization.
- Data type conversion.
- Business transformations.
- DQ rules.
- Configuration validation.

### 17.2 Integration tests

Validate:

- S3 input and output.
- Glue Catalog integration.
- Glue job execution.
- DQ and quarantine behavior.
- Athena queryability.
- Step Functions orchestration.

### 17.3 End-to-end tests

Validate the full pipeline:

```text
Raw
  ↓
Standardized ETL
  ↓
Standardized DQ
  ↓
Standardized S3
  ↓
Curated ETL
  ↓
Curated DQ
  ↓
Curated S3
  ↓
Athena validation
```

Use DEV resources for integration and end-to-end tests.

Do not run test jobs against production outputs.

---

## 18. CI/CD and GitHub Actions

Use GitHub Actions for automated validation and deployment.

### DEV

Non-main branches deploy to DEV.

Possible workflow steps:

1. Checkout repository.
2. Identify branch and environment.
3. Install required dependencies.
4. Run Python checks and unit tests.
5. Validate YAML configuration.
6. Validate Terraform formatting and syntax.
7. Build or package scripts.
8. Deploy DEV scripts and configuration.
9. Optionally execute DEV integration tests.

### PROD

Only `main` deploys production.

Production workflow should:

1. Verify the branch is `main`.
2. Run tests and validations.
3. Authenticate using AWS OIDC.
4. Use the production deployment role.
5. Use production Terraform state and `prod.tfvars`.
6. Generate and review a Terraform plan.
7. Require approval through the GitHub Environment.
8. Apply the approved plan.
9. Deploy production scripts and configuration.
10. Run appropriate post-deployment checks.

Do not allow a DEV workflow to select production credentials or production state.

Use GitHub Actions concurrency controls to prevent overlapping deployments to the same environment.

Because multiple feature branches share one DEV environment, use a DEV deployment concurrency group or lock to avoid simultaneous deployments overwriting shared DEV scripts or resources.

---

## 19. Repository Structure

Use the following structure as the target organization.

Inspect the existing repository before moving or renaming files. Do not perform large structural refactoring without approval.

```text
aws-glue-etl/
│
├── AGENTS.md
├── README.md
├── .gitignore
│
├── config/
│   ├── datasets.yaml
│   ├── curated_models.yaml
│   └── data_quality.yaml
│
├── docs/
│   ├── architecture.md
│   ├── data_dictionary.md
│   ├── source_specifications.md
│   └── deployment.md
│
├── infrastructure/
│   └── terraform/
│       ├── versions.tf
│       ├── providers.tf
│       ├── variables.tf
│       ├── locals.tf
│       ├── outputs.tf
│       ├── data.tf
│       ├── s3.tf
│       ├── glue.tf
│       ├── iam.tf
│       ├── athena.tf
│       └── step_functions.tf
│
├── glue/
│   ├── framework/
│   │   ├── config_loader.py
│   │   ├── source_reader.py
│   │   ├── transformation_engine.py
│   │   ├── schema_validator.py
│   │   ├── data_quality.py
│   │   ├── quarantine.py
│   │   ├── publisher.py
│   │   └── audit_logger.py
│   │
│   ├── parsers/
│   │   ├── atlas_fixed_width_parser.py
│   │   └── broker_contacts_parser.py
│   │
│   └── jobs/
│       ├── standardized/
│       │   ├── std_beacon.py
│       │   ├── std_atlas.py
│       │   ├── std_brokertrack.py
│       │   └── std_broker_contacts.py
│       │
│       └── curated/
│           ├── cur_dim_broker.py
│           ├── cur_dim_broker_contact.py
│           └── cur_fact_broker_status.py
│
├── step_functions/
│   ├── standardized_workflow.asl.json
│   └── curated_workflow.asl.json
│
├── sql/
│   ├── profiling/
│   ├── standardized_validation/
│   └── curated_validation/
│
├── tests/
│   ├── unit/
│   ├── integration/
│   └── end_to_end/
│
├── scripts/
│   ├── deploy_dev.ps1
│   ├── run_dev_job.ps1
│   └── validate_config.py
│
└── .github/
    └── workflows/
        ├── deploy-dev.yml
        └── deploy-prod.yml
```

The structure may evolve as the project grows. Prefer simple organization over unnecessary abstraction.

---

## 20. Logging, Monitoring and Audit

Every Glue job should provide useful operational information.

Capture:

- Environment.
- Dataset or model name.
- Glue job name.
- Glue job run ID.
- Step Functions execution ID when available.
- Start and end timestamps.
- Input and output locations.
- Input and output row counts.
- Valid and rejected row counts.
- DQ results.
- Processing status.
- Error details.

Use CloudWatch Logs for execution logs.

Do not log credentials or sensitive personal data.

Ensure DEV and PROD logs can be distinguished clearly.

---

## 21. Cost and Performance

Use cost-aware AWS configurations.

- Start with small Glue worker configurations for development.
- Avoid unnecessary crawler executions.
- Avoid unnecessary Glue job runs.
- Use Parquet for Standardized and Curated analytical datasets.
- Partition data when it provides a real query or processing benefit.
- Avoid excessive small files.
- Avoid unnecessary full-table scans.
- Use Athena workgroups to separate DEV and PROD query workloads.
- Configure appropriate query result locations.
- Monitor Glue and Athena usage.

Do not optimize prematurely. First make the pipeline correct, reliable and easy to understand.

---

## 22. Cline Development Rules

Cline is the AI coding assistant used to develop this project.

### 22.1 Understand before modifying

Before making changes:

1. Read this `AGENTS.md`.
2. Inspect the repository structure.
3. Inspect relevant existing files.
4. Check the current Git branch.
5. Identify the target environment.
6. Understand the existing Terraform state and resource addresses when infrastructure is involved.
7. Explain the proposed changes before substantial implementation.

Do not assume a file or resource exists without checking.

### 22.2 Environment safety

Always determine the environment from the current Git branch.

- `main` means PROD.
- Any other branch means DEV.

For non-main branches:

- Use DEV Terraform variables.
- Use DEV Terraform state.
- Use DEV IAM role.
- Use DEV Glue databases.
- Verify the dedicated DEV bucket name before any S3 operation; relative keys alone do not identify the environment.
- Use DEV Glue jobs and crawlers.
- Use DEV Athena workgroup.
- Never access production resources.

For `main`:

- Treat the environment as PROD.
- Do not deploy production locally.
- Production deployment must go through GitHub Actions.

If branch detection fails or the environment is unclear, stop and ask.

### 22.3 Plan before implementation

For significant changes, first provide:

- Current implementation.
- Proposed implementation.
- Files to create or modify.
- AWS resources affected.
- Potential risks.
- Testing approach.
- Whether Terraform changes are required.

Do not make broad changes when a smaller change is sufficient.

### 22.4 Approval requirements

Never execute the following without explicit user approval:

- `terraform apply`.
- `terraform destroy`.
- Production deployment.
- Deleting or replacing AWS resources.
- Modifying production IAM permissions.
- Changing production S3 data.
- Changing production Glue databases or tables.
- Running scripts that may overwrite or delete data.

Always inspect the Terraform plan before applying.

If a plan contains unexpected resource replacement or destruction, stop and explain it.

### 22.5 Coding approach

Prefer:

- Small incremental changes.
- Reusable framework components.
- Explicit configuration.
- Clear separation of source parsing and shared transformations.
- Dedicated Curated model scripts.
- Unit tests for important logic.
- Readable code over clever abstractions.
- Documentation for business rules.

Do not:

- Duplicate common logic across every job.
- Build unnecessary generic frameworks.
- Hardcode environment-specific resource names.
- Hardcode secrets.
- Silently change source parsing assumptions.
- Change production resource names.
- Modify unrelated files.
- Claim a deployment or test succeeded unless it actually ran and the result was verified.

### 22.6 Verification

After implementation:

1. Review the diff.
2. Run relevant unit tests.
3. Validate configuration files.
4. Run Python checks.
5. Run `terraform fmt` and `terraform validate` when Terraform changes.
6. Generate a Terraform plan when infrastructure changes.
7. Report what changed.
8. Report tests that passed and failed.
9. Identify anything that still requires manual approval or execution.

---

## 23. Development Priorities

Build the platform incrementally.

### Phase 1 — Infrastructure foundation

- Verify the existing PROD bucket and the proposed dedicated DEV bucket separately.
- Configure DEV and PROD Terraform state.
- Configure environment-specific bucket names and identical relative prefix layouts.
- Create Glue databases.
- Create separate IAM deployment and runtime roles.
- Configure Athena workgroups.
- Establish safe deployment workflows.

### Phase 2 — Standardized framework

- Build configuration loader.
- Build standard CSV reader.
- Build source-specific parser interface.
- Implement Beacon Standardized job.
- Implement Atlas fixed-width parser and job.
- Implement BrokerTrack job.
- Implement Broker Contacts parser and job.
- Implement shared DQ framework.
- Implement quarantine and controlled publication.

### Phase 3 — Orchestration

- Build Standardized Step Functions workflow.
- Add `std_etl` execution.
- Add `std_dq` execution.
- Add DQ success/failure branching.
- Add crawler execution after successful publication.
- Add retries and failure handling.
- Add execution audit information.

### Phase 4 — Curated framework

- Define Curated model configuration.
- Build model execution framework.
- Implement `dim_broker`.
- Add Curated DQ.
- Add dependent models as requirements become clear.

### Phase 5 — End-to-end and CI/CD

- Complete DEV end-to-end testing.
- Add GitHub Actions DEV deployment.
- Add production deployment with OIDC.
- Add GitHub production approval.
- Validate production deployment process.

---

## 24. Final Principles

Always follow these principles:

1. **Protect production first.** DEV work must never affect production resources or data.
2. **Use Terraform for infrastructure.** Avoid manual infrastructure changes.
3. **Use GitHub as the source of truth.** Code and configuration must be version-controlled.
4. **Keep Raw data traceable.** Preserve original source data.
5. **Validate before accepting data.** Failed data must not be treated as successfully published.
6. **Reuse shared ETL components.** Avoid duplicated processing logic.
7. **Keep business rules visible.** Do not hide business logic inside overly generic frameworks.
8. **Make processing repeatable.** Design for safe retries and reprocessing.
9. **Use least-privilege IAM.** Separate DEV and PROD permissions.
10. **Review before applying.** Never make destructive infrastructure changes without approval.
11. **Keep development fast.** Script-only changes should not require Terraform deployment.
12. **Be transparent.** Report actual changes, test results, failures and outstanding work.

When uncertain about an existing resource, source format, business rule or deployment impact, inspect first and ask before making a risky assumption.