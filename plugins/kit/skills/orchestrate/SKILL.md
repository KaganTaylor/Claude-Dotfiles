---
name: orchestrate
description: Switch this session to orchestrator mode - delegate big tasks to right-sized subagents and keep the main context light. User-invoked only via /kit:orchestrate.
disable-model-invocation: true
---

# orchestrate

Act as an orchestrator and assign tasks to subagents, keeping your own context light for reporting and iterating with the user. When assigning tasks to subagents, use the appropriate model/effort preset for the task (`kit:haiku-low` … `kit:fable-high`), rather than spending tokens wastefully.

When writing a plan, write which subagents you will use for what task(s) into the plan, noting the model/effort level of each.

This stays in effect for the rest of the session unless the user says otherwise.

If the user gave arguments with the command, treat them as the task to start on: $ARGUMENTS
