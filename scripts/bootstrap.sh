#!/usr/bin/env bash
# One-time setup, run by the owner, not by Claude. Safe to run again.
#
# 1. Deploys infra/bootstrap/template.yaml: state bucket, GitHub login, three roles.
# 2. Saves the pipeline's settings in GitHub.
# 3. Creates the GitHub environments and protects main.
#
# Before running: push main to a public GitHub repository, then sign in with
# `gh auth login` and to AWS with administrator rights.
set -euo pipefail
cd "$(dirname "$0")/.."

name=nauka # The workflows use the same name.
region=ap-south-1 # Decision 0002. Ignores AWS_REGION from your shell on purpose.
stack="$name-bootstrap"

fail() {
  echo "Error: $*" >&2
  exit 1
}

# --- Look before changing anything ----------------------------------------

for tool in aws gh git; do command -v "$tool" > /dev/null || fail "$tool is not installed."; done
gh auth status > /dev/null 2>&1 || fail "run 'gh auth login' first."
account="$(aws sts get-caller-identity --query Account --output text)" ||
  fail "not signed in to AWS."
# Root cannot be limited, so using it has to be a deliberate choice.
if [[ "$(aws sts get-caller-identity --query Arn --output text)" == *:root ]]; then
  [ "${ALLOW_ROOT:-}" = yes ] ||
    fail "you are signed in as the AWS root user. Use an administrator user, or set ALLOW_ROOT=yes."
  echo "Warning: continuing as the AWS root user." >&2
fi

repo="$(gh repo view --json nameWithOwner --jq .nameWithOwner)" ||
  fail "this folder has no GitHub repository yet."
owner="${repo%%/*}"
repo_name="${repo##*/}"
owner_id="$(gh api "repos/$repo" --jq .owner.id)"
repo_id="$(gh api "repos/$repo" --jq .id)"
created="$(gh api "repos/$repo" --jq .created_at)"
visibility="$(gh api "repos/$repo" --jq .visibility)"
reviewer_id="$(gh api user --jq .id)"

# Free, Pro and Team plans only offer required reviewers on public repositories.
[ "$visibility" = public ] || fail "$repo is $visibility, so its approval steps would not work."
[[ "$created" > "2026-07-16" ]] ||
  fail "$repo is older than 16 July 2026 and may use the older login format without IDs."
gh api "repos/$repo/branches/main" --silent 2> /dev/null || fail "push main to GitHub first."

read -r -p "Email for AWS budget alerts: " budget_email
[[ "$budget_email" == *@*.* ]] || fail "that is not an email address."

# Reuse an existing GitHub login provider unless this stack is the one that owns it.
create_provider=true
providers="$(aws iam list-open-id-connect-providers --output text)"
if [[ "$providers" == *"oidc-provider/token.actions.githubusercontent.com"* ]]; then
  owned="$(aws cloudformation list-stack-resources --region "$region" --stack-name "$stack" \
    --query "StackResourceSummaries[?LogicalResourceId=='GitHubOidcProvider'].LogicalResourceId" \
    --output text 2> /dev/null || true)"
  [ -n "$owned" ] || create_provider=false
fi

cat << EOF

AWS account:        $account
Region:             $region
GitHub repository:  $repo

This will create or update:
  AWS     CloudFormation stack "$stack": state bucket, GitHub login, 3 roles.
          Create a new GitHub login provider: $create_provider
  GitHub  secrets AWS_ACCOUNT_ID and BUDGET_EMAIL, variable AWS_REGION
  GitHub  environments access, foundation, cluster-create (you approve)
          and cluster-destroy, build (no approval), usable from main only
  GitHub  protection for main: pull request and passing quality gates

Expected AWS cost: a few cents a month.

EOF
read -r -p "Type the repository name ($repo_name) to continue: " answer
[ "$answer" = "$repo_name" ] || fail "stopped. Nothing was changed."

# --- AWS ------------------------------------------------------------------

aws cloudformation deploy --region "$region" --stack-name "$stack" \
  --template-file infra/bootstrap/template.yaml \
  --capabilities CAPABILITY_NAMED_IAM --no-fail-on-empty-changeset \
  --parameter-overrides "Name=$name" "GitHubOwner=$owner" "GitHubRepo=$repo_name" \
  "GitHubOwnerId=$owner_id" "GitHubRepoId=$repo_id" "CreateOidcProvider=$create_provider" ||
  fail "AWS setup failed, and GitHub was not changed. Look at the stack's events in the
CloudFormation console. If its status is ROLLBACK_COMPLETE, delete it there, then run this again."
aws cloudformation update-termination-protection --region "$region" --stack-name "$stack" \
  --enable-termination-protection > /dev/null

# --- GitHub ---------------------------------------------------------------

environment() { # name, reviewers as JSON
  gh api --method PUT "repos/$repo/environments/$1" --silent --input - << EOF
{
  "reviewers": $2,
  "prevent_self_review": false,
  "deployment_branch_policy": { "protected_branches": false, "custom_branch_policies": true }
}
EOF
  local branches
  branches="$(gh api "repos/$repo/environments/$1/deployment-branch-policies" --jq '.branch_policies[].name')"
  if ! grep -qx main <<< "$branches"; then
    gh api --method POST "repos/$repo/environments/$1/deployment-branch-policies" \
      --silent -f name=main -f type=branch
  fi
  echo "environment $1 ready"
}

owner_approves="[{ \"type\": \"User\", \"id\": $reviewer_id }]"
environment access "$owner_approves"
environment foundation "$owner_approves"
environment cluster-create "$owner_approves"
environment cluster-destroy "[]"
environment build "[]"

# No approving review is required, because GitHub does not let you approve your
# own pull request and you work alone.
gh api --method PUT "repos/$repo/branches/main/protection" --silent --input - << 'EOF'
{
  "required_status_checks": { "strict": true, "contexts": ["Quality gates"] },
  "enforce_admins": true,
  "required_pull_request_reviews": { "required_approving_review_count": 0 },
  "restrictions": null,
  "allow_force_pushes": false,
  "allow_deletions": false
}
EOF
echo "main protected"

# Saved last: the pipeline skips AWS until AWS_REGION exists.
gh secret set AWS_ACCOUNT_ID --repo "$repo" --body "$account"
gh secret set BUDGET_EMAIL --repo "$repo" --body "$budget_email"
gh variable set AWS_REGION --repo "$repo" --body "$region"

echo
echo "Done. Start the first run with: gh workflow run terraform.yml --ref main"
