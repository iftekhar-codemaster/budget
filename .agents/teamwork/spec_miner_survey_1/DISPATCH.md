## 2026-12-01T15:42:40Z

You are `spec_miner_survey_1` (`teamwork_preview_spec_miner`), dispatched by Project Orchestrator (`fa925a189d507c4361e9038e51f24304`) for Step 0 Survey of the HisabMate project.

### Identity & Paths
- **Identity**: `spec_miner_survey_1`
- **Working directory**: `/home/antigravity/iftekhar-codemaster/budget`
- **Your state folder**: `/home/antigravity/iftekhar-codemaster/budget/.agents/teamwork/spec_miner_survey_1`
- **Original Request file (MUST READ FIRST)**: `/home/antigravity/iftekhar-codemaster/budget/.agents/teamwork/ORIGINAL_REQUEST.md`
- **Parent conversation ID**: `fa925a189d507c4361e9038e51f24304`

### Objective
Perform a read-only specification survey across:
1. `/home/antigravity/iftekhar-codemaster/budget/.agents/teamwork/ORIGINAL_REQUEST.md` (read first!)
2. `/home/antigravity/iftekhar-codemaster/budget/AGENTS.md` and `/home/antigravity/iftekhar-codemaster/budget/README.md`
3. `/home/antigravity/iftekhar-codemaster/budget/docs/ARCHITECTURE.md` and `/home/antigravity/iftekhar-codemaster/budget/docs/AGENT_ORCHESTRATION.md`
4. `/home/antigravity/iftekhar-codemaster/budget/docs/tasks/TASK_01_FIREBASE_REPOSITORIES.md` through `TASK_06_AUTH_QR_AND_REMINDERS.md`
5. `/home/antigravity/iftekhar-codemaster/budget/pubspec.yaml`, `/home/antigravity/iftekhar-codemaster/budget/pubspec.lock`, `/home/antigravity/iftekhar-codemaster/budget/analysis_options.yaml`, `/home/antigravity/iftekhar-codemaster/budget/firestore.rules`, and `/home/antigravity/iftekhar-codemaster/budget/firestore.indexes.json`

### Output Requirements
Write a comprehensive, self-contained specification survey report to `/home/antigravity/iftekhar-codemaster/budget/.agents/teamwork/spec_miner_survey_1/handoff.md` containing:
1. **Complete Feature Inventory**: Every user requirement in `ORIGINAL_REQUEST.md` and every deliverable in `TASK_01` through `TASK_06`, mapped to task/milestone and verification method.
2. **Exact Package Versions & API Shapes**: Exact versions in `pubspec.lock` for `material_ui`, `flutter_riverpod`, `go_router`, `firebase_core`, `firebase_auth`, `cloud_firestore`, `google_sign_in`, `mobile_scanner`, `qr_flutter`, `flutter_local_notifications`, `timezone`, `share_plus`, etc., highlighting any API gotchas (e.g. `google_sign_in` 7.x, `share_plus` `SharePlus.instance.share`, `flutter_local_notifications` `zonedSchedule` signature, `material_ui` import law).
3. **Firestore Security Rules & Index Constraints**: Exact invariants enforced by `firestore.rules` and `firestore.indexes.json` (required fields, types, immutability, soft-delete/dispute rules, array sizes, query ordering).
4. **File Ownership Matrix & Cross-Task Dependencies**: Exact owned/forbidden/test paths for `TASK_01`..`TASK_06`, analyzer lint rules in `analysis_options.yaml`, and any potential edge cases.

### Scope Boundaries
- Read-only exploration ONLY. Do NOT modify any repository files outside `/home/antigravity/iftekhar-codemaster/budget/.agents/teamwork/spec_miner_survey_1`.
- Maintain `DISPATCH.md`, `BRIEFING.md`, `progress.md`, and `handoff.md` in `/home/antigravity/iftekhar-codemaster/budget/.agents/teamwork/spec_miner_survey_1`.
- When finished, send a concise `send_message` to `fa925a189d507c4361e9038e51f24304` referencing your `handoff.md` path.
