# Git Workflow

## Local `main` diverging from `origin/main` after a squash-merge

**Symptom:** after merging a PR on GitHub, `git fetch` followed by `git
status` on local `main` reports something like "Your branch and
origin/main have diverged, and have N and M different commits each" -
even though nothing conflicting was done locally.

**Why it happens:** GitHub's squash-merge button creates one brand-new
commit on `origin/main` that bundles every commit from the PR branch -
new SHA, regardless of how many commits the PR had. If local `main` still
holds the PR's *original, individual* commits (which happens if work was
committed directly on local `main` instead of on a feature branch, then
pushed as a PR from there), git now sees two commit sequences with
equivalent content but no shared history at the tip - that's a genuine
divergence, not a conflict to resolve.

**Fix:** confirm nothing unique would be lost, then fast-forward local
`main` to match the remote:

```bash
git fetch
git log origin/main..main   # review what's about to be discarded
git reset --hard origin/main
```

`reset --hard` is destructive - only run it once the `git log` review
confirms local `main` has nothing that isn't already on `origin/main` in
squashed form.

**Avoiding it going forward:** never commit directly on local `main`.
Always work on a feature branch (see below for creating one from a
GitHub issue) and only ever fast-forward `main` to `origin/main` after a
merge - never commit to it directly.

## Creating a branch from a GitHub issue

`gh issue develop <number> --checkout` creates a branch linked to that
issue (visible in the issue's "Development" section on GitHub) and
switches to it locally. It bases the new branch on the repo's *default*
branch (`main`), not on whatever branch you happen to be sitting on.

That matters if you've already started working before realizing you
should have branched first: if there are uncommitted changes in the
working tree, and the branch you're on differs from `main` for the files
you've touched, git will refuse to check out the new branch ("local
changes would be overwritten"). `git stash` first, let `gh issue develop`
create and check out the new branch, then `git stash pop` to bring the
changes across:

```bash
git stash
gh issue develop <number> --checkout
git stash pop
```

If the stash pop reports a conflict for a file that was committed on the
*original* branch but never existed on `main` (e.g. a new file added in
an earlier, unrelated commit on that branch), git will flag it as
"deleted by us" - "us" being the new, `main`-based branch (which never had
the file), "them" being the stash (which does). Resolve by deciding which
side is right for *this* branch: `git rm <file>` if it genuinely belongs
to the other work and shouldn't be here at all, or `git add <file>` to
keep it.
