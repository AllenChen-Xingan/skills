# Brief template for a single worker

A brief must answer four things: **who you are · what the job is · what to read first · who to report to when done**. Leave one out and the worker will guess, and the guess tends to be the average case.

`scripts/new-batch.py` copies the content between the two markers below into `<batch>/<window>.md` and substitutes the `{{…}}` placeholders. After generating, fill in each section and delete lines that don't apply.

## Filling it in

- **Intent**: paste the human's exact words into the quote block -- don't expand, rewrite or fix typos. Write your own reading of them in a separate paragraph starting "I.e.: ...", so the worker can tell which sentences are the human's and which are yours.
- **Your job**: numbered steps; for each step say "what done looks like". For a step with external dependencies (something from a human, the slot), say how to ask for it.
- **Files you may write**: an allowlist. Several workers writing the same file is the number one source of parallel conflicts.
- **Plan first**: if the workstream needs a plan, name its output path; if an approved plan exists, give that path and delete the rest. The rules live in `model-roles.md`.
- **Code goes to pi**: if the workstream needs code, give the absolute path of `scripts/pi-worker` and the worker's total pi budget cap (section 6 of `pi-worker.md`); otherwise write "no code in this workstream". The role rules live in section 1 of `pi-worker.md`; don't restate them.
- **Hard rules**: the ones specific to this workstream (e.g. "this value never goes into any message"). Shared hard rules live in the common rules; don't repeat them.
- **Deliverables**: file paths + a one-line acceptance criterion; the last item is always the handoff page.

## Template

<!-- template:start -->
# Brief · worker {{WORKER}}: <one sentence describing this workstream>

You are worker session `{{WORKER}}`. The coordinator is session `{{BOSS}}`. First read `{{BATCH}}/common.md` and follow it; when done, check in with the coordinator via an inter-session message (one line: "{{WORKER}} checked in: read the brief and common rules; first step <what>; slot needed <yes/no>; needs from a human <yes/no>").

## Intent (the human's exact words, kept verbatim)
> <paste the human's exact words>

I.e.: <your one- or two-sentence reading of the words; if ambiguous, write "Ambiguity: ..., going with A for now, added to the pending decisions">

## Your branch
- worktree: `<repo>.worktrees/{{WORKER}}` (work only here)
- branch: `w/{{WORKER}}`, base branch `<origin/main>`; git rules are in the "Git" section of the project's `AGENTS.md`

## Read first
1. The parts of the project handbook (`AGENTS.md` / `CLAUDE.md`) relevant to this job, especially the "Git" section
2. <files this workstream must read · path:line>
3. <reference material; for large files write "grep by keyword, don't read the whole thing">

## Your job
1. <step 1 -- what done looks like>
2. <step 2 -- needs the slot? write "request the slot first">
3. <step 3 -- needs something from a human? write "ask the coordinator for: <what>, ask for each thing only once">
4. Self-review: one round from several opposing perspectives; fix what they find before handing in

## Write only these files
- <path 1>
- {{HANDOFF_DIR}}/{{WORKER}}.md (handoff page)

## Plan first
Plans (design, spec, acceptance criteria) are written by a Fable planner subagent, not by you: `<path>/references/model-roles.md` section 2.
- Plan: `{{BATCH}}/spec/{{WORKER}}-<n>.md`; send it to the coordinator for approval before starting pi

## Code goes to pi
pi writes the first version of the code (including tests); when that code has problems, you write the fix yourself (`model-roles.md` section 3). Follow section 8 of the worker protocol (`<path>/references/worker-protocol.md`); pi's role rules are in section 1 of `<path>/references/pi-worker.md`.
- pi-worker: `<absolute path>/scripts/pi-worker`
- Your total pi budget cap: $<x> (ask the coordinator before going over it)
- pi commits on its own branch `w/{{WORKER}}-pi<n>`; you merge it into `w/{{WORKER}}` after review. Issues, pushing and PRs are yours only
- Report pi spend in every stage report and in "ready to wrap up", plus each pi commit range

## Hard rules (specific to this workstream)
- <e.g. a certain value never goes into messages, the handoff page, logs or command-line echo; report only "written, N characters">
- After 2-3 failures, stop and report to the coordinator; don't keep forcing it

## Deliverables
- <file path> -- <one-line acceptance criterion>
- {{HANDOFF_DIR}}/{{WORKER}}.md -- says "wrapped up", which files changed, items that need a human decision (if any)
- Branch `w/{{WORKER}}` rebased onto the latest base branch and pushed; if the project uses PRs, include the draft PR link
- When everything is done, report "{{WORKER}} ready to wrap up, branch w/{{WORKER}}, PR <link|none>, pi spend $<x>, pi commits <range|none>" to the coordinator, with the deliverable paths
<!-- template:end -->
