---
paths:
  - "**/*.tf"
---
# Terraform
- Three layers, all applied by the pipeline: `infra/access` (CI roles) and
  `infra/foundation` (data) are permanent; `infra/cluster` is destroyed daily. Never put
  data in the cluster layer. `infra/bootstrap` is CloudFormation the owner runs once.
- `scripts/check.sh` runs every quality gate, the same as the pipeline.
- Pin modules to an exact version. Read the module's `variables.tf` at that version
  before passing an input.
- IAM policies name exact actions and resources. Explain any `*` in a comment.
- Comment why, not what.
