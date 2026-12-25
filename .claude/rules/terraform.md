---
paths:
  - "**/*.tf"
---
# Terraform
- Two layers: `infra/foundation` is permanent and nearly free; `infra/cluster` is
  destroyed daily. Never put data in the cluster layer.
- Pin modules to an exact version. Read the module's `variables.tf` at that version
  before passing an input.
- IAM policies name exact actions and resources. Explain any `*` in a comment.
- Comment why, not what.
