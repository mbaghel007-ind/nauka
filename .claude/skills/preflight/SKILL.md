---
name: preflight
description: Check changed files before a commit or before calling work done. Runs formatting, validation and secret checks.
---
Check what changed and report real results.

1. Run `git status --short` and `git diff --stat HEAD` to see what changed.
2. Run the checks that apply. If a tool is missing, report that check as **not run**.
   - Terraform: `terraform fmt -check -recursive`, then in each changed layer
     `terraform init -backend=false` and `terraform validate`
   - Helm charts: `helm lint` and `helm template`
   - Python or Node services: that service's own tests
   - GitHub workflows: `actionlint`
   - Everything: `gitleaks git --staged` for secrets
3. Read the diff once as a reviewer. Look for unpinned versions, wide IAM permissions,
   missing resource requests, and new AWS cost.
4. Finish with a table: check, result, and what to do about it. Never report a check as
   passed unless you ran it in this session.
