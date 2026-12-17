#!/usr/bin/env bash
# Brings lab/main up to a new upstream Zed stable release. See SYNC.md for the full procedure.
#
# Usage:
#   script/lab-sync.sh [vX.Y.Z]   Start a sync: create sync/vX.Y.Z from lab/main and merge the
#                                 upstream tag into it (the newest stable tag if none is given).
#   script/lab-sync.sh --finish   After building and recording the checks in CHECKS.md: update
#                                 LAB_BASE.md, push the sync branch and open its pull request.

set -euo pipefail

repo="MrBones1102/zed-lab"
upstream_url="https://github.com/zed-industries/zed.git"

# Files the lab replaces or deletes outright. When upstream changes them, the merge keeps the
# lab's version (or keeps them deleted) instead of stopping on a conflict.
lab_owned=(
    ".github/ISSUE_TEMPLATE/*"
    ".github/DISCUSSION_TEMPLATE/*"
    ".github/pull_request_template.md"
    ".github/FUNDING.yml"
)

cd "$(dirname "$0")/.."

fail() {
    echo "error: $*" >&2
    exit 1
}

is_lab_owned() {
    local path=$1 pattern
    for pattern in "${lab_owned[@]}"; do
        # Unquoted on purpose: the right-hand side of == is a glob pattern.
        if [[ "$path" == $pattern ]]; then
            return 0
        fi
    done
    return 1
}

gh_command() {
    if command -v gh >/dev/null 2>&1; then
        echo gh
    elif [[ -x "/c/Program Files/GitHub CLI/gh.exe" ]]; then
        echo "/c/Program Files/GitHub CLI/gh.exe"
    fi
}

require_clean_tree() {
    if [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
        fail "there are uncommitted changes. Commit or stash them first."
    fi
}

base_field() {
    grep -m1 "^| $1 |" LAB_BASE.md | cut -d'|' -f3
}

start_sync() {
    local tag=${1:-}

    [[ "$(git branch --show-current)" == "lab/main" ]] || fail "start a sync from lab/main."
    require_clean_tree
    git pull --ff-only origin lab/main

    if ! git remote get-url upstream >/dev/null 2>&1; then
        echo "Adding the upstream remote (file contents are fetched only when needed)."
        git remote add upstream "$upstream_url"
        git config remote.upstream.promisor true
        git config remote.upstream.partialclonefilter blob:none
    fi
    # Only release tags: upstream moves tags like `nightly` around, and a plain --tags fetch
    # fails as soon as one of those has moved since the last fetch.
    git fetch --no-tags upstream '+refs/tags/v*:refs/tags/v*'

    if [[ -z "$tag" ]]; then
        tag=$(git tag -l 'v*' --sort=-v:refname | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | head -n1)
        [[ -n "$tag" ]] || fail "found no upstream stable tags."
    fi
    git rev-parse -q --verify "refs/tags/$tag" >/dev/null || fail "no upstream tag named $tag."

    local current
    current=$(base_field "Base tag" | grep -oE 'v[0-9]+\.[0-9]+\.[0-9]+' || true)
    if [[ "$tag" == "$current" ]]; then
        echo "lab/main is already on $tag. Nothing to do."
        exit 0
    fi
    if git merge-base --is-ancestor "$tag" HEAD; then
        fail "$tag is already merged into lab/main, but LAB_BASE.md says $current. Fix LAB_BASE.md."
    fi

    local branch="sync/$tag"
    git switch -c "$branch"
    echo "Merging upstream $tag (current base: ${current:-unknown}) into $branch..."
    git merge --no-ff --no-commit -m "Merge upstream $tag into lab/main" "$tag" || true
    git rev-parse -q --verify MERGE_HEAD >/dev/null || fail "the merge did not start; see the output above."

    local path
    while IFS= read -r path; do
        [[ -n "$path" ]] || continue
        if is_lab_owned "$path"; then
            if git cat-file -e "HEAD:$path" 2>/dev/null; then
                git checkout HEAD -- "$path"
                echo "  kept the lab's version of $path"
            else
                git rm --quiet -f -- "$path"
                echo "  left out upstream's $path (the lab doesn't use it)"
            fi
        fi
    done < <({ git diff --cached --name-only HEAD; git diff --name-only --diff-filter=U; } | sort -u)

    if git diff --name-only --diff-filter=U | grep -qx "Cargo.lock"; then
        git checkout --theirs Cargo.lock
        git add Cargo.lock
        echo "  took upstream's Cargo.lock (the build updates it)"
    fi

    # Stale incremental-compile data from every version built so far; it can pass 50 GB.
    rm -rf target/debug/incremental

    local conflicts
    conflicts=$(git diff --name-only --diff-filter=U)
    if [[ -n "$conflicts" ]]; then
        echo
        echo "These files conflict and need fixing by hand (see the table in SYNC.md, step 2):"
        echo "$conflicts" | sed 's/^/  /'
        echo
        echo "Fix each one, 'git add' it, then 'git commit --no-edit'."
        echo "To give up instead: git merge --abort && git switch lab/main && git branch -D $branch"
        exit 1
    fi

    git commit --quiet --no-edit
    echo
    echo "Merged $tag into $branch with no manual conflicts."
    echo "Next: build, run the checks in CHECKS.md, then run: script/lab-sync.sh --finish"
}

finish_sync() {
    local branch tag
    branch=$(git branch --show-current)
    [[ "$branch" == sync/v* ]] || fail "run --finish on the sync/vX.Y.Z branch that the sync created."
    tag=${branch#sync/}
    git rev-parse -q --verify MERGE_HEAD >/dev/null && fail "the merge isn't committed yet: 'git commit --no-edit' first."
    git merge-base --is-ancestor "$tag" HEAD || fail "$tag isn't merged into $branch."

    if git diff --quiet origin/lab/main -- CHECKS.md; then
        fail "CHECKS.md has no new rows. Record the acceptance checks for $tag first."
    fi
    if [[ -n "$(git status --porcelain --untracked-files=no -- . ':!CHECKS.md')" ]]; then
        fail "there are uncommitted changes besides CHECKS.md. Commit or stash them first."
    fi

    local previous_tag previous_date today commit
    previous_tag=$(base_field "Base tag" | grep -oE 'v[0-9]+\.[0-9]+\.[0-9]+' || true)
    previous_date=$(base_field "Recorded" | tr -d ' ')
    today=$(date +%Y-%m-%d)
    commit=$(git rev-parse "$tag^{commit}")

    cat > LAB_BASE.md <<EOF
# Lab base

| Field | Value |
| --- | --- |
| Upstream | https://github.com/zed-industries/zed |
| Base tag | \`$tag\` |
| Base commit | \`$commit\` |
| Recorded | $today |
| Previous base | \`$previous_tag\` ($previous_date) |

\`script/lab-sync.sh --finish\` updates this file at the end of every sync (see \`SYNC.md\`).
EOF

    git add LAB_BASE.md CHECKS.md
    git commit --quiet -m "lab: sync to upstream $tag"
    git push -u origin "$branch"

    local gh
    gh=$(gh_command)
    if [[ -z "$gh" ]]; then
        echo "Pushed $branch. Open a pull request into lab/main on GitHub to finish."
        return
    fi
    # --repo is required: with an `upstream` remote present, gh would default to opening the
    # pull request against zed-industries/zed.
    "$gh" pr create --repo "$repo" --base lab/main --head "$branch" --title "Sync to upstream $tag" --body "$(cat <<EOF
Merges upstream Zed \`$tag\` into \`lab/main\` (previous base: \`$previous_tag\`).

Build and acceptance checks are recorded in \`CHECKS.md\`.

Merge this with **Create a merge commit** so Git keeps the link to upstream's history.
EOF
)"
}

case "${1:-}" in
    --finish) finish_sync ;;
    -h | --help) sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//' ;;
    -*) fail "unknown option $1. See --help." ;;
    *) start_sync "${1:-}" ;;
esac
