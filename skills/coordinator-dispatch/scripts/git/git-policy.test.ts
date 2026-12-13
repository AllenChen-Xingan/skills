// Table test for the worker git policy. Run: node scripts/git/git-policy.test.ts
import { gitViolation, onlyRebaseSteps } from "./git-policy.ts";

const policy = { branch: "w/feat-x", base: "origin/main", protected: "" };
const allowed = [
	"git status",
	"git add -A && git commit -m 'feat(parser): handle empty input'",
	"git commit --amend --no-edit",
	"git push -u origin w/feat-x",
	"git push -u origin HEAD",
	"git push",
	"git push --force-with-lease origin w/feat-x",
	"git fetch origin && git rebase origin/main",
	"git merge origin/main",
	"git -C /tmp/x log --oneline main..HEAD",
	"git diff origin/main...HEAD",
	"git show main:README.md",
	"git checkout -- src/a.ts",
	"git stash && git stash pop",
	"git reset --hard HEAD~1",
	"git branch",
	"git branch -a",
	"git tag",
	"git config --get user.name",
	"git worktree list",
	"gh pr create --draft --title 'feat: x' --body-file pr.md",
	"gh pr view",
	"echo git push origin main",
	"git push -q -u origin HEAD 2>&1 && echo PUSHED",
	"git push origin w/feat-x > push.log 2>/dev/null",
];
const blocked = [
	"git push origin main",
	"git push origin HEAD:main",
	"git push origin w/feat-x:master",
	"git push origin other-branch",
	"git push --force origin w/feat-x",
	"git push -f",
	"git push origin +w/feat-x",
	"git push origin --delete w/feat-x",
	"git push origin :w/feat-x",
	"git push --all",
	"git push --tags",
	"git add . && git commit -m x && git push origin main",
	"git branch -D old",
	"git branch -m new-name",
	"git tag v1.0",
	"git config user.email x@y",
	"git worktree add ../x",
	"git checkout main",
	"git switch main",
	"git filter-branch --tree-filter x",
	"gh pr merge 12 --squash",
	"gh release create v1",
	"git push origin main 2>/dev/null",
	"git push origin main >/dev/null 2>&1 || true",
];

// pi: commits on its own branch with trailers; never pushes, never touches PRs or issues
const piPolicy = { branch: "w/feat-x-pi1", base: "w/feat-x", protected: "", role: "pi" as const };
const piAllowed = [
	"git status",
	"git diff",
	"git add src/a.ts && git commit -qm 'feat(a): parse x' --trailer 'Agent: pi' --trailer 'Model: m'",
	"git commit -m 'fix: y\n\nAgent: pi\nModel: m'",
	"git commit --amend --no-edit",
	"git log --oneline w/feat-x..HEAD",
	"git reset --soft HEAD~1",
	"gh pr view 3",
	"gh issue list",
];
const piBlocked = [
	"git commit -m 'feat: no trailer'",
	"git push",
	"git push -u origin HEAD",
	"git push -u origin w/feat-x-pi1",
	"git push --force-with-lease origin w/feat-x-pi1",
	"git add . && git commit -m x --trailer 'Agent: pi' && git push",
	"gh pr create --draft --title x --body-file b.md",
	"gh pr edit 3 --title y",
	"gh pr comment 3 --body hi",
	"gh issue create --title x --body y",
	"gh issue close 4",
	"gh pr merge 3",
	"git switch w/feat-x",
	"git checkout main",
];

// stopped in a rebase of its own branch: the whole line must consist of these steps (plus read-only and non-git commands)
const rebaseAllowed = [
	"git add src/a.ts",
	"git add -- src/a.ts 'my file.md'",
	"git add .",
	"git add src/git/hook.ts",
	"git rm old.ts",
	"git rebase --continue",
	"git rebase --abort",
	"GIT_EDITOR=true git rebase --continue",
	"git add x && GIT_EDITOR=true git rebase --continue",
	"git add a.ts \\\n  b.ts && git status 2>&1 | tail -5",
	"git add x; git diff --stat\nGIT_EDITOR=true git rebase --continue >/dev/null 2>&1",
	"npm test && git add x",
];
const rebaseBlocked = [
	"git rebase --skip",
	"git rebase --continue --skip",
	"git rebase main",
	"git add",
	"git add -f x",
	"git commit -m x",
	"git reset --hard",
	"git add x && git push",
	"git add x; git push",
	"git add x | git push",
	"git add x || git push",
	"git add x & git push",
	"git add x\ngit push",
	"git status && git commit -m x",
	"(git push); git add x",
	"{ git push; }; git add x",
	"git add $(git push)",
	"git add `git push`",
	"git add <(git push)",
	"git add \"$(git push)\"",
	"git add 'x' && 'git' push",
	"git add x && g''it push",
	"git add x && gi\\\nt push",
	"git add x && git \"branch\" -D y",
	"git add x && bash -c 'git push'",
	"git add x && /usr/bin/git push",
	"git add x && if git push; then echo y; fi",
	"git add x > log git push; git push",
	"G=git; $G push; git add x",
	"GIT_EDITOR='git push' git rebase --continue",
	"GIT_EDITOR=./e.sh git rebase --continue",
	"GIT_DIR=/o/.git git add x",
	"export GIT_DIR=/o/.git; git add x",
	"git -C /o add x",
	"git --git-dir=/o/.git add x",
	"git --work-tree /o add x",
	"git -c alias.add=push add x",
	"cd /o && git add x",
	"pushd /o; git add x",
	"eval 'cd /o'; git add x",
];

let bad = 0;
for (const c of rebaseAllowed) if (!onlyRebaseSteps(c)) { bad++; console.log(`FAIL rebase should allow: ${c}`); }
for (const c of rebaseBlocked) if (onlyRebaseSteps(c)) { bad++; console.log(`FAIL rebase should block: ${c}`); }
for (const c of piAllowed) if (gitViolation(c, piPolicy)) { bad++; console.log(`FAIL pi should allow: ${c}  -> ${gitViolation(c, piPolicy)}`); }
for (const c of piBlocked) if (!gitViolation(c, piPolicy)) { bad++; console.log(`FAIL pi should block: ${c}`); }
for (const c of allowed) if (gitViolation(c, policy)) { bad++; console.log(`FAIL should allow: ${c}  -> ${gitViolation(c, policy)}`); }
for (const c of blocked) if (!gitViolation(c, policy)) { bad++; console.log(`FAIL should block: ${c}`); }
// a branch-less worker (not a git worker) may still not touch protected branches
if (!gitViolation("git push origin main", { branch: "", base: "", protected: "" })) { bad++; console.log("FAIL protected without branch"); }
if (bad) { console.log(`git-policy: ${bad} failures`); process.exit(1); }
console.log(`PASS git-policy (worker: ${allowed.length} allowed, ${blocked.length} blocked; pi: ${piAllowed.length} allowed, ${piBlocked.length} blocked; own rebase: ${rebaseAllowed.length} allowed, ${rebaseBlocked.length} blocked)`);
