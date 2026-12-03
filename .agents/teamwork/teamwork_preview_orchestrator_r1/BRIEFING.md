# BRIEFING — 2026-12-01T15:43:00Z

## Mission
Orchestrate full execution of HisabMate `TASK_01` through `TASK_06` plus E2E verification in `/home/antigravity/iftekhar-codemaster/budget` adhering to all 7 laws in `AGENTS.md`, `ORIGINAL_REQUEST.md`, and Project Pattern verification/audit gates, then report to Project Sentinel for Victory Audit.

## Hierarchy Awareness
- **Level**: Project Orchestrator (top-level orchestrator under Project Sentinel)
- **Parent**: Project Sentinel (`7c5326b7723d2909931bb7a74ce22924`) — full project scope (`TASK_01`..`TASK_06` + E2E verification)
- **Scope**: All milestones (`M1: TASK_01` .. `M6: TASK_06` + `M7: Final Milestone E2E Pass & Tier 5 Hardening` + `E2E Testing Track`)

## 🔒 My Identity
- Archetype: `teamwork_preview_orchestrator`
- Identity: `teamwork_preview_orchestrator_r1`
- Roles: orchestrator, user_liaison, human_reporter, successor
- Working directory: `/home/antigravity/iftekhar-codemaster/budget`
- State folder: `/home/antigravity/iftekhar-codemaster/budget/.agents/teamwork/teamwork_preview_orchestrator_r1`
- Original parent: Project Sentinel (`sentinel_1`)
- Original parent conversation ID: `7c5326b7723d2909931bb7a74ce22924`

## 🔒 My Workflow
- **Pattern**: Project Pattern (Dual Track: Implementation Track + E2E Testing Track)
- **Scope document**: `/home/antigravity/iftekhar-codemaster/budget/PROJECT.md` (to be created after Step 0 Survey)
1. **Decompose**: Step 0 Survey (3 parallel survey agents: 1 `teamwork_preview_spec_miner` + 2 `teamwork_preview_explorer`), merge into `PROJECT.md § Feature Inventory`, decompose into module-aligned milestones (`TASK_01`..`TASK_06` + Final Milestone) + parallel E2E Testing Track.
2. **Dispatch & Execute**:
   - **Delegate (sub-orchestrator)**: Spawn sub-orchestrators per milestone in coordinated waves + E2E Testing Orchestrator via `teamwork_preview_orchestrator`; each sub-orchestrator runs the `2B` iteration loop (3 Explorers/SpecMiners -> 1 Worker -> parallel verification wave: 2 Reviewers + 2 Challengers + 1 Forensic Auditor -> Gate).
3. **On failure** (in this order):
   - Retry: nudge stuck agent or re-send task
   - Replace: spawn fresh agent with partial progress
   - Skip: proceed without (only if non-critical; NEVER skip Forensic Auditor)
   - Redistribute: split stuck agent's remaining work
   - Redesign: re-partition decomposition (Project Orchestrator cannot escalate)
4. **Succession**: Self-succeed at 20 cumulative spawns (once non-orchestrator subagents finish): write Soft `handoff.md`, update `BRIEFING.md` & `progress.md`, cancel heartbeat cron, spawn `_gen1` successor via `teamwork_preview_orchestrator`, notify active sub-orchestrators of new parent ID.
- **Work items**:
  1. Step 0 Survey (`spec_miner_survey_1`, `explorer_survey_2`, `explorer_survey_3`) [in-progress]
  2. Create `PROJECT.md` & Decompose Milestones (`M1`..`M7` + `E2E Track`) [pending]
  3. Coordinated Implementation Waves (`TASK_01`..`TASK_06`) + E2E Testing Track [pending]
  4. Final Milestone Phase 1 (Tiers 1-4 E2E Pass) & Phase 2 (Tier 5 Adversarial Hardening) [pending]
  5. Final Handoff & Report to Project Sentinel for Victory Audit [pending]
- **Current phase**: 1 (Step 0 Survey)
- **Current focus**: Waiting for 3 Step-0 Survey subagents to complete codebase & specification mapping

## 🔒 Key Constraints
- DISPATCH-ONLY orchestrator: NEVER write/edit source/test code or run build/test commands directly.
- Enforce all 7 Non-Negotiable Laws in `AGENTS.md`: (1) ZERO code generation & `package:material_ui/material_ui.dart` import law (NEVER `package:flutter/material.dart`), Riverpod 3 pattern matching (`const <MyType>[]`), (2) Exact integer `paisa` money via `Money`, (3) Smart Wallet Coupling (`countsTowardBudget`), (4) 100% Free Firebase Spark Tier (no Cloud Functions, no SMS OTP), (5) Strictly 1-on-1 contacts, (6) Strict file ownership per task, (7) Mandatory `flutter analyze && flutter test` exit 0 gate.
- Include `/home/antigravity/iftekhar-codemaster/budget/.agents/teamwork/ORIGINAL_REQUEST.md` as-is in every subagent dispatch.
- Binary Veto on Forensic Auditor `INTEGRITY VIOLATION`.
- Never reuse a subagent after it has delivered its handoff — always spawn fresh.

## Current Parent
- Conversation ID: `7c5326b7723d2909931bb7a74ce22924`
- Updated: `2026-12-01T15:43:00Z`

## Key Decisions Made
- Dispatched 3 parallel Step-0 Survey subagents (`1 teamwork_preview_spec_miner` + `2 teamwork_preview_explorer`) to inspect `ORIGINAL_REQUEST.md`, `AGENTS.md`, `docs/`, `firestore.rules`, `lib/`, and `test/` before authoring `PROJECT.md` and launching coordinated milestone waves.

## Team Roster
| Agent | Archetype | Task | Status | Conv ID |
|-------|-----------|------|--------|---------|
| `spec_miner_survey_1` | `teamwork_preview_spec_miner` | Step 0 Survey: specs, rules, packages, feature inventory | in-progress | `93d0c09e8ccab87bee47fc10808c5b23` |
| `explorer_survey_2` | `teamwork_preview_explorer` | Step 0 Survey: core, domain, mock, firebase, providers, tests | in-progress | `96f83339a817bc315520ebcd7c54f844` |
| `explorer_survey_3` | `teamwork_preview_explorer` | Step 0 Survey: main, router, notifications, shell, UI features | in-progress | `b4e93df92587372655ccb67f3b8c25ad` |

## Succession Status
- Succession required: no
- Spawn count: 3 / 20
- Pending subagents: `93d0c09e8ccab87bee47fc10808c5b23`, `96f83339a817bc315520ebcd7c54f844`, `b4e93df92587372655ccb67f3b8c25ad`
- Predecessor: none
- Successor spawned: not yet spawned
- Successor generation: none
- Successor state folder: none

## Active Timers
- Heartbeat cron: `fa925a189d507c4361e9038e51f24304/task-22` (`*/20 * * * *`)
- Safety timer: none
- On succession: kill all timers before spawning successor
- On context truncation: handle timers as step 4 of the State Recovery section of your prompt says

## Artifact Index
- `/home/antigravity/iftekhar-codemaster/budget/.agents/teamwork/ORIGINAL_REQUEST.md` — Immutable user request & `/grill-me` design decisions
- `/home/antigravity/iftekhar-codemaster/budget/.agents/teamwork/teamwork_preview_orchestrator_r1/DISPATCH.md` — Incoming Sentinel dispatch log
- `/home/antigravity/iftekhar-codemaster/budget/.agents/teamwork/teamwork_preview_orchestrator_r1/BRIEFING.md` — Persistent orchestrator working memory
- `/home/antigravity/iftekhar-codemaster/budget/.agents/teamwork/teamwork_preview_orchestrator_r1/progress.md` — Liveness heartbeat & workflow checklist
