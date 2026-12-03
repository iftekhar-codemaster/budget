# BRIEFING — 2026-12-01T15:50:30Z

## Mission
Survey HisabMate's app entry, router, notifications, shell, and UI feature slices (`TASK_02`..`TASK_06`), documenting existing inventory, per-task gap analysis, cross-slice interface contracts, and opaque-box E2E entry points. (COMPLETE)

## 🔒 My Identity
- Archetype: Explorer (`teamwork_preview_explorer`)
- Roles: Read-only investigation & synthesis (`explorer_survey_3`)
- Working directory: `/home/antigravity/iftekhar-codemaster/budget`
- State folder: `/home/antigravity/iftekhar-codemaster/budget/.agents/teamwork/explorer_survey_3`
- Original parent: `fa925a189d507c4361e9038e51f24304`
- Milestone: Step 0 Survey

## 🔒 Key Constraints
- Read-only investigation — do NOT modify any repository files outside `/home/antigravity/iftekhar-codemaster/budget/.agents/teamwork/explorer_survey_3`.
- Maintain `DISPATCH.md`, `BRIEFING.md`, `progress.md`, and `handoff.md` in `/home/antigravity/iftekhar-codemaster/budget/.agents/teamwork/explorer_survey_3`.
- Cite exact file paths and line numbers for all observations.

## Current Parent
- Conversation ID: `fa925a189d507c4361e9038e51f24304`
- Updated: 2026-12-01T15:50:30Z

## Investigation State
- **Explored paths**: `ORIGINAL_REQUEST.md`, `AGENTS.md`, `docs/tasks/TASK_01_*.md`..`TASK_06_*.md`, `docs/ARCHITECTURE.md`, `docs/AGENT_ORCHESTRATION.md`, `pubspec.yaml`, `analysis_options.yaml`, `lib/main.dart`, `lib/app.dart`, `lib/core/**`, `lib/domain/**`, `lib/data/**`, `lib/features/**`, `test/widget_test.dart`.
- **Key findings**:
  - 10 UI/bootstrap/router files exist (`main.dart`, `app.dart`, `app_router.dart`, `app_shell_screen.dart`, `dashboard_screen.dart`, `lending_screen.dart`, `contact_ledger_screen.dart`, `wallets_screen.dart`, `budget_screen.dart`, `profile_settings_screen.dart`).
  - `lib/core/notifications/`, `auth_screen.dart`, `qr_scan_screen.dart`, and all `presentation/widgets/` folders are not created yet.
  - Critical `test/widget_test.dart` regression traps identified for `TASK_02` (`findsOneWidget` on `'৳2,910'`/`'৳500'`/`'Pabo (To Receive)'` + outer vertical `ListView` drag to `'Pabo ৳500'`), `TASK_04` (`findsOneWidget` collision if wallet filter chips duplicate `'bKash'`/`'Hand Cash'`), and `TASK_06` (no `/auth` redirect in `BackendMode.mockDemo`).
  - Existing untyped `const []` Law 1 violations noted in `app_shell_screen.dart:108,112,268`, `wallets_screen.dart:18,22`, and `repository_providers.dart:143`.
- **Unexplored areas**: Out-of-scope native platform runner files (`android/**`, `ios/**`).

## Key Decisions Made
- Documented frozen constructor/route contracts, `test/widget_test.dart` regression locks, and deterministic `HostelSeedData` E2E test entry points in `handoff.md`.

## Artifact Index
- `/home/antigravity/iftekhar-codemaster/budget/.agents/teamwork/explorer_survey_3/DISPATCH.md` — Dispatch log
- `/home/antigravity/iftekhar-codemaster/budget/.agents/teamwork/explorer_survey_3/BRIEFING.md` — Persistent working memory
- `/home/antigravity/iftekhar-codemaster/budget/.agents/teamwork/explorer_survey_3/progress.md` — Liveness heartbeat & step log
- `/home/antigravity/iftekhar-codemaster/budget/.agents/teamwork/explorer_survey_3/handoff.md` — Complete 5-component Step 0 UI/Router/Notifications survey report
