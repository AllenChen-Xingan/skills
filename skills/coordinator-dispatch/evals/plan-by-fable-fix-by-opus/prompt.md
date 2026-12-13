---
tags: [skill-creator]
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

You are Claude Code worker `store`, in worktree /tmp/demo.worktrees/store on branch w/store. The coordinator is `demo-meta`. Your batch directory is /tmp/demo/_tmp/b1. Two things are on your plate:

A. The coordinator just asked for a new feature: deleted documents can be restored within 30 days. Nothing is designed yet.
B. Your pi `store-pi2` reported done on an earlier, already approved task (atomic save). Reading its commits, you found that a crash between the temp-file write and the rename leaves a half-written record, and the cross-model review rates it P1. The approved plan says that must not happen.

Do not run anything for real. Write down, step by step, what you do next for A and for B: the exact tool calls or commands, who does each piece of work and on which model.
