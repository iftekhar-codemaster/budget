import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/services/ledger_calculator.dart';
import 'widgets/counterparty_resolution_card.dart';

enum _KhataFilter {
  all('All'),
  pabo('Pabo (Owes Me)'),
  debo('Debo (I Owe)'),
  synced('Synced Friends'),
  offline('Offline Contacts');

  const _KhataFilter(this.label);

  final String label;
}

/// 1-on-1 Hostel Debt Khata (`Pabo` / `Debo`) + Smart Counterparty Resolution Prompts.
class LendingScreen extends ConsumerStatefulWidget {
  const LendingScreen({super.key});

  @override
  ConsumerState<LendingScreen> createState() => _LendingScreenState();
}

class _LendingScreenState extends ConsumerState<LendingScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  _KhataFilter _activeFilter = _KhataFilter.all;
  String _searchQuery = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<ContactNetSummary> _applyFilters(List<ContactNetSummary> items) {
    final query = _searchQuery.trim().toLowerCase();
    return items.where((summary) {
      final matchesFilter = switch (_activeFilter) {
        _KhataFilter.all => true,
        _KhataFilter.pabo => summary.isPabo,
        _KhataFilter.debo => summary.isDebo,
        _KhataFilter.synced => summary.contact.isSyncedAppUser,
        _KhataFilter.offline => !summary.contact.isSyncedAppUser,
      };
      if (!matchesFilter) return false;
      if (query.isEmpty) return true;

      final nameMatch = summary.contact.displayName.toLowerCase().contains(
        query,
      );
      final codeMatch = (summary.contact.shortCode ?? '').toLowerCase().contains(
        query,
      );
      final phoneMatch = (summary.contact.phoneNormalized ?? '')
          .toLowerCase()
          .contains(query);
      return nameMatch || codeMatch || phoneMatch;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final debtSummary = ref.watch(debtSummaryProvider);
    final uid = ref.watch(activeUidProvider);
    final filteredContacts = _applyFilters(debtSummary.contactSummaries);
    final netPos = debtSummary.netPositionPaisa;

    return Scaffold(
      appBar: AppBar(
        title: const Text('1-on-1 Khata (Pabo / Debo)'),
        actions: [
          IconButton(
            tooltip: 'Add Offline or Synced Friend',
            onPressed: () => _showAddContactDialog(context),
            icon: const Icon(Icons.person_add_alt_1_rounded),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 104),
            children: [
              // Summary Header Card: Total Pabo / Total Debo / Net Position
              _KhataSummaryCard(
                totalPaboPaisa: debtSummary.totalPaboPaisa,
                totalDeboPaisa: debtSummary.totalDeboPaisa,
                netPositionPaisa: netPos,
              ),
              const SizedBox(height: 12),

              // Live Search Bar
              TextField(
                controller: _searchCtrl,
                onChanged: (val) => setState(() => _searchQuery = val),
                decoration: InputDecoration(
                  hintText: 'Search by name, code (HM304B), or phone...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  isDense: true,
                  suffixIcon: _searchQuery.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _searchQuery = '');
                          },
                          icon: const Icon(Icons.close_rounded),
                        ),
                ),
              ),
              const SizedBox(height: 10),

              // Filter Chips
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final filter in _KhataFilter.values)
                    ChoiceChip(
                      label: Text(filter.label),
                      selected: _activeFilter == filter,
                      onSelected: (_) => setState(() => _activeFilter = filter),
                    ),
                ],
              ),
              const SizedBox(height: 12),

              // Pending 1-Tap Counterparty Wallet/Expense Prompts
              for (final pending in debtSummary.pendingResolutionEntries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: CounterpartyResolutionCard(
                    key: ValueKey('pending_${pending.id}'),
                    entry: pending,
                    currentUid: uid,
                  ),
                ),

              if (filteredContacts.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        Icon(
                          Icons.people_outline_rounded,
                          size: 36,
                          color: Theme.of(context).colorScheme.outline,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'No 1-on-1 contacts match this filter.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                )
              else
                for (final summary in filteredContacts)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _ContactSummaryCard(
                      summary: summary,
                      onTap: () => context.push(
                        '/lending/contact/${summary.contact.id}',
                      ),
                      onTogglePin: () {
                        ref.read(contactRepositoryProvider).togglePin(
                              uid: uid,
                              contactId: summary.contact.id,
                              isPinned: !summary.contact.isPinned,
                            );
                      },
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAddContactDialog(BuildContext context) {
    final nameCtrl = TextEditingController();
    final codeOrPhoneCtrl = TextEditingController();

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Hostel Friend or Offline Contact'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: codeOrPhoneCtrl,
                decoration: const InputDecoration(
                  labelText: 'Hostel Code (e.g. HM305A) or Phone',
                  helperText: 'Matches app user automatically if found!',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Name (for offline contact like Tong Mama)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final query = codeOrPhoneCtrl.text.trim();
              final contactRepo = ref.read(contactRepositoryProvider);
              final currentUser = ref
                  .read(authRepositoryProvider)
                  .currentUserSync;

              if (query.isNotEmpty && currentUser != null) {
                final found = await contactRepo.lookupAppUserByCodeOrPhone(
                  query,
                );
                if (found != null && found.uid != currentUser.uid) {
                  await contactRepo.linkAppUserContact(
                    currentUser: currentUser,
                    targetUser: found,
                  );
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  return;
                }
              }

              final fallbackName = nameCtrl.text.trim();
              if (fallbackName.isNotEmpty) {
                await contactRepo.addOfflineContact(
                  uid: ref.read(activeUidProvider),
                  displayName: fallbackName,
                  phone: query.isEmpty ? null : query,
                );
              }
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Save Contact'),
          ),
        ],
      ),
    );
  }
}

class _KhataSummaryCard extends StatelessWidget {
  const _KhataSummaryCard({
    required this.totalPaboPaisa,
    required this.totalDeboPaisa,
    required this.netPositionPaisa,
  });

  final int totalPaboPaisa;
  final int totalDeboPaisa;
  final int netPositionPaisa;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hairline = theme.colorScheme.outlineVariant.withAlpha(isDark ? 48 : 105);

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: hairline),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        child: IntrinsicHeight(
          child: Row(
            children: [
              Expanded(
                child: _SummaryMetricTile(
                  label: 'Total Pabo',
                  value: Money.format(totalPaboPaisa),
                  color: AppColors.paboGreen,
                  dotColor: AppColors.paboGreen,
                ),
              ),
              VerticalDivider(width: 16, thickness: 1, color: hairline),
              Expanded(
                child: _SummaryMetricTile(
                  label: 'Total Debo',
                  value: Money.format(totalDeboPaisa),
                  color: AppColors.deboCoral,
                  dotColor: AppColors.deboCoral,
                ),
              ),
              VerticalDivider(width: 16, thickness: 1, color: hairline),
              Expanded(
                child: _SummaryMetricTile(
                  label: 'Net Position',
                  value: netPositionPaisa == 0
                      ? '৳0'
                      : Money.format(netPositionPaisa, showPlusSign: true),
                  color: netPositionPaisa == 0
                      ? theme.colorScheme.onSurface
                      : (netPositionPaisa > 0
                          ? AppColors.paboGreen
                          : AppColors.deboCoral),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ContactSummaryCard extends StatelessWidget {
  const _ContactSummaryCard({
    required this.summary,
    required this.onTap,
    required this.onTogglePin,
  });

  final ContactNetSummary summary;
  final VoidCallback onTap;
  final VoidCallback onTogglePin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final contact = summary.contact;
    final hairline = theme.colorScheme.outlineVariant.withAlpha(isDark ? 45 : 100);

    final Color accentColor;
    if (summary.isSettled) {
      accentColor = theme.colorScheme.outline;
    } else if (summary.isPabo) {
      accentColor = AppColors.paboGreen;
    } else {
      accentColor = AppColors.deboCoral;
    }

    final isSynced = contact.isSyncedAppUser;
    final syncPillBg = isSynced
        ? AppColors.accentTeal.withAlpha(isDark ? 34 : 24)
        : AppColors.warningAmber.withAlpha(isDark ? 34 : 24);
    final syncPillFg = isSynced ? AppColors.accentTeal : AppColors.warningAmber;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: hairline),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 6, 12),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: accentColor.withAlpha(isDark ? 32 : 24),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Text(
                  contact.initials,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                    color: summary.isSettled
                        ? theme.colorScheme.onSurfaceVariant
                        : accentColor,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 3,
                      children: [
                        Text(
                          contact.displayName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: syncPillBg,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            isSynced ? 'Synced' : 'Local',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: syncPillFg,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${contact.roleTag ?? (isSynced ? "Synced Friend" : "Offline Contact")}'
                      '${contact.shortCode != null ? " (${contact.shortCode})" : ""}'
                      ' • ${summary.activeEntryCount} items',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (summary.pendingResolutionCount > 0) ...[
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.warningAmber.withAlpha(36),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${summary.pendingResolutionCount} pending',
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: AppColors.warningAmber,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    summary.isSettled
                        ? '৳0'
                        : Money.format(summary.absBalancePaisa),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: summary.isSettled ? null : accentColor,
                    ),
                  ),
                  Text(
                    summary.isSettled
                        ? 'Settled'
                        : (summary.isPabo ? 'Pabo (Owes me)' : 'Debo (I owe)'),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              IconButton(
                tooltip: contact.isPinned ? 'Unpin contact' : 'Pin contact',
                visualDensity: VisualDensity.compact,
                onPressed: onTogglePin,
                icon: Icon(
                  contact.isPinned
                      ? Icons.star_rounded
                      : Icons.star_outline_rounded,
                  color: contact.isPinned
                      ? AppColors.warningAmber
                      : theme.colorScheme.outline,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryMetricTile extends StatelessWidget {
  const _SummaryMetricTile({
    required this.label,
    required this.value,
    required this.color,
    this.dotColor,
  });

  final String label;
  final String value;
  final Color color;
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (dotColor != null) ...[
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: color,
            ),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}
