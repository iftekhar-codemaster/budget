import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/legal_documents.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/external_url_launcher.dart';
import '../../../core/widgets/app_toast.dart';

/// Offline-ready viewer for HisabMate's Terms & Conditions and Privacy Policy.
class LegalDocumentScreen extends ConsumerWidget {
  const LegalDocumentScreen({
    super.key,
    required this.documentType,
  });

  final String documentType;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final doc = LegalDocuments.byType(documentType);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hairline = AppColors.hairlineFor(theme.brightness);
    final accent = AppColors.accentFor(theme.brightness);

    return Scaffold(
      appBar: AppBar(
        title: Text(doc.title),
        actions: [
          IconButton(
            tooltip: 'Copy summary',
            icon: const Icon(Icons.copy_rounded),
            onPressed: () async {
              final text =
                  '${doc.title} (Effective ${doc.effectiveDate})\n\n${doc.summary}\n\n${doc.sections.map((s) => '${s.heading}\n${s.body}').join('\n\n')}';
              await Clipboard.setData(ClipboardData(text: text));
              if (!context.mounted) return;
              AppToast.show(context, message: 'Copied ${doc.title}');
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.indigoStart
                        .withValues(alpha: isDark ? 0.16 : 0.08),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AppColors.indigoStart.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Effective ${doc.effectiveDate}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        doc.summary,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                for (final section in doc.sections) ...[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color:
                          isDark ? AppColors.darkCard : AppColors.lightSurface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: hairline),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          section.heading,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          section.body,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  onPressed: () => ExternalUrlLauncher.openOrCopy(
                    context,
                    doc.githubUrl,
                    label: doc.title,
                  ),
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('View on GitHub'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
