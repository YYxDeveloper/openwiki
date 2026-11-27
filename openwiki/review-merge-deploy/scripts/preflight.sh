#!/usr/bin/env bash
# Read-only preflight for the review-merge-deploy skill. It prints facts and changes nothing.
# Usage: preflight.sh [base-branch]   (default: develop)
set -uo pipefail

base="${1:-develop}"
branch="$(git branch --show-current)"

echo "branch: ${branch:-(detached HEAD)}"
echo "base:   ${base}"

git fetch -q origin 2>/dev/null || echo "fetch: FAILED (offline or no origin remote)"

ref=""
if git rev-parse --verify -q "${base}" >/dev/null; then
  ref="${base}"
elif git rev-parse --verify -q "origin/${base}" >/dev/null; then
  ref="origin/${base}"
fi
if [ -z "${ref}" ]; then
  echo "base_exists: NO  -> stop and ask which branch to merge into"
else
  echo "base_exists: yes (${ref})"
fi

echo
echo "--- uncommitted changes (leave unrelated ones alone; stage only your own files):"
git status --short
[ -z "$(git status --short)" ] && echo "(clean)"

if [ -n "${ref}" ]; then
  echo
  echo "--- commits ahead of ${ref}:"
  git log --oneline "${ref}"..HEAD | head -20
  files="$(git diff --name-only "${ref}"...HEAD)"
  echo
  echo "--- files changed vs ${ref}:"
  printf '%s\n' "${files}" | head -40

  echo
  echo "--- flags:"
  printf '%s\n' "${files}" | grep -qiE '(^|/)migrations?/|\.sql$' \
    && echo "MIGRATION: yes -> high-risk, ask the user before merging" || echo "MIGRATION: no"
  printf '%s\n' "${files}" | grep -qiE '\.html?$' \
    && echo "HTML: yes -> run local headless + headed UI tests before review" || echo "HTML: no"
  printf '%s\n' "${files}" | grep -qiE '\.github/workflows/' \
    && echo "WORKFLOW: yes -> the change itself alters CI/deploy, review it extra carefully" || echo "WORKFLOW: no"
fi

echo
echo "--- workflows (the 'on:' block; check whether a push to ${base} triggers a deploy):"
if ls .github/workflows/*.y*ml >/dev/null 2>&1; then
  for f in .github/workflows/*.y*ml; do
    echo "# ${f}"
    awk '/^on:/{p=1} p{print} /^(permissions|env|concurrency|jobs):/{if(p&&!/^on:/)exit}' "${f}" | head -14
  done
else
  echo "(no .github/workflows found)"
fi

echo
echo "--- github:"
gh auth status 2>&1 | head -3 || echo "gh not available"
