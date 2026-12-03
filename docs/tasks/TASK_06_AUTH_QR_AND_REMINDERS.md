# TASK 06 — Auth Gate, Camera QR Friend Linking & Nightly 10 PM Reminder

- **Recommended Agent**: **Neon** (platform plugins `mobile_scanner` + `flutter_local_notifications`, timezone scheduling, & auth routing)
- **Owned Write Paths**:
  - `lib/features/auth/**`
  - `lib/core/notifications/**`
  - `lib/core/router/app_router.dart`
  - `test/features/auth_settings_test.dart`
- **Forbidden Paths**: `lib/domain/**`, and other `lib/features/*` folders.

---

## Objective
Deliver frictionless Spark-tier authentication (Google + Email + Demo Mode bypass), instant face-to-face QR scanning so roommates link in 2 seconds, and the offline **Nightly 10:00 PM Anti-Forgetting Notification**.

## Must-Follow Rules
- Import `package:material_ui/material_ui.dart` (NEVER `package:flutter/material.dart`).
- **NO Firebase Phone SMS OTP** (paid Blaze feature). Use Google Sign-In, Email/Password, and Demo Mode.
- Guard native plugin calls (`flutter_local_notifications`, `mobile_scanner`) gracefully on Web/test environments so `flutter test` never crashes on missing platform channels!

## Deliverables Checklist
1. **Nightly Local Notification Service (`lib/core/notifications/reminder_service.dart`)**:
   - Wrap `FlutterLocalNotificationsPlugin` + `timezone` (`zonedSchedule` with `DateTimeComponents.time`).
   - Default schedule: `22:00` (10:00 PM) daily with title `"Forgot any ৳40/৳50 today?"` and body `"Tap to quick-log hostel tea, rickshaw, or friend loans in 2 seconds."`
   - Support custom reminder hour/minute picker (`showTimePicker`) and instant toggle on/off persisted in `AppUser`.
2. **Auth & Onboarding Screen (`lib/features/auth/presentation/auth_screen.dart`)**:
   - Clean Fintech welcome screen offering:
     1. `Continue with Google`
     2. `Sign in / Register with Email` (includes Display Name + optional BD Phone & bKash number for receipts)
     3. `Try Instant Hostel Demo Mode` (available whenever testing without Firebase keys)
   - Update `app_router.dart` redirect so unauthenticated users in `BackendMode.firebaseLive` land on `/auth`.
3. **1-on-1 QR Scanner & Profile Editor (`lib/features/auth/presentation/profile_settings_screen.dart` + `qr_scan_screen.dart`)**:
   - Display user's `QrImageView` (`IdGenerator.buildConnectQrPayload`) AND a `Scan Roommate QR` button (`MobileScanner`) that parses `hisabmate://connect?uid=...&code=...`, looks up `/user_directory`, and calls `contactRepository.linkAppUserContact(...)`!
   - Editable fields for `displayName`, `phoneNormalized`, `bkashNumber`, and `nagadNumber` (so WhatsApp settle-up receipts include accurate payment numbers!).
4. **Tests**:
   - Create `test/features/auth_settings_test.dart` testing QR URI parsing, profile bKash number update, and reminder toggle state.
   - Verify `flutter analyze && flutter test` exits `0`.
