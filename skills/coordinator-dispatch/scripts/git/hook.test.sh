#!/usr/bin/env bash
# Test the Claude Code worker git hook against throwaway repos. Run: bash scripts/git/hook.test.sh
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"; T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
git init -q -b main "$T/r" && git -C "$T/r" commit -q --allow-empty -m init
git -C "$T/r" switch -q -c w/x
fails=0; cases=0; DIR="$T/r"; ERR="$T/stderr"
check() { # check <expect allow|block> <branch-env> <command>; runs the hook with cwd $DIR
	local rc=0
	printf '%s' "$(jq -nc --arg c "$3" --arg d "$DIR" '{tool_name:"Bash",tool_input:{command:$c},cwd:$d}')" \
		| CD_WORKER_BRANCH="$2" node "$HERE/claude-hook.ts" 2>"$ERR" || rc=$?
	local got; got=$([[ $rc -eq 2 ]] && echo block || echo allow)
	cases=$((cases + 1))
	[[ "$got" == "$1" ]] || { echo "FAIL expected $1, got $got: [$2] (${DIR#"$T"/}) $3"; fails=$((fails + 1)); }
}
says() { # says <text>: the last block message contains it
	cases=$((cases + 1))
	grep -qF -- "$1" "$ERR" || { echo "FAIL message lacks '$1': $(cat "$ERR")"; fails=$((fails + 1)); }
}
check allow w/x  "git commit -m 'feat: x'"
check allow w/x  "git push -u origin w/x"
check block w/x  "git push origin main"
check block w/x  "gh pr merge 3"
check allow ""   "git push origin main"          # not a worker session (coordinator): hook stays out
git -C "$T/r" switch -q main
check block w/x  "git commit -m sneaky"          # off its branch: writes refused
check allow w/x  "git status"
check allow w/x  "git switch w/x"                # going back is allowed

# --- rebase conflicts -------------------------------------------------------------------------------
conflict_repo() { # conflict_repo <dir>: w/x and w/y both conflict with main in file f; ends on main
	git init -q -b main "$1"
	( cd "$1"; echo base >f; git add f; git commit -qm base
	  for b in w/x w/y; do git switch -q -c "$b" main; echo "$b" >f; git commit -qam "$b"; done
	  git switch -q main; echo main >f; git commit -qam main )
}
start_rebase() { # start_rebase <dir> [rebase options]: must stop on a conflict with HEAD detached
	local d="$1"; shift
	if git -C "$d" rebase "$@" main >/dev/null 2>&1; then echo "setup: rebase in $d did not conflict"; exit 1; fi
	[[ "$(git -C "$d" rev-parse --abbrev-ref HEAD)" == HEAD ]] || { echo "setup: HEAD not detached in $d"; exit 1; }
}
own_rebase_cases() {
	check allow w/x "git add f"
	check allow w/x "git rm f"
	check allow w/x "git rebase --continue"
	check allow w/x "git rebase --abort"
	check allow w/x "git add f && GIT_EDITOR=true git rebase --continue"
	check allow w/x "git status"
	check block w/x "git rebase --skip"
	check block w/x "git commit -m x"
	check block w/x "git push"
	check block w/x "git reset --hard"
	check block w/x "git checkout main"
	check block w/x "git checkout --ours f"
	check block w/x "git cherry-pick w/y"
	check block w/x "git add f && git push"
	says "git rebase --continue"
	says "git rebase --abort"
	says "git add <paths>"
	check block w/x "git -C $T/other add f"
	check block w/x "cd $T/other && git add f"
}
conflict_repo "$T/own"; git -C "$T/own" switch -q w/x; start_rebase "$T/own"
DIR="$T/own"; own_rebase_cases
mkdir "$T/own/sub"; DIR="$T/own/sub"; check allow w/x "git add ../f"   # git-path is relative to the cwd
# the allowed line really finishes the rebase, and the normal rules are back afterwards
DIR="$T/own"; echo merged >"$DIR/f"; (cd "$DIR" && git add f && GIT_EDITOR=true git rebase --continue) >/dev/null 2>&1
[[ "$(git -C "$DIR" rev-parse --abbrev-ref HEAD)" == w/x ]] || { echo "FAIL rebase did not finish"; fails=$((fails + 1)); }
check allow w/x "git commit -m 'feat: x'"

conflict_repo "$T/apply"; git -C "$T/apply" switch -q w/x; start_rebase "$T/apply" --apply   # rebase-apply/head-name
[[ -f "$T/apply/.git/rebase-apply/head-name" ]] || { echo "setup: not the apply backend"; exit 1; }
DIR="$T/apply"; own_rebase_cases

conflict_repo "$T/main"; git -C "$T/main" worktree add -q "$T/linked" w/x; start_rebase "$T/linked"
DIR="$T/linked"; own_rebase_cases
git -C "$T/main" switch -q --detach
DIR="$T/main"; check block w/x "git add f"      # the rebase is in the linked worktree, not in this one

not_own_rebase_cases() {
	for c in "git add f" "git rm f" "git rebase --continue" "git rebase --abort" "git add f && GIT_EDITOR=true git rebase --continue"; do
		check block w/x "$c"
	done
	says "switch back first"
}
conflict_repo "$T/other"; git -C "$T/other" switch -q w/y; start_rebase "$T/other"
DIR="$T/other"; not_own_rebase_cases             # rebase of somebody else's branch
conflict_repo "$T/det"; git -C "$T/det" switch -q --detach w/x
DIR="$T/det"; not_own_rebase_cases               # plain detached HEAD
start_rebase "$T/det"; not_own_rebase_cases      # rebase started from a detached HEAD: no branch name
conflict_repo "$T/bad"; git -C "$T/bad" switch -q w/x; start_rebase "$T/bad"; rm "$T/bad/.git/rebase-merge/head-name"
DIR="$T/bad"; not_own_rebase_cases               # state unreadable: fail closed

[[ $fails -eq 0 ]] || { echo "hook: $fails failures of $cases"; exit 1; }
echo "PASS hook ($cases cases)"
