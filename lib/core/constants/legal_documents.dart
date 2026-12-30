/// Offline structured legal & release-notes content rendered inside
/// `/legal/:docType` and `/about` without requiring network connectivity.
class LegalSection {
  const LegalSection({
    required this.heading,
    required this.body,
  });

  final String heading;
  final String body;
}

class LegalDocument {
  const LegalDocument({
    required this.id,
    required this.title,
    required this.effectiveDate,
    required this.summary,
    required this.githubUrl,
    required this.sections,
  });

  final String id;
  final String title;
  final String effectiveDate;
  final String summary;
  final String githubUrl;
  final List<LegalSection> sections;
}

class ChangelogEntry {
  const ChangelogEntry({
    required this.version,
    required this.date,
    required this.highlights,
  });

  final String version;
  final String date;
  final List<String> highlights;
}

class LegalDocuments {
  const LegalDocuments._();

  static const LegalDocument termsAndConditions = LegalDocument(
    id: 'terms',
    title: 'Terms & Conditions',
    effectiveDate: 'December 28, 2026',
    summary:
        'HisabMate is a personal, offline-first bookkeeping ledger for hostel micro-loans, wallets, and budgets — not a bank, wallet provider, or MFS.',
    githubUrl:
        'https://github.com/itxiftekhar/budget/blob/main/TERMS_AND_CONDITIONS.md',
    sections: <LegalSection>[
      LegalSection(
        heading: '1. Personal Ledger Purpose (Not a Bank or MFS)',
        body:
            'HisabMate tracks informal 1-on-1 loans (Pabo / Debo), wallet balances (Hand Cash, bKash, Nagad, custom), and monthly budgets. It does not hold, transmit, or settle real money and does not connect to bank or MFS accounts.',
      ),
      LegalSection(
        heading: '2. Accuracy & Shared 1-on-1 Entries',
        body:
            'Amounts are stored as exact integer paisa (৳1 = 100 paisa). You are responsible for reviewing entries you record. Shared entries between two linked roommates are visible to both participants, and either may flag a dispute or soft-delete a mistaken record.',
      ),
      LegalSection(
        heading: '3. Account Security & Acceptable Use',
        body:
            'Keep your sign-in credentials private. Do not use HisabMate for harassment, unlawful activity, or recording fraudulent balances.',
      ),
      LegalSection(
        heading: '4. Availability & App Updates',
        body:
            'HisabMate runs offline-first with local caching and syncs to Neon Postgres when connected. New signed APK updates are published on GitHub Releases and can be checked inside About HisabMate.',
      ),
      LegalSection(
        heading: '5. Account & Data Deletion',
        body:
            'You may permanently delete your account and cloud-synced ledger anytime from Profile → Delete Account & Cloud Data. Uninstalling the app clears local cached data.',
      ),
    ],
  );

  static const LegalDocument privacyPolicy = LegalDocument(
    id: 'privacy',
    title: 'Privacy Policy',
    effectiveDate: 'December 28, 2026',
    summary:
        'We store only what is needed to sync your wallets, budgets, and 1-on-1 Khata with Neon Auth & Postgres. We never sell data or include ad trackers.',
    githubUrl:
        'https://github.com/itxiftekhar/budget/blob/main/PRIVACY_POLICY.md',
    sections: <LegalSection>[
      LegalSection(
        heading: '1. Data We Collect',
        body:
            'Email, display name, generated 6-char Hostel Connect Code, optional BD phone and bKash/Nagad receipt numbers, wallets, personal transactions, monthly budgets, offline local contacts, and 1-on-1 loan entries. Passwords are handled directly by Neon Auth and never readable by the API.',
      ),
      LegalSection(
        heading: '2. How Your Data Is Used',
        body:
            'To authenticate you, sync your ledger across devices, link roommates 1-on-1, and schedule on-device nightly reminders. Shared loan entries are restricted strictly to the two linked participants.',
      ),
      LegalSection(
        heading: '3. Device Permissions',
        body:
            'Internet is used for Neon cloud sync and optional GitHub Release update checks. Camera (optional) scans roommate QR codes on-device without uploading images. Notifications (optional) trigger your local nightly reminder.',
      ),
      LegalSection(
        heading: '4. Export & Permanent Deletion',
        body:
            'Use Profile → Export Ledger Backup (JSON) to save your own copy anytime. Use Profile → Delete Account & Cloud Data to permanently remove your Neon Auth account and delete all synced ledger data.',
      ),
      LegalSection(
        heading: '5. Transport & Auth Security',
        body:
            'All network traffic uses HTTPS/TLS. Every API request requires encrypted, short-lived session tokens verified server-side with owner and participant authorization checks.',
      ),
    ],
  );

  static const List<ChangelogEntry> changelog = <ChangelogEntry>[
    ChangelogEntry(
      version: 'v1.8.0',
      date: '2026-12-30',
      highlights: <String>[
        'Wallet opening balances are now timestamped as of today so older loans never deduct from your current cash, bKash, or Nagad.',
        'Added Date & Time pickers to Quick Log and Settle Up — loans dated before a wallet was set up update Khata only (labeled Pre-wallet).',
        'Fixed Quick Log contact pre-selection when opened directly from a friend\'s ledger.',
      ],
    ),
    ChangelogEntry(
      version: 'v1.7.1',
      date: '2026-12-29',
      highlights: <String>[
        'Edit Khata contacts: rename, update phone & role, and pin/unpin from the 3-dot menu or long-press.',
        'Safely delete Khata contacts: only once they are fully settled, with a 1-tap Settle Up shortcut when a balance is still open.',
        'Offline-safe: edits and deletes queue on-device and sync automatically when you are back online.',
      ],
    ),
    ChangelogEntry(
      version: 'v1.7.0',
      date: '2026-12-29',
      highlights: <String>[
        'Purposeful, Reduce Motion–aware animation system across navigation, cards, sheets, gauges, charts, and onboarding.',
        'Redesigned Profile & Settings hub with identity hero, inline QR pass, and grouped Material 3 settings sections with WCAG AA contrast.',
        'Production-ready consumer UX: removed internal/debug controls and sanitized error messages throughout the app.',
      ],
    ),
    ChangelogEntry(
      version: 'v1.6.0',
      date: '2026-12-29',
      highlights: <String>[
        'Redesigned first-time welcome flow with a 3-step swipeable tour (Next → Next → Sign Up) and custom HisabMate illustrations.',
        'Returning users now land directly on a clean "Hi, Welcome Back" Login screen with Remember Me email persistence and a 3-Step Tour replay link.',
        'Streamlined Sign Up screen with an expandable optional BD Phone & bKash drawer and multi-color Google Sign-In pill button.',
        'Clearer Google Sign-In guidance when an email already has an Email & Password account.',
      ],
    ),
    ChangelogEntry(
      version: 'v1.5.0',
      date: 'Dec 2026',
      highlights: <String>[
        'Enabled Google Sign-In on mobile via secure browser sign-in.',
        'Icon-only floating bottom navigation bar with auto-sync on resume & tab switches.',
        'Automatic two-way pinned roommate linking when adding via QR or Hostel Code.',
        'Improved Android notification icon, permission prompts, and nightly reminder reliability.',
        'Interactive Effective Net & Safe Today formula breakdown sheet, live cycle day countdown, local timezone normalization, and decluttered UX.',
      ],
    ),
    ChangelogEntry(
      version: 'v1.4.0',
      date: 'Dec 2026',
      highlights: <String>[
        'Persistent release signing key & monotonic CI build numbers for seamless in-place APK updates.',
        'New HisabMate Wallet Logo, Android Adaptive/Themed Icons, notification icon, and native + Flutter splash screen.',
        'Clean com.iftekhar.hisabmate app ID and unified brand copy across Android and Web.',
        'In-app About & Updates screen with GitHub Release APK checker, Terms & Conditions, and Privacy Policy.',
        'Self-service Account & Cloud Data Deletion and 1-tap JSON ledger backup export.',
      ],
    ),
    ChangelogEntry(
      version: 'v1.3.0',
      date: 'Dec 2026',
      highlights: <String>[
        'Live cloud sync and account sign-in with offline-first local storage.',
        '4-step First-Time Setup flow with atomic save.',
        '5th Profile tab in bottom navigation unifying all settings, theme persistence, and sync status.',
      ],
    ),
    ChangelogEntry(
      version: 'v1.2.1',
      date: 'Dec 2026',
      highlights: <String>[
        'Fixed Android APK ZIP padding & signing verification (v1/v2/v3 + zipalign + jarsigner).',
      ],
    ),
    ChangelogEntry(
      version: 'v1.0.0',
      date: 'Dec 2026',
      highlights: <String>[
        'Initial release: 1-on-1 Khata (Pabo/Debo), multi-wallet coupling, bKash Cash-Out fee split, and monthly budget.',
      ],
    ),
  ];

  static LegalDocument byType(String docType) {
    return docType.toLowerCase() == 'privacy'
        ? privacyPolicy
        : termsAndConditions;
  }
}
