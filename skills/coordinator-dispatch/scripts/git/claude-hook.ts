// Claude Code PreToolUse hook (matcher: Bash) that applies the worker git policy to Claude Code workers.
// Same rules as the pi extension (git-policy.ts). Installed by spawn-worker.sh through `claude --settings`,
// so it only exists in worker sessions, never in the coordinator's.
//
// The worker's own branch comes from CD_WORKER_BRANCH (set by spawn-worker.sh at launch), not from the
// current checkout, so switching to main does not lift the rules: while off its branch the worker may
// only run git commands that bring it back. One exception: git detaches HEAD during a rebase, so while this
// worktree is stopped in a rebase of the worker's own branch, the steps that finish or abort it are allowed too.
// Exit 0 = allow; exit 2 = block (stderr is shown to Claude).
import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { gitViolation, onlyRebaseSteps } from "./git-policy.ts";

const branch = process.env.CD_WORKER_BRANCH ?? "";
let input: any = {};
try {
	input = JSON.parse(readFileSync(0, "utf8"));
} catch {
	process.exit(0);
}
if (input.tool_name !== "Bash" || !branch) process.exit(0);
const cmd = String(input.tool_input?.command ?? "");
const cwd = String(input.cwd ?? process.cwd());

const block = (why: string) => {
	process.stderr.write(`Git policy (worker branch ${branch}): ${why} See AGENTS.md "Git".\n`);
	process.exit(2);
};

/** True if this worktree is stopped in a rebase of the worker's own branch; false if that cannot be read. */
const rebasingOwnBranch = () =>
	["rebase-merge", "rebase-apply"].some((dir) => {
		try {
			const path = execFileSync("git", ["-C", cwd, "rev-parse", "--git-path", `${dir}/head-name`], { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] }).trim();
			return readFileSync(resolve(cwd, path), "utf8").trim() === `refs/heads/${branch}`;
		} catch {
			return false;
		}
	});

const why = gitViolation(cmd, { branch, base: process.env.CD_WORKER_BASE ?? "", protected: process.env.PI_WORKER_PROTECTED ?? "" });
if (why) block(why);

if (/\bgit\b/.test(cmd)) {
	let now = "";
	try {
		now = execFileSync("git", ["-C", cwd, "rev-parse", "--abbrev-ref", "HEAD"], { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] }).trim();
	} catch {
		process.exit(0); // not inside a repo: nothing to protect
	}
	const goingBack = new RegExp(`\\bgit\\s+(switch|checkout)\\s+${branch.replace(/[.*+?^${}()|[\]\\/]/g, "\\$&")}(\\s|$)`).test(cmd);
	const readOnly = /^\s*git\s+(status|log|diff|show|branch|rev-parse|fetch)\b/.test(cmd);
	if (now && now !== branch && !goingBack && !readOnly) {
		if (now !== "HEAD" || !rebasingOwnBranch()) block(`you are on ${now}; switch back first: git switch ${branch}.`);
		if (!onlyRebaseSteps(cmd))
			block(
				"a rebase of your own branch is in progress. Until it ends, only these git commands are allowed: git add <paths>, git rm <paths>, " +
					"GIT_EDITOR=true git rebase --continue, git rebase --abort, and git status/log/diff/show. Write them plainly: no options on add/rm, no git -C, cd or $(...).",
			);
	}
}
process.exit(0);
