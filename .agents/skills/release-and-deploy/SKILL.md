---
name: release-and-deploy
description: Release checklist for HisabMate — version bump, Neon backend deploy, GitHub Actions signed APK release, and in-place upgrade verification.
---

# Release & Deploy (HisabMate)

## Exact Files to Bump
1. `pubspec.yaml` — `version: X.Y.Z+BUILD`
2. `lib/core/config/app_build_info.dart` — `APP_VERSION` (`defaultValue: 'X.Y.Z'`) and `APP_BUILD_NUMBER` (`defaultValue: BUILD`)
3. `lib/core/constants/legal_documents.dart` — prepend a `ChangelogEntry` at the top of `changelog`

## Backend Deploy (Neon Functions)
Only run when `backend/` changed:
```bash
neon deploy --yes
```
Deploys `backend/src/index.ts` (declared in `neon.ts`) to the linked `production` branch (`br-old-surf-br2neosr`, project `snowy-haze-34226184`). Do not print `.env.local` or secrets.

## Tag & Build Android APK
CI workflow: `.github/workflows/release-apk.yml` (repo `itxiftekhar/budget`).
- Uses persistent keystore from GitHub Secrets (`ANDROID_KEYSTORE_*`), so APKs install in-place over previous releases.
- Build number in CI uses `max(100 + GITHUB_RUN_NUMBER, pubspecBuild)`.
- Trigger release:
```bash
git add -A && git commit -m "feat: <summary> (vX.Y.Z)"
git tag vX.Y.Z
git push origin main && git push origin vX.Y.Z
```
- Confirm workflow started (avoid looping/polling unless asked):
```bash
gh run list -R itxiftekhar/budget -L 2
```
- Artifacts uploaded to `https://github.com/itxiftekhar/budget/releases/tag/vX.Y.Z`: `HisabMate-vX.Y.Z.apk` + `SHA256SUMS.txt`.

## Verification Rules
- Do NOT re-run `flutter analyze && flutter test` or `npm run typecheck && npm test` if they already passed for the exact commit being released (especially if the user asked to skip reruns).
