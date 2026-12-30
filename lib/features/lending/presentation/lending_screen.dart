import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/animated_primitives.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/counterparty_resolution_card.dart';
import '../../../core/widgets/quick_log_sheet.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/services/ledger_calculator.dart';
import 'widgets/contact_editor_sheet.dart';

enum _ContactCardMenuAction {
  edit,
  togglePin,
  delete,
}

enum _KhataFilter {
  all('All'),
  pabo('Pabo'),
  debo('Debo'),
  synced('Synced'),
  offline('Offline');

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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('1-on-1 Khata (Pabo / Debo)'),
        actions: [
          IconButton(
            tooltip: 'Quick Log',
            onPressed: () => QuickLogSheet.show(context),
            icon: const Icon(Icons.bolt_rounded),
          ),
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
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 116),
            children: [
              // Side-by-side Pabo / Debo Summary Stat Cards + Obsidian Net Position Pill
              _KhataSummarySection(
                totalPaboPaisa: debtSummary.totalPaboPaisa,
                totalDeboPaisa: debtSummary.totalDeboPaisa,
                netPositionPaisa: netPos,
              ),
              const SizedBox(height: 14),

              // Pill Search Bar
              TextField(
                controller: _searchCtrl,
                onChanged: (val) => setState(() => _searchQuery = val),
                style: AppTheme.textStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: theme.colorScheme.onSurface,
                ),
                decoration: InputDecoration(
                  hintText: 'Search by name, code (HM304B), or phone...',
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  isDense: true,
                  filled: true,
                  fillColor: isDark
                      ? AppColors.darkCard
                      : AppColors.lightSurface,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide(
                      color: AppColors.hairlineFor(theme.brightness),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide(
                      color: AppColors.hairlineFor(theme.brightness),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide(
                      color: AppColors.accentFor(theme.brightness),
                      width: 1.5,
                    ),
                  ),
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

              // Pill Filter Controls
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final filter in _KhataFilter.values)
                    _FilterPill(
                      key: ValueKey<String>('filter_${filter.name}'),
                      label: filter.label,
                      selected: _activeFilter == filter,
                      onTap: () => setState(() => _activeFilter = filter),
                    ),
                ],
              ),
              const SizedBox(height: 14),

              // Pending 1-Tap Counterparty Wallet/Expense Prompts
              SmoothSizeSwitcher(
                child: debtSummary.pendingResolutionEntries.isEmpty
                    ? const SizedBox.shrink(
                        key: ValueKey<String>('khata_pending_empty'),
                      )
                    : Column(
                        key: ValueKey<String>(
                          'khata_pending_${debtSummary.pendingResolutionEntries.map((e) => e.id).join('_')}',
                        ),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final pending
                              in debtSummary.pendingResolutionEntries)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: CounterpartyResolutionCard(
                                key: ValueKey('pending_${pending.id}'),
                                entry: pending,
                                currentUid: uid,
                                clearFloatingNav: true,
                              ),
                            ),
                        ],
                      ),
              ),

              // 1-on-1 Roommate / Contact Cards
              AnimatedSwitcher(
                duration: AppMotion.durationFor(context, AppMotion.state),
                switchInCurve: AppMotion.decelerate,
                switchOutCurve: AppMotion.exit,
                layoutBuilder: (currentChild, previousChildren) {
                  return Stack(
                    alignment: Alignment.topCenter,
                    children: <Widget>[
                      ...previousChildren,
                      ?currentChild,
                    ],
                  );
                },
                child: filteredContacts.isEmpty
                    ? Container(
                        key: ValueKey<String>(
                          'khata_empty_${_activeFilter.name}_${_searchQuery.isNotEmpty}',
                        ),
                        width: double.infinity,
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: isDark
                              ? AppColors.darkCard
                              : AppColors.lightSurface,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: AppColors.hairlineFor(theme.brightness),
                          ),
                          boxShadow:
                              isDark ? null : AppColors.lightCardShadow,
                        ),
                        child: Column(
                          children: [
                            Icon(
                              Icons.people_outline_rounded,
                              size: 36,
                              color: theme.colorScheme.outline,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'No 1-on-1 contacts match this filter.',
                              textAlign: TextAlign.center,
                              style: AppTheme.textStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                      )
                    : Column(
                        key: ValueKey<String>(
                          'khata_list_${_activeFilter.name}_${_searchQuery.isNotEmpty}',
                        ),
                        children: [
                          for (var i = 0;
                              i < filteredContacts.length;
                              i++) ...[
                            if (i > 0) const SizedBox(height: 10),
                            _ContactSummaryCard(
                              summary: filteredContacts[i],
                              onTap: () => context.push(
                                '/lending/contact/${filteredContacts[i].contact.id}',
                              ),
                              onTogglePin: () {
                                ref
                                    .read(contactRepositoryProvider)
                                    .togglePin(
                                      uid: uid,
                                      contactId:
                                          filteredContacts[i].contact.id,
                                      isPinned: !filteredContacts[i]
                                          .contact
                                          .isPinned,
                                    );
                              },
                              onEdit: () => ContactEditorSheet.show(
                                context,
                                uid: uid,
                                contact: filteredContacts[i].contact,
                                clearFloatingNav: true,
                              ),
                              onDelete: () => showDeleteContactDialog(
                                context,
                                ref,
                                uid: uid,
                                contact: filteredContacts[i].contact,
                                netBalancePaisa:
                                    filteredContacts[i].netBalancePaisa,
                                activeEntryCount:
                                    filteredContacts[i].activeEntryCount,
                                pendingResolutionCount:
                                    filteredContacts[i].pendingResolutionCount,
                                popRouteOnSuccess: false,
                                clearFloatingNav: true,
                                onSettleShortcut: () => context.push(
                                  '/lending/contact/${filteredContacts[i].contact.id}',
                                ),
                                settleShortcutLabel: 'Open Ledger',
                              ),
                              onLongPress: () => _showContactActionSheet(
                                context,
                                uid: uid,
                                summary: filteredContacts[i],
                              ),
                            ),
                          ],
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showContactActionSheet(
    BuildContext context, {
    required String uid,
    required ContactNetSummary summary,
  }) {
    final contact = summary.contact;
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final deboColor = AppColors.deboFor(theme.brightness);
        return SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Edit Contact'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  ContactEditorSheet.show(
                    context,
                    uid: uid,
                    contact: contact,
                    clearFloatingNav: true,
                  );
                },
              ),
              ListTile(
                leading: Icon(
                  contact.isPinned
                      ? Icons.star_outline_rounded
                      : Icons.star_rounded,
                ),
                title: Text(
                  contact.isPinned ? 'Unpin Contact' : 'Pin Contact',
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  ref.read(contactRepositoryProvider).togglePin(
                        uid: uid,
                        contactId: contact.id,
                        isPinned: !contact.isPinned,
                      );
                },
              ),
              ListTile(
                leading: Icon(Icons.delete_outline_rounded, color: deboColor),
                title: Text(
                  'Delete Contact',
                  style: AppTheme.textStyle(
                    fontWeight: FontWeight.w600,
                    color: deboColor,
                  ),
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  showDeleteContactDialog(
                    context,
                    ref,
                    uid: uid,
                    contact: contact,
                    netBalancePaisa: summary.netBalancePaisa,
                    activeEntryCount: summary.activeEntryCount,
                    pendingResolutionCount: summary.pendingResolutionCount,
                    popRouteOnSuccess: false,
                    clearFloatingNav: true,
                    onSettleShortcut: () =>
                        context.push('/lending/contact/${contact.id}'),
                    settleShortcutLabel: 'Open Ledger',
                  );
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  void _showAddContactDialog(BuildContext context) {
    final nameCtrl = TextEditingController();
    final codeOrPhoneCtrl = TextEditingController();
    final messenger = ScaffoldMessenger.maybeOf(context);
    String? inlineError;
    var isSaving = false;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: const Text('Add Hostel Friend or Contact'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton.icon(
                  onPressed: isSaving
                      ? null
                      : () {
                          Navigator.of(ctx).pop();
                          context.push('/profile/scan-qr');
                        },
                  icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                  label: const Text('Scan Roommate QR'),
                ),
                const SizedBox(height: 12),
                Text(
                  'Linking by QR or Hostel Code adds both roommates automatically.',
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: codeOrPhoneCtrl,
                  onChanged: (_) {
                    if (inlineError != null) {
                      setDialogState(() => inlineError = null);
                    }
                  },
                  decoration: const InputDecoration(
                    labelText: 'Hostel Code (e.g. HM305A) or Phone',
                    helperText: 'Matches app user automatically if found!',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  onChanged: (_) {
                    if (inlineError != null) {
                      setDialogState(() => inlineError = null);
                    }
                  },
                  decoration: const InputDecoration(
                    labelText: 'Name (for offline contact like Tong Mama)',
                  ),
                ),
                if (inlineError != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    inlineError!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.deboFor(Theme.of(ctx).brightness),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: isSaving
                  ? null
                  : () async {
                      final query = codeOrPhoneCtrl.text.trim();
                      final fallbackName = nameCtrl.text.trim();
                      if (query.isEmpty && fallbackName.isEmpty) {
                        setDialogState(() {
                          inlineError =
                              'Enter a Hostel Code/phone or an offline contact name.';
                        });
                        return;
                      }

                      setDialogState(() {
                        isSaving = true;
                        inlineError = null;
                      });

                      try {
                        final contactRepo = ref.read(contactRepositoryProvider);
                        final currentUser = switch (ref.read(currentUserProvider)) {
                          AsyncData(:final value) when value != null => value,
                          _ => ref.read(authRepositoryProvider).currentUserSync,
                        };

                        if (query.isNotEmpty && currentUser != null) {
                          final found = await contactRepo
                              .lookupAppUserByCodeOrPhone(query);
                          if (found != null) {
                            if (found.uid == currentUser.uid) {
                              setDialogState(() {
                                isSaving = false;
                                inlineError = 'You cannot add yourself.';
                              });
                              return;
                            }
                            await contactRepo.linkAppUserContact(
                              currentUser: currentUser,
                              targetUser: found,
                            );
                            if (ctx.mounted) Navigator.of(ctx).pop();
                            if (messenger != null) {
                              AppToast.showWithMessenger(
                                messenger,
                                message: 'Linked ${found.displayName} (Synced)',
                                clearFloatingNav: true,
                              );
                            }
                            return;
                          }
                        }

                        if (fallbackName.isNotEmpty) {
                          await contactRepo.addOfflineContact(
                            uid: ref.read(activeUidProvider),
                            displayName: fallbackName,
                            phone: query.isEmpty ? null : query,
                          );
                          if (ctx.mounted) Navigator.of(ctx).pop();
                          if (messenger != null) {
                            AppToast.showWithMessenger(
                              messenger,
                              message: 'Added $fallbackName (Local)',
                              clearFloatingNav: true,
                            );
                          }
                          return;
                        }

                        setDialogState(() {
                          isSaving = false;
                          inlineError =
                              'No user found for that code — check the code or enter a name below to add as an offline contact.';
                        });
                      } catch (e) {
                        final msg = switch (e) {
                          ArgumentError(:final message)
                              when message is String &&
                                  message.trim().isNotEmpty &&
                                  !message.toLowerCase().contains('http') &&
                                  !message.toLowerCase().contains('neon') =>
                            message.trim(),
                          _ => 'Could not add contact. Please try again.',
                        };
                        setDialogState(() {
                          isSaving = false;
                          inlineError = msg;
                        });
                      }
                    },
              child: Text(isSaving ? 'Saving...' : 'Save Contact'),
            ),
          ],
        ),
      ),
    );
  }
}

class _KhataSummarySection extends StatelessWidget {
  const _KhataSummarySection({
    required this.totalPaboPaisa,
    required this.totalDeboPaisa,
    required this.netPositionPaisa,
  });

  final int totalPaboPaisa;
  final int totalDeboPaisa;
  final int netPositionPaisa;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final paboBg = isDark
        ? AppColors.paboGreen.withAlpha(26)
        : AppColors.mintSoft;
    final paboBorder = isDark
        ? AppColors.paboGreen.withAlpha(90)
        : AppColors.mintPositive.withAlpha(65);
    final paboFg = isDark ? AppColors.paboGreen : AppColors.mintPositive;

    final deboBg = isDark
        ? AppColors.coralNegative.withAlpha(26)
        : AppColors.coralSoft;
    final deboBorder = isDark
        ? AppColors.coralNegative.withAlpha(90)
        : AppColors.coralNegative.withAlpha(65);
    final deboFg = isDark ? AppColors.deboCoral : AppColors.coralNegative;

    final netAccent = netPositionPaisa == 0
        ? Colors.white
        : (netPositionPaisa > 0
            ? AppColors.paboGreen
            : AppColors.coralNegative);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _StatCard(
                label: 'Total Pabo',
                subtitle: 'To receive',
                paisa: totalPaboPaisa,
                icon: Icons.south_west_rounded,
                backgroundColor: paboBg,
                borderColor: paboBorder,
                accentColor: paboFg,
                isDark: isDark,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatCard(
                label: 'Total Debo',
                subtitle: 'To pay back',
                paisa: totalDeboPaisa,
                icon: Icons.north_east_rounded,
                backgroundColor: deboBg,
                borderColor: deboBorder,
                accentColor: deboFg,
                isDark: isDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          key: const ValueKey<String>('net_position_pill'),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          decoration: BoxDecoration(
            color: AppColors.obsidian,
            borderRadius: BorderRadius.circular(999),
            border: isDark
                ? Border.all(color: AppColors.darkHairlineBorder)
                : null,
            boxShadow: isDark ? null : AppColors.lightCardShadow,
          ),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: netAccent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                flex: 2,
                child: Text(
                  'Net Position',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.textStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withAlpha(220),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 3,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: AnimatedPaisaText(
                    paisa: netPositionPaisa,
                    showPlusSign: true,
                    maxLines: 1,
                    style: AppTheme.textStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: netAccent,
                      fontFeatures: AppColors.tabularFigures,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.subtitle,
    required this.paisa,
    required this.icon,
    required this.backgroundColor,
    required this.borderColor,
    required this.accentColor,
    required this.isDark,
  });

  final String label;
  final String subtitle;
  final int paisa;
  final IconData icon;
  final Color backgroundColor;
  final Color borderColor;
  final Color accentColor;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final titleColor = isDark ? Colors.white : AppColors.obsidian;
    final subtitleColor = isDark
        ? const Color(0xFFA1A7B5)
        : AppColors.lightInkSecondary;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: isDark ? null : AppColors.lightCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: isDark
                      ? accentColor.withAlpha(42)
                      : Colors.white.withAlpha(210),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 15, color: accentColor),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.textStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: titleColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AnimatedPaisaText(
              paisa: paisa,
              style: AppTheme.textStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                color: accentColor,
                fontFeatures: AppColors.tabularFigures,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.textStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: subtitleColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeBg = isDark ? AppColors.indigoStart : AppColors.obsidian;
    final inactiveBg = isDark ? AppColors.darkCard : AppColors.lightSurface;
    final inactiveFg = isDark ? Colors.white : AppColors.obsidian;

    return PressScale(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: AnimatedContainer(
            duration: AppMotion.durationFor(context, AppMotion.snappy),
            curve: AppMotion.decelerate,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: selected ? activeBg : inactiveBg,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: selected
                    ? activeBg
                    : AppColors.hairlineFor(Theme.of(context).brightness),
              ),
            ),
            child: Text(
              label,
              style: AppTheme.textStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected ? Colors.white : inactiveFg,
              ),
            ),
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
    required this.onEdit,
    required this.onDelete,
    required this.onLongPress,
  });

  final ContactNetSummary summary;
  final VoidCallback onTap;
  final VoidCallback onTogglePin;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    final contact = summary.contact;
    final paboColor = AppColors.paboFor(brightness);
    final deboColor = AppColors.deboFor(brightness);
    final warningColor = AppColors.warningFor(brightness);

    final Color accentColor;
    if (summary.isSettled) {
      accentColor = theme.colorScheme.onSurfaceVariant;
    } else if (summary.isPabo) {
      accentColor = paboColor;
    } else {
      accentColor = deboColor;
    }

    final isSynced = contact.isSyncedAppUser;
    final avatarBg = summary.isSettled
        ? AppColors.surfaceContainerFor(brightness)
        : (summary.isPabo
            ? (isDark
                ? AppColors.paboGreen.withAlpha(32)
                : AppColors.mintSoft)
            : (isDark
                ? AppColors.coralNegative.withAlpha(32)
                : AppColors.coralSoft));
    final avatarFg = summary.isSettled
        ? theme.colorScheme.onSurfaceVariant
        : (summary.isPabo ? paboColor : deboColor);

    final syncPillBg = isSynced
        ? AppColors.primaryContainerFor(brightness)
        : AppColors.secondaryContainerFor(brightness);
    final syncPillFg = isSynced
        ? AppColors.onPrimaryContainerFor(brightness)
        : AppColors.onSecondaryContainerFor(brightness);

    final rolePart =
        contact.roleTag ?? (isSynced ? 'Synced Friend' : 'Offline Contact');
    final codePart = contact.shortCode != null ? ' · ${contact.shortCode}' : '';
    final subtitleText =
        '$rolePart$codePart · ${summary.activeEntryCount} items';

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: AppColors.hairlineFor(brightness),
          width: 1,
        ),
        boxShadow: isDark ? null : AppColors.lightCardShadow,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: avatarBg,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    contact.initials,
                    style: AppTheme.textStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      color: avatarFg,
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
                        runSpacing: 4,
                        children: [
                          Text(
                            contact.displayName,
                            style: AppTheme.textStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                              color: theme.colorScheme.onSurface,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: syncPillBg,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              isSynced ? 'Synced' : 'Local',
                              style: AppTheme.textStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: syncPillFg,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitleText,
                        style: AppTheme.textStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (summary.pendingResolutionCount > 0) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.secondaryContainerFor(brightness),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${summary.pendingResolutionCount} pending action',
                            style: AppTheme.textStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.onSecondaryContainerFor(
                                brightness,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 92),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          summary.isSettled
                              ? '৳0'
                              : Money.format(summary.absBalancePaisa),
                          maxLines: 1,
                          style: AppTheme.textStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            fontFeatures: AppColors.tabularFigures,
                            color: accentColor,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        summary.isSettled
                            ? 'Settled'
                            : (summary.isPabo ? 'Pabo' : 'Debo'),
                        style: AppTheme.textStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: summary.isSettled
                              ? theme.colorScheme.onSurfaceVariant
                              : accentColor,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: contact.isPinned ? 'Unpin contact' : 'Pin contact',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  visualDensity: VisualDensity.compact,
                  onPressed: onTogglePin,
                  icon: AnimatedSwitcher(
                    duration: AppMotion.durationFor(context, AppMotion.snappy),
                    switchInCurve: AppMotion.decelerate,
                    switchOutCurve: AppMotion.exit,
                    transitionBuilder: (child, animation) {
                      if (!AppMotion.spatialEnabled(context)) {
                        return FadeTransition(opacity: animation, child: child);
                      }
                      return ScaleTransition(
                        scale: animation,
                        child: FadeTransition(opacity: animation, child: child),
                      );
                    },
                    child: Icon(
                      contact.isPinned
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      key: ValueKey<bool>(contact.isPinned),
                      size: 20,
                      color: contact.isPinned
                          ? warningColor
                          : theme.colorScheme.outline,
                    ),
                  ),
                ),
                PopupMenuButton<_ContactCardMenuAction>(
                  tooltip: 'Contact options',
                  padding: EdgeInsets.zero,
                  iconSize: 20,
                  constraints: const BoxConstraints(minWidth: 168),
                  icon: Icon(
                    Icons.more_vert_rounded,
                    size: 20,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  onSelected: (action) {
                    switch (action) {
                      case _ContactCardMenuAction.edit:
                        onEdit();
                      case _ContactCardMenuAction.togglePin:
                        onTogglePin();
                      case _ContactCardMenuAction.delete:
                        onDelete();
                    }
                  },
                  itemBuilder: (menuContext) => [
                    const PopupMenuItem<_ContactCardMenuAction>(
                      value: _ContactCardMenuAction.edit,
                      child: Row(
                        children: [
                          Icon(Icons.edit_outlined, size: 18),
                          SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              'Edit Contact',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuItem<_ContactCardMenuAction>(
                      value: _ContactCardMenuAction.togglePin,
                      child: Row(
                        children: [
                          Icon(
                            contact.isPinned
                                ? Icons.star_outline_rounded
                                : Icons.star_rounded,
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              contact.isPinned
                                  ? 'Unpin Contact'
                                  : 'Pin Contact',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuItem<_ContactCardMenuAction>(
                      value: _ContactCardMenuAction.delete,
                      child: Row(
                        children: [
                          Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: deboColor,
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              'Delete Contact',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.textStyle(
                                fontWeight: FontWeight.w600,
                                color: deboColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
