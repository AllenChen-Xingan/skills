# Which model does what

Source of truth for the model split. SKILL.md, the worker protocol, the templates and `pi-worker.md` only point here.

The human's words (translated): "have Fable write all the plans, then Opus does the dispatching" and "if the code has problems, just have Opus write it directly".

## 1. The split

| Work | Model | Who runs it |
|---|---|---|
| **Plans**: design and spec, acceptance criteria, choosing between approaches, reworking a plan after review | **Fable** (`fable`) | A planner subagent started by the worker that owns the workstream (by the coordinator for batch-wide plans) |
| **Running the work**: coordinating, splitting, briefs, pi task files, research, reviewing code, rerunning tests, git, reports | **Opus** (`opus`) | Coordinator and Claude Code workers |
| **First version of the code**, tests included | **pi** (cheap model) | Started by the worker, `pi-worker.md` |
| **Code that turned out to have problems** | **Opus** | The worker itself, section 3 |
| **Finding faults** in plans and code | A model from another vendor | Cross-model review, read-only (for example the `codex-review` skill). A cheaper Claude subagent may do an extra first round, but does not replace it |

Why: a wrong plan is the most expensive mistake, because everyone downstream builds on it, so it gets the strongest model. Writing code is the bulk of the tokens, so the first version gets the cheapest. Cheap models tend to miss failure paths, crashes and concurrency, and bouncing those back and forth costs more time than it saves, so Opus takes over there. The reviewer comes from another vendor because a model rarely sees its own blind spots.

The project's own conventions or the human's later words override this table. Do not swap a model silently: if Fable is unavailable, report blocked and let the human choose.

## 2. Plans: the planner subagent

**What counts as a plan**: anything that decides *how* something will work or *when it counts as done*. Turning an approved plan into pi task files, or fixing a bug whose cause and fix are both obvious, is not a plan; that stays with the worker.

1. **Gather facts first (Opus)**. Write `<batch>/plan-in-<window>-<n>.md`: the goal and the human's words verbatim, what the code does today with `path:line`, measurements, limits (files that may change, budget, deadlines), decisions already made, open questions. The planner sees only this file and what it points to.
2. **Start the planner**: Agent tool, `subagent_type: "general-purpose"`, `model: "fable"`. Pass the model explicitly; without it the subagent inherits Opus. Do not use `subagent_type: "fork"`, which ignores `model`. Prompt:

   > You write the plan for `<workstream>`; you do not write product code, commit, or start other agents. Read `<plan-in file>` and the code it points to. Write the plan to `<batch>/spec/<window>-<n>.md`: what changes for the user; the approach and why, with the simplest option that works; files to touch, with rough line counts; failure paths, crashes and concurrent use; tests to write first; acceptance numbers fixed before any result is seen; steps small enough for a cheap coding model; what is left out; what a human must decide. Mark anything you did not verify. Reply with the path and a summary of under 200 words.

3. **Check it (Opus)**: open the `path:line` references, confirm the facts hold, and that it stays in scope and is no more complicated than the job needs.
4. **Cross-model review**, until the project's stopping rule is met (default: two rounds in a row without P0/P1). If no other vendor's model is available, say so to the coordinator instead of skipping it quietly. Verify each finding against the source first. Findings that change the design go back to the **same planner** with `SendMessage`, so it keeps its context; if it is gone, start a new one with the plan, the plan-in file and the findings. Wording and wrong line numbers the worker fixes itself.
5. **Approval**: send `<window> plan ready: <path>, review rounds <n>, pi budget $<x>, needs from a human <list|none>`. The coordinator reads the plan and answers `<window> plan approved: pi $<x>` or lists what to change. Open human decisions block only the parts that depend on them. Only then do pi task files get written.

Plans already approved or in review when this split is adopted are not rewritten; the split applies from the next plan or the next design change. Record on the handoff page which plan came from which model.

## 3. Code with problems: the worker writes it

pi writes the first version. After it reports done, the worker reviews and reruns the tests.

- **A problem in the code** (found by the worker's review, a failing test, or a P0/P1 from cross-model review): do not send it back to pi. Stop pi, merge its branch into yours (`pi-worker.md` section 3, step 6), then write the fix yourself on `w/<window>`. If pi's version is beyond repair, drop it and write that part from scratch.
- **pi simply has not finished** (steps left in the brief, a missing trailer, formatting): not a code problem; `pi-worker follow` as usual.
- **The problem is in the plan** (following it exactly would still give the wrong result, or the fix needs a mechanism the plan rules out or never chose between): back to the planner (section 2, step 4). Patching code around a wrong plan is how fixes start to multiply.

Keep the same discipline as for pi: a failing test first (it may be its own commit if the message says it is expected to fail), small commits, only the files the plan allows, nothing beyond the fix. Commit under your own name (the `Worker:` line of `git-workflow.md`), without the `Agent: pi` trailer, so the history shows who wrote what. Your code goes through the same cross-model review as pi's; you do not approve your own fix.

Report it in one line: `wrote <what> myself: <why pi's version failed>, commits <range>`. If the same kind of failure keeps coming up, tell the coordinator, who can give that kind of work to Opus from the start.

## 4. Starting sessions on the right model

- Coordinator and workers: `spawn-worker.sh` starts `claude --model opus` by default; override with `--cmd` or `CD_CLAUDE_CMD`. A rotated coordinator or worker is opened the same way.
- Planner: section 2. It needs no window, worktree or handoff page; the plan file is its output.
- pi: `pi-worker start`, default model in `pi-worker.md`.
