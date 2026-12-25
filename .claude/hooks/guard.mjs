// Runs before every shell command Claude tries. Exit code 2 blocks the command
// and shows Claude the reason. This is a safety net against mistakes, not a
// security boundary: real protection comes from the AWS permissions you give it.
import { readFileSync } from "node:fs";

const block = (why) => {
  console.error(`Blocked by .claude/hooks/guard.mjs: ${why}`);
  process.exit(2);
};

let command;
try {
  command = JSON.parse(readFileSync(0, "utf8")).tool_input.command;
  if (typeof command !== "string") throw new Error("no command");
} catch {
  block("could not read the command, so it was not allowed to run.");
}

// Ignore quoted text, so `git commit -m "stop terraform destroy"` is fine, but
// keep it when a shell will execute it (bash -c "...", powershell -Command "...").
const runsQuoted = /\b(bash|sh|zsh|pwsh|powershell|cmd|eval|iex|invoke-expression)(\.exe)?\b/i.test(command);
const text = (runsQuoted ? command.replace(/["']/g, " ") : command.replace(/"[^"]*"|'[^']*'/g, " "))
  .replace(/[\\`]\r?\n/g, " ");

// A program name, then options or paths, without crossing into the next command.
const run = (program, verbs) =>
  new RegExp(`(^|[\\s;&|(/\\\\])${program}(\\.exe)?\\s([^;&|\\n]*\\s)?(${verbs})(?=$|[\\s;&|)])`, "i");

const rules = [
  [run("(terraform|tofu)", "apply|destroy|import|taint|force-unlock"),
    "infrastructure changes go through the pipeline. Use `terraform plan`, or ask the owner to run this."],
  [run("(terraform|tofu)", "state\\s+(rm|mv|push|replace-provider)"),
    "editing Terraform state by hand needs the owner."],
  [run("(kubectl|oc)", "apply|create|delete|edit|patch|replace|scale|drain|cordon|taint|annotate|label|set"),
    "the cluster only changes through Git and Argo CD."],
  [run("(kubectl|oc)", "secrets?(/\\S+)?"),
    "secret values must not enter the conversation."],
  [run("helm", "install|upgrade|uninstall|delete|rollback"),
    "charts are deployed by Argo CD. `helm template` and `helm lint` are fine."],
  [run("aws", "[a-z0-9-]*(delete|terminate|deregister|remove|purge)[a-z0-9-]*|rb|rm"),
    "deleting AWS resources needs the owner."],
  [run("aws", "create-access-key"), "this project uses OIDC, never access keys."],
  [run("git", "push\\s([^;&|\\n]*\\s)?(--force|--force-with-lease\\S*|-f|--mirror)"),
    "force-pushing rewrites the history that Argo CD deploys from."],
];

for (const [pattern, why] of rules) if (pattern.test(text)) block(why);
