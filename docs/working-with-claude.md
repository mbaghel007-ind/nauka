# Working with Claude like a senior engineer

Claude writes quickly. Your value is judgement: choosing the problem, setting limits and
proving that the result works. If you cannot explain a change, do not merge it.

## What each file does
| File | Job | Think of it as |
|---|---|---|
| `CLAUDE.md` | Rules loaded in every session | Onboarding notes |
| `.claude/rules/` | Rules loaded only for matching files | Team standards |
| `.claude/skills/` | Procedures you start with `/name` | Runbooks |
| `.claude/settings.json` | What Claude may do, must ask for, or can never do | IAM for Claude |
| `.claude/hooks/` | Scripts that run every time | Admission control |
| `.claude/agents/` | A reviewer with its own separate context | A second engineer |
| `.mcp.json` | Live connections, currently AWS documentation | Integrations |

## The loop for every change
1. **Plan.** Start in plan mode (Shift+Tab switches modes). Ask for the approach, the
   risks and the cost. Correct the plan, because that is cheaper than correcting code.
2. **Build one small thing.** One purpose per branch and per session.
3. **Prove it.** Run `/preflight`. Ask to see output, not a claim that it works.
4. **Review.** Read the diff yourself. For IAM, networking or pipelines, also say:
   "use the security-reviewer agent on this branch".
5. **Record.** Use `/decision` for choices and `/learn` for anything you cannot explain.
6. **Improve the setup.** If Claude makes the same mistake twice, add one line to
   `CLAUDE.md`. If you repeat a procedure three times, make it a skill.

## Asking well
Weak: "add monitoring".

Strong: "Add a burn-rate alert for the orders service: 99.5% success over 30 days. Follow
the existing rules in gitops. Do not add new tools. Show me the alert firing against test
data."

A strong request has a goal, limits, an example to follow and a way to check the result.

## Keep sessions healthy
- `/clear` between unrelated tasks. Old context makes answers worse and uses more of your
  allowance.
- `/context` shows what is filling the session.
- Paste the full error, the command you ran and what you expected.
- If two fixes fail, stop. Clear the session and restart with what you learned.

## Safety
- Claude cannot apply or destroy infrastructure here. You do that, or the pipeline does.
- The hook and permission rules catch mistakes. They are not a security boundary, because
  a script can hide a command. Give Claude's AWS profile read-only access.
- Never paste keys, passwords or customer data.
- The guard hook needs Node.js. Without it, only the simpler permission rules protect you.

## Add this when the cluster is running
AWS hosts a preview MCP server that lets Claude inspect EKS. It needs `uv`, the AWS CLI
and an AWS profile with the `AmazonEKSMCPReadOnlyAccess` policy. Add this to `.mcp.json`
inside `mcpServers` (this is the Windows form):

```json
"eks": {
  "type": "stdio",
  "command": "uvx",
  "args": ["--from", "mcp-proxy-for-aws@latest", "mcp-proxy-for-aws.exe",
    "https://eks-mcp.ap-south-1.api.aws/mcp", "--service", "eks-mcp",
    "--profile", "claude-readonly", "--region", "ap-south-1", "--read-only"]
}
```

## Showing this to employers
Keep the evidence: decision records, incident write-ups, before-and-after costs, canaries
that rolled themselves back, and pull requests where you overruled Claude and said why.
