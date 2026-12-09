# AWS Glue ETL Framework

A configuration-driven data lake ETL framework built with **AWS Glue, Amazon S3, AWS Step Functions, EventBridge Scheduler, and Terraform**.

The repository keeps infrastructure code, PySpark ETL jobs, and YAML configuration together so the pipeline can be managed and deployed consistently across development and production.

## Architecture

![AWS Glue ETL repository architecture](docs/architecture.svg)

The framework currently implements the **Raw-to-Standardized (STD)** pipeline. Curated (CUR) configuration is included as a foundation for a future extension; a CUR transformation workflow is not yet implemented.

## Data flow

1. **Raw** – Source files are stored in the environment's S3 data lake. Glue Crawlers discover schemas for datasets that use the standard CSV ingestion path.
2. **Standardized** – AWS Step Functions orchestrates the Glue PySpark job that parses, cleans, and standardizes each dataset. Non-standard source formats are handled by dataset-specific parsing logic.
3. **Data quality** – A Glue data quality job validates the standardized snapshot before it is published.
4. **Catalog** – A Glue Crawler updates the Standardized Data Catalog after publication.

Step Functions uses AWS service integrations to invoke Glue directly; Lambda is not part of the current workflow.

## Scheduling

Amazon EventBridge Scheduler can start the Step Functions pipeline on a daily schedule. Schedules are controlled by Terraform variables and are **disabled by default**; a dataset must also be enabled in `config/datasets.yaml`.

## Repository structure

```text
.
├── config/
│   ├── datasets.yaml          # Dataset sources, processing and DQ metadata
│   ├── std_tables.yaml        # Standardized table keys and publication settings
│   └── cur_table.yaml         # Curated-layer configuration foundation
├── docs/
│   └── architecture.svg       # High-level architecture diagram
├── glue/
│   ├── framework/             # Shared Glue helpers
│   └── jobs/
│       ├── standardized/      # Dataset-specific standardization jobs
│       └── quality/           # Standardized snapshot quality checks
└── infrastructure/
    ├── bootstrap/             # Terraform state backend bootstrap
    ├── environments/          # Environment deployment guidance
    ├── iam/                   # IAM policies
    └── terraform/             # Shared Terraform root and environment settings
```

## DEV and PROD environments

DEV and PROD run in the **same AWS account** and use separate S3 data lake buckets and environment-specific AWS resources.

- Both environments use the same Terraform code in `infrastructure/terraform/`.
- Environment-specific values are supplied through `dev.tfvars` and `prod.tfvars`.
- Terraform state is isolated with separate backend configuration and state keys.
- DEV and PROD use separate Glue databases, IAM roles, crawler names, workflow names, and Athena workgroups.
- Production deployment is managed through the protected GitHub Actions workflow. Do not apply production changes locally.

See [Environment configuration](infrastructure/environments/README.md) for deployment details.

## Technology

- **Storage:** Amazon S3
- **Processing:** AWS Glue 5.0, PySpark
- **Orchestration:** AWS Step Functions
- **Scheduling:** Amazon EventBridge Scheduler
- **Catalog:** AWS Glue Data Catalog and Crawlers
- **Infrastructure as Code:** Terraform
- **Configuration:** YAML
- **Version control and deployment:** GitHub

## Design approach

- Keep dataset-specific settings in YAML rather than hard-coding them in orchestration.
- Reuse shared Glue helpers and a common quality-check job.
- Separate environment configuration and Terraform state while keeping one maintainable codebase.
- Validate standardized data before publishing it to the catalog.

## Current scope and next steps

The current implementation focuses on ingestion, standardization, data quality, and catalog publication. The next extension is the curated layer, including its transformation jobs, orchestration, and additional business-level quality checks.
