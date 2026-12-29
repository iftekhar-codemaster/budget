import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_build_info.dart';
import '../../../core/constants/legal_documents.dart';
import '../../../core/services/app_update_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/external_url_launcher.dart';
import '../../../core/widgets/animated_primitives.dart';
import '../../../core/widgets/hisab_mate_logo.dart';

/// In-app About HisabMate screen hosting brand identity, live version/build
/// metadata, GitHub Release APK update checker, changelog, legal docs, and
/// open-source licenses.
class AboutScreen extends ConsumerStatefulWidget {
  const AboutScreen({super.key});

  @override
  ConsumerState<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends ConsumerState<AboutScreen> {
  bool _checking = false;
  UpdateCheckResult? _updateResult;
  String? _updateError;

  Future<void> _checkForUpdates() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _updateError = null;
    });

    try {
      final result = await ref.read(appUpdateServiceProvider).checkForUpdate();
      if (!mounted) return;
      setState(() => _updateResult = result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _updateError = e is AppUpdateException
            ? e.message
            : 'Could not check for updates. Please try again.';
      });
    } finally {
      if (mounted) {
        setState(() => _checking = false);
      }
    }
  }

  String _formatBytes(int? bytes) {
    if (bytes == null || bytes <= 0) return '';
    final mb = bytes / (1024 * 1024);
    return ' • ${mb.toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hairline = AppColors.hairlineFor(theme.brightness);
    final accent = AppColors.accentFor(theme.brightness);
    final paboColor = AppColors.paboFor(theme.brightness);
    final deboColor = AppColors.deboFor(theme.brightness);
    final latestChangelog = LegalDocuments.changelog.first;

    return Scaffold(
      appBar: AppBar(title: const Text('About HisabMate')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
              children: [
                // 1. Brand Hero Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      children: [
                        const HisabMateLogo(size: 64, borderRadius: 20),
                        const SizedBox(height: 14),
                        Text(
                          AppBuildInfo.appName,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          AppBuildInfo.tagline,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primaryContainerFor(
                                  theme.brightness,
                                ),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                AppBuildInfo.displayVersion,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.onPrimaryContainerFor(
                                    theme.brightness,
                                  ),
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? AppColors.darkSurfaceContainer
                                    : AppColors.lightSurfaceContainer,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                AppBuildInfo.packageId,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // 2. In-App APK Update Checker
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.system_update_rounded, color: accent),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'App Updates',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Install new releases directly over your current app without losing your data.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: _checking ? null : _checkForUpdates,
                          icon: _checking
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.refresh_rounded),
                          label: Text(
                            _checking
                                ? 'Checking for updates...'
                                : 'Check for Updates',
                          ),
                        ),
                        SmoothSizeSwitcher(
                          child: _updateError != null
                              ? Padding(
                                  key: ValueKey<String>(
                                    'update_err_${_updateError!}',
                                  ),
                                  padding: const EdgeInsets.only(top: 10),
                                  child: Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: deboColor.withAlpha(24),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: deboColor.withAlpha(90),
                                      ),
                                    ),
                                    child: Text(
                                      _updateError!,
                                      style: TextStyle(
                                        color: deboColor,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                )
                              : (_updateResult != null &&
                                      !_updateResult!.isUpdateAvailable)
                                  ? Padding(
                                      key: ValueKey<String>(
                                        'update_latest_${_updateResult!.currentVersion}',
                                      ),
                                      padding: const EdgeInsets.only(top: 10),
                                      child: Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: paboColor.withAlpha(24),
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          border: Border.all(
                                            color: paboColor.withAlpha(90),
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(
                                              Icons.check_circle_rounded,
                                              color: paboColor,
                                              size: 18,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                'You are on the latest version (${_updateResult!.currentVersion}).',
                                                style: TextStyle(
                                                  color: paboColor,
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 12.5,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    )
                                  : (_updateResult != null &&
                                          _updateResult!.isUpdateAvailable)
                                      ? Padding(
                                          key: ValueKey<String>(
                                            'update_avail_${_updateResult!.latestVersion}',
                                          ),
                                          padding:
                                              const EdgeInsets.only(top: 12),
                                          child: Container(
                                            padding: const EdgeInsets.all(14),
                                            decoration: BoxDecoration(
                                              color: AppColors.apricotSoft
                                                  .withAlpha(
                                                isDark ? 36 : 255,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(16),
                                              border: Border.all(
                                                color: AppColors.apricot
                                                    .withAlpha(180),
                                              ),
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                Text(
                                                  'Update Available: v${_updateResult!.latestVersion}${_formatBytes(_updateResult!.apkSizeBytes)}',
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 14,
                                                    color: isDark
                                                        ? AppColors.apricot
                                                        : AppColors.apricotInk,
                                                  ),
                                                ),
                                                if (_updateResult!
                                                    .releaseNotes
                                                    .isNotEmpty) ...[
                                                  const SizedBox(height: 6),
                                                  Text(
                                                    _updateResult!.releaseNotes,
                                                    maxLines: 5,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: theme
                                                        .textTheme.bodySmall,
                                                  ),
                                                ],
                                                const SizedBox(height: 10),
                                                FilledButton.icon(
                                                  onPressed: () =>
                                                      ExternalUrlLauncher
                                                          .openOrCopy(
                                                    context,
                                                    _updateResult!
                                                            .apkDownloadUrl ??
                                                        _updateResult!
                                                            .releasePageUrl,
                                                    label:
                                                        'v${_updateResult!.latestVersion} APK',
                                                  ),
                                                  icon: const Icon(
                                                    Icons.download_rounded,
                                                  ),
                                                  label: const Text(
                                                    'Download Update APK',
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        )
                                      : const SizedBox.shrink(
                                          key: ValueKey<String>(
                                            'update_result_empty',
                                          ),
                                        ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // 3. What's New
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.new_releases_outlined, color: accent),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'What’s New (${latestChangelog.version})',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        for (final item in latestChangelog.highlights)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '• ',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    color: accent,
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    item,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // 4. Legal, Licenses & Links
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      ListTile(
                        leading: Icon(Icons.gavel_rounded, color: accent),
                        title: const Text('Terms & Conditions'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.push('/legal/terms'),
                      ),
                      Divider(height: 1, color: hairline),
                      ListTile(
                        leading: Icon(Icons.privacy_tip_outlined, color: accent),
                        title: const Text('Privacy Policy'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.push('/legal/privacy'),
                      ),
                      Divider(height: 1, color: hairline),
                      ListTile(
                        leading: Icon(Icons.description_outlined, color: accent),
                        title: const Text('Open-Source Licenses'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => showLicensePage(
                          context: context,
                          applicationName: AppBuildInfo.appName,
                          applicationVersion: AppBuildInfo.displayVersion,
                          applicationIcon: const Padding(
                            padding: EdgeInsets.all(8),
                            child: HisabMateLogo(size: 48),
                          ),
                        ),
                      ),
                      Divider(height: 1, color: hairline),
                      ListTile(
                        leading: Icon(Icons.code_rounded, color: accent),
                        title: const Text('GitHub Releases'),
                        subtitle: const Text(AppBuildInfo.githubRepo),
                        trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                        onTap: () => ExternalUrlLauncher.openOrCopy(
                          context,
                          AppBuildInfo.releasesUrl,
                          label: 'GitHub Releases',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
