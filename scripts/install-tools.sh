#!/usr/bin/env bash
# Installs the pinned tools a Linux pipeline runner needs, after checking each
# download. Usage: install-tools.sh [name...]   No names means all of them.
set -euo pipefail

bin="${TOOLS_DIR:-$HOME/.local/bin}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$bin"

github=https://github.com

# name|url|sha256, all copied from each project's own release.
tools="
terraform|https://releases.hashicorp.com/terraform/1.17.3/terraform_1.17.3_linux_amd64.zip|c020da3e2b9e6ab1484119034bfe4233aa2b1669fc10e2455edded020ccd0510
tflint|$github/terraform-linters/tflint/releases/download/v0.66.0/tflint_linux_amd64.zip|22be11cadc25cd02401e94c0ccc91aa63467debb8485c2a755d98f4c0a9d1e2e
trivy|$github/aquasecurity/trivy/releases/download/v0.77.0/trivy_0.77.0_Linux-64bit.tar.gz|c9504e6ff8184b91e8e7266c84ad8538f76347f1e5488e07cb083855883cd9a6
gitleaks|$github/gitleaks/gitleaks/releases/download/v8.30.1/gitleaks_8.30.1_linux_x64.tar.gz|551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb
actionlint|$github/rhysd/actionlint/releases/download/v1.7.12/actionlint_1.7.12_linux_amd64.tar.gz|8aca8db96f1b94770f1b0d72b6dddcb1ebb8123cb3712530b08cc387b349a3d8
shellcheck|$github/koalaman/shellcheck/releases/download/v0.12.0/shellcheck-v0.12.0.linux.x86_64.tar.gz|11b3672390576d2dc9d7172d52d51a90f917100b07e0f840a1a96bcc6bc9294e
uv|$github/astral-sh/uv/releases/download/0.14.0/uv-x86_64-unknown-linux-gnu.tar.gz|5ef099434875a9c9178db4c6d058b829f9b0619aaf9258ee38dec848acc216b9
"

# Checkov is a Python package that pulls in many others. Ignoring anything published
# after this date keeps the whole set the same on every run. Move both together.
checkov_version=3.4.17
packages_until=2026-12-25T00:00:00Z

install_one() {
  local name="$1" url="$2" sha="$3" dir="$work/$1" file
  file="$dir/${url##*/}"
  mkdir -p "$dir/out"
  curl --proto '=https' --retry 3 --max-time 120 -fsSL "$url" -o "$file"
  echo "$sha  $file" | sha256sum --check --quiet
  case "$file" in
    *.zip) unzip -q "$file" -d "$dir/out" ;;
    *) tar -xzf "$file" -C "$dir/out" ;;
  esac
  find "$dir/out" -type f -name "$name" -exec install -m 0755 {} "$bin/$name" \;
  [ -s "$bin/$name" ]
  echo "installed $name"
}

# A misspelled name must stop the run, not install nothing.
for name in "$@"; do
  [[ "$tools" == *$'\n'"$name|"* ]] || { echo "Unknown tool: $name" >&2; exit 1; }
done

wanted=" $* "
pids=()
while IFS='|' read -r name url sha; do
  [ -n "$name" ] || continue
  if [ $# -eq 0 ] || [[ "$wanted" == *" $name "* ]]; then
    install_one "$name" "$url" "$sha" &
    pids+=("$!")
  fi
done <<< "$tools"
failed=0
for pid in "${pids[@]}"; do wait "$pid" || failed=1; done
[ "$failed" -eq 0 ] || { echo "A tool could not be installed." >&2; exit 1; }

if [ $# -eq 0 ]; then
  "$bin/uv" tool install --quiet --python 3.13 --exclude-newer "$packages_until" \
    "checkov==$checkov_version"
  echo "installed checkov"
fi

# Makes the folder available to later steps in GitHub Actions.
if [ -n "${GITHUB_PATH:-}" ]; then echo "$bin" >> "$GITHUB_PATH"; fi
