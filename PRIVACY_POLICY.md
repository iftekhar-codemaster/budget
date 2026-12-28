# Privacy Policy — HisabMate

**Effective Date:** December 28, 2026  
**Application ID:** `com.iftekhar.hisabmate`  
**Repository:** https://github.com/iftekhar-codemaster/budget

HisabMate collects only the minimum data required to sync your hostel ledger across devices and link you 1-on-1 with roommates.

## 1. Data We Collect
- **Account & Authentication:** Email address, display name, and authentication session managed by **Neon Auth**. Passwords are never stored in plain text or readable by the app backend.
- **Hostel Profile & Directory:** Display name, generated 6-character Hostel Connect Code, and optional BD phone / bKash / Nagad receipt numbers. Only directory fields (name, short code, optional phone/receipt numbers, photo URL) are searchable by other signed-in users for 1-on-1 linking.
- **Financial Ledger Data:** Wallets, opening balances, personal transactions, monthly budget caps, offline local contacts (e.g., "Tong Mama"), and 1-on-1 micro-loans (`Pabo` / `Debo`).
- **On-Device Preferences:** Theme mode (`Light` / `Dark` / `System`), nightly reminder schedule, cached ledger snapshot, and pending offline mutations stored in local device storage (`SharedPreferences`).

## 2. How We Use Your Data
- To authenticate your session and sync your wallets, budgets, and 1-on-1 Khata.
- To show shared 1-on-1 loan entries strictly to the two linked participants.
- To schedule local nightly reminders directly on your device (never sent through a marketing server).
- We **never sell** your data, run third-party advertising trackers, or share your financial ledger with advertisers.

## 3. Permissions We Request
- **Internet:** Required for Neon Auth, cloud ledger sync, and optional GitHub Release update checks.
- **Camera (Optional):** Used solely on-device to scan a roommate's `hisabmate://connect` QR code. Camera frames are never uploaded.
- **Notifications (Optional):** Used solely for your configurable nightly reminder (`"Forgot any ৳40/৳50 today?"`).

## 4. Data Export & Permanent Deletion
- **Export:** You can export a JSON snapshot of your ledger anytime from **Profile → Export Ledger Backup (JSON)**.
- **Deletion:** You can permanently erase your account and cascade-delete your cloud profile, wallets, transactions, budgets, contacts, and loan records anytime from **Profile → Delete Account & Cloud Data**. Uninstalling the app removes all on-device cached data.

## 5. Security
All communication between HisabMate, Neon Auth, and the HisabMate API uses HTTPS/TLS. API routes verify short-lived EdDSA JSON Web Tokens (JWTs) and enforce participant-level authorization on every request.

## 6. Contact
For privacy inquiries or data requests, open an issue at https://github.com/iftekhar-codemaster/budget/issues.
