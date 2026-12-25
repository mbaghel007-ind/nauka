// Runs after Claude edits a file. Formats Terraform; does nothing for other files
// or when Terraform is not installed.
import { readFileSync } from "node:fs";
import { spawnSync } from "node:child_process";

let file;
try {
  file = JSON.parse(readFileSync(0, "utf8")).tool_input.file_path;
} catch {
  process.exit(0);
}
if (!/\.(tf|tfvars)$/.test(file ?? "")) process.exit(0);

const result = spawnSync("terraform", ["fmt", file], { encoding: "utf8" });
if (result.error) process.exit(0);
if (result.status !== 0) {
  console.error(result.stderr);
  process.exit(2); // Shows Claude the syntax error so it can fix it.
}
