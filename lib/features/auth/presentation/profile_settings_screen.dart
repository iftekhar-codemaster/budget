import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/utils/id_generator.dart';
import '../../../data/mock/hostel_seed_data.dart';
import '../../../data/providers/repository_providers.dart';

/// Hostel ID (`shortCode`), 1-on-1 QR Friend Connect, bKash Receipt Number,
/// and Nightly 10:00 PM Local Reminder settings.
/// (Owned for full Auth + QR Scanner + Notification expansion by `TASK_06`).
class ProfileSettingsScreen extends ConsumerWidget {
  const ProfileSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = switch (ref.watch(currentUserProvider)) {
      AsyncData(:final value) when value != null => value,
      _ => HostelSeedData.demoUser,
    };

    final qrPayload = IdGenerator.buildConnectQrPayload(
      uid: user.uid,
      shortCode: user.shortCode,
      displayName: user.displayName,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Hostel ID, QR & Reminders')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Text(
                    user.displayName,
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text('Hostel Connect Code: ${user.shortCode}'),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: QrImageView(
                      data: qrPayload,
                      size: 180,
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: user.shortCode));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Copied Hostel Code ${user.shortCode}'),
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded),
                    label: Text('Copy Code (${user.shortCode})'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: SwitchListTile(
              value: user.nightlyReminderEnabled,
              title: const Text(
                'Nightly 10:00 PM Anti-Forgetting Reminder',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'Gentle local ping: "Did you lend or spend 40/50 Tk today?"',
              ),
              onChanged: (enabled) {
                ref.read(authRepositoryProvider).updateProfile(
                      user.copyWith(nightlyReminderEnabled: enabled),
                    );
              },
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: ListTile(
              leading: const Icon(Icons.phone_android_rounded),
              title: const Text('Receipt bKash Number'),
              subtitle: Text(user.bkashNumber ?? 'Not set'),
            ),
          ),
        ],
      ),
    );
  }
}
