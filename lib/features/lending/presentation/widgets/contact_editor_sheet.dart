import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_motion.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/money.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../data/providers/repository_providers.dart';
import '../../../../domain/models/contact_person.dart';

final RegExp _bdPhoneRegex = RegExp(r'^(?:\+?88)?01[3-9]\d{8}$');

String? _validateOptionalBdPhone(String? raw) {
  final cleaned = (raw ?? '').trim().replaceAll(RegExp(r'[\s\-()]'), '');
  if (cleaned.isEmpty) return null;
  if (!_bdPhoneRegex.hasMatch(cleaned)) {
    return 'Enter a valid BD number (e.g. 017XXXXXXXX)';
  }
  return null;
}

/// Modal bottom sheet to edit a 1-on-1 Khata contact.
///
/// - Offline contacts allow editing `displayName`, `roleTag`, `phoneNormalized`,
///   `bkashNumber`, `nagadNumber`, and `isPinned`.
/// - Synced app friends show live profile fields read-only and allow editing
///   `roleTag` and `isPinned`.
class ContactEditorSheet extends ConsumerStatefulWidget {
  const ContactEditorSheet({
    super.key,
    required this.uid,
    required this.contact,
    required this.clearFloatingNav,
  });

  final String uid;
  final ContactPerson contact;
  final bool clearFloatingNav;

  static Future<ContactPerson?> show(
    BuildContext context, {
    required String uid,
    required ContactPerson contact,
    required bool clearFloatingNav,
  }) {
    return showModalBottomSheet<ContactPerson?>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (_) => ContactEditorSheet(
        uid: uid,
        contact: contact,
        clearFloatingNav: clearFloatingNav,
      ),
    );
  }

  @override
  ConsumerState<ContactEditorSheet> createState() => _ContactEditorSheetState();
}

class _ContactEditorSheetState extends ConsumerState<ContactEditorSheet> {
  static const List<String> _roleSuggestions = <String>[
    'Roommate',
    'Dept Friend',
    'Tong / Shop',
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _roleCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _bkashCtrl;
  late final TextEditingController _nagadCtrl;
  late bool _isPinned;
  bool _saving = false;
  String? _inlineError;

  @override
  void initState() {
    super.initState();
    final c = widget.contact;
    _nameCtrl = TextEditingController(text: c.displayName);
    _roleCtrl = TextEditingController(text: c.roleTag ?? '');
    _phoneCtrl = TextEditingController(text: c.phoneNormalized ?? '');
    _bkashCtrl = TextEditingController(text: c.bkashNumber ?? '');
    _nagadCtrl = TextEditingController(text: c.nagadNumber ?? '');
    _isPinned = c.isPinned;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _roleCtrl.dispose();
    _phoneCtrl.dispose();
    _bkashCtrl.dispose();
    _nagadCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() {
      _saving = true;
      _inlineError = null;
    });

    try {
      final isSynced = widget.contact.isSyncedAppUser;
      final updated = await ref.read(contactRepositoryProvider).updateContact(
            uid: widget.uid,
            contactId: widget.contact.id,
            displayName: isSynced
                ? widget.contact.displayName
                : _nameCtrl.text.trim(),
            phone: isSynced ? widget.contact.phoneNormalized : _phoneCtrl.text,
            bkashNumber:
                isSynced ? widget.contact.bkashNumber : _bkashCtrl.text,
            nagadNumber:
                isSynced ? widget.contact.nagadNumber : _nagadCtrl.text,
            roleTag: _roleCtrl.text.trim(),
            isPinned: _isPinned,
          );
      if (!mounted) return;
      Navigator.of(context).pop(updated);
      if (messenger != null) {
        AppToast.showWithMessenger(
          messenger,
          message: 'Updated ${updated.displayName}',
          clearFloatingNav: widget.clearFloatingNav,
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _inlineError = e.toString().replaceFirst(RegExp(r'^Bad state:\s*'), '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    final contact = widget.contact;
    final isSynced = contact.isSyncedAppUser;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Edit Contact',
                  style: AppTheme.textStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 12),
                if (isSynced) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primaryContainerFor(brightness),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.cloud_done_rounded,
                              size: 16,
                              color:
                                  AppColors.onPrimaryContainerFor(brightness),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                contact.shortCode != null
                                    ? 'Synced Friend · ${contact.shortCode}'
                                    : 'Synced Friend',
                                style: AppTheme.textStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.onPrimaryContainerFor(
                                    brightness,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Name and phone/payment numbers sync live from ${contact.displayName}\'s profile. You can update their tag and pin status here.',
                          style: AppTheme.textStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color:
                                AppColors.onPrimaryContainerFor(brightness),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  key: const ValueKey<String>('contact_edit_name_field'),
                  controller: _nameCtrl,
                  enabled: !isSynced && !_saving,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 80,
                  decoration: InputDecoration(
                    labelText: 'Display Name',
                    prefixIcon: const Icon(Icons.person_outline_rounded),
                    counterText: '',
                    helperText: isSynced ? 'Synced from friend profile' : null,
                  ),
                  validator: isSynced
                      ? null
                      : (v) {
                          final trimmed = (v ?? '').trim();
                          if (trimmed.isEmpty) {
                            return 'Display name is required';
                          }
                          if (trimmed.length > 80) {
                            return 'Keep name under 80 characters';
                          }
                          return null;
                        },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey<String>('contact_edit_role_field'),
                  controller: _roleCtrl,
                  enabled: !_saving,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 40,
                  decoration: const InputDecoration(
                    labelText: 'Tag / Relation (Optional)',
                    hintText: 'e.g. Roommate, Dept Friend, Tong / Shop',
                    prefixIcon: Icon(Icons.label_outline_rounded),
                    counterText: '',
                  ),
                  validator: (v) {
                    if ((v ?? '').trim().length > 40) {
                      return 'Keep tag under 40 characters';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final suggestion in _roleSuggestions)
                      ActionChip(
                        label: Text(suggestion),
                        onPressed: _saving
                            ? null
                            : () {
                                _roleCtrl.text = suggestion;
                              },
                      ),
                  ],
                ),
                if (!isSynced) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const ValueKey<String>('contact_edit_phone_field'),
                    controller: _phoneCtrl,
                    enabled: !_saving,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'BD Phone Number (Optional)',
                      hintText: '017XXXXXXXX',
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                    validator: _validateOptionalBdPhone,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const ValueKey<String>('contact_edit_bkash_field'),
                    controller: _bkashCtrl,
                    enabled: !_saving,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'bKash Number (Optional)',
                      hintText: '017XXXXXXXX',
                      prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                    ),
                    validator: _validateOptionalBdPhone,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const ValueKey<String>('contact_edit_nagad_field'),
                    controller: _nagadCtrl,
                    enabled: !_saving,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Nagad Number (Optional)',
                      hintText: '017XXXXXXXX',
                      prefixIcon: Icon(Icons.payments_outlined),
                    ),
                    validator: _validateOptionalBdPhone,
                  ),
                ] else ...[
                  if (contact.phoneNormalized != null ||
                      contact.bkashNumber != null ||
                      contact.nagadNumber != null) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (contact.phoneNormalized != null)
                          _ReadOnlyChip(
                            icon: Icons.phone_outlined,
                            label: contact.phoneNormalized!,
                          ),
                        if (contact.bkashNumber != null)
                          _ReadOnlyChip(
                            icon: Icons.account_balance_wallet_outlined,
                            label: 'bKash: ${contact.bkashNumber!}',
                          ),
                        if (contact.nagadNumber != null)
                          _ReadOnlyChip(
                            icon: Icons.payments_outlined,
                            label: 'Nagad: ${contact.nagadNumber!}',
                          ),
                      ],
                    ),
                  ],
                ],
                const SizedBox(height: 10),
                SwitchListTile(
                  key: const ValueKey<String>('contact_edit_pin_switch'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Pin to Home 2-Tap Bar',
                    style: AppTheme.textStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  subtitle: Text(
                    'Show in quick-log roommate strip on Home',
                    style: AppTheme.textStyle(
                      fontSize: 12,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  value: _isPinned,
                  onChanged: _saving
                      ? null
                      : (v) => setState(() => _isPinned = v),
                ),
                if (_inlineError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _inlineError!,
                    style: AppTheme.textStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.deboFor(brightness),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed:
                            _saving ? null : () => Navigator.of(context).pop(),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: isDark
                              ? AppColors.indigoStart
                              : AppColors.obsidian,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: _saving ? null : _submit,
                        child: Text(_saving ? 'Saving...' : 'Save Changes'),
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

class _ReadOnlyChip extends StatelessWidget {
  const _ReadOnlyChip({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerFor(theme.brightness),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.textStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shows the Delete Contact confirmation dialog with unsettled-balance and
/// pending-resolution guards.
///
/// Returns `true` if the contact was deleted, `false` otherwise.
Future<bool> showDeleteContactDialog(
  BuildContext context,
  WidgetRef ref, {
  required String uid,
  required ContactPerson contact,
  required int netBalancePaisa,
  required int activeEntryCount,
  required int pendingResolutionCount,
  required bool popRouteOnSuccess,
  required bool clearFloatingNav,
  VoidCallback? onSettleShortcut,
  String settleShortcutLabel = 'Settle Up',
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final isBlocked = netBalancePaisa != 0 || pendingResolutionCount > 0;
  var isDeleting = false;

  final result = await showDialog<bool>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: false,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final theme = Theme.of(dialogContext);
          final brightness = theme.brightness;
          final isDark = brightness == Brightness.dark;
          final deboColor = AppColors.deboFor(brightness);

          final String balanceLabel = netBalancePaisa > 0
              ? '${Money.format(netBalancePaisa.abs())} (Pabo)'
              : '${Money.format(netBalancePaisa.abs())} (Debo)';

          return PopScope(
            canPop: !isDeleting,
            child: AlertDialog(
              scrollable: true,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              title: Text('Delete ${contact.displayName}?'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (isBlocked) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isDark
                              ? AppColors.coralNegative.withAlpha(32)
                              : AppColors.coralSoft,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppColors.coralNegative.withAlpha(110),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.warning_amber_rounded,
                                  size: 18,
                                  color: deboColor,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Cannot delete yet',
                                    style: AppTheme.textStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: deboColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            if (netBalancePaisa != 0)
                              Text(
                                'Outstanding balance: $balanceLabel across $activeEntryCount entries.',
                                style: AppTheme.textStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                            if (pendingResolutionCount > 0) ...[
                              if (netBalancePaisa != 0)
                                const SizedBox(height: 4),
                              Text(
                                '$pendingResolutionCount pending counterparty ${pendingResolutionCount == 1 ? 'action' : 'actions'} must be resolved first.',
                                style: AppTheme.textStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                            ],
                            const SizedBox(height: 6),
                            Text(
                              'Settle the remaining balance and resolve pending entries before deleting so your wallet balances stay accurate.',
                              style: AppTheme.textStyle(
                                fontSize: 12,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      Text(
                        contact.isSyncedAppUser
                            ? 'Remove ${contact.displayName} from your Khata? Your past wallet balances and budget history will not be changed.'
                            : activeEntryCount > 0
                                ? 'Remove ${contact.displayName} and $activeEntryCount settled ledger ${activeEntryCount == 1 ? 'entry' : 'entries'} from your Khata? Your wallet balances and budget history will not be changed.'
                                : 'Remove ${contact.displayName} from your Khata?',
                        style: AppTheme.textStyle(
                          fontSize: 13.5,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isDeleting
                      ? null
                      : () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Cancel'),
                ),
                if (isBlocked && onSettleShortcut != null)
                  FilledButton.tonal(
                    onPressed: () {
                      Navigator.of(dialogContext).pop(false);
                      onSettleShortcut();
                    },
                    child: Text(settleShortcutLabel),
                  ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.coralNegative,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: (isBlocked || isDeleting)
                      ? null
                      : () async {
                          setDialogState(() => isDeleting = true);
                          try {
                            await ref
                                .read(contactRepositoryProvider)
                                .deleteContact(
                                  uid: uid,
                                  contactId: contact.id,
                                );
                            if (dialogContext.mounted) {
                              Navigator.of(dialogContext).pop(true);
                            }
                          } catch (e) {
                            if (dialogContext.mounted) {
                              setDialogState(() => isDeleting = false);
                            }
                            if (messenger != null) {
                              AppToast.showWithMessenger(
                                messenger,
                                message: e
                                    .toString()
                                    .replaceFirst(RegExp(r'^Bad state:\s*'), ''),
                                isError: true,
                                clearFloatingNav: clearFloatingNav,
                              );
                            }
                          }
                        },
                  child: Text(isDeleting ? 'Deleting...' : 'Delete Contact'),
                ),
              ],
            ),
          );
        },
      );
    },
  );

  final deleted = result == true;
  if (deleted) {
    if (popRouteOnSuccess && context.mounted) {
      final router = GoRouter.maybeOf(context);
      if (router != null) {
        if (router.canPop()) {
          router.pop();
        } else {
          router.go('/lending');
        }
      } else {
        final nav = Navigator.maybeOf(context);
        if (nav != null && nav.canPop()) {
          nav.pop();
        }
      }
    }
    if (messenger != null) {
      AppToast.showWithMessenger(
        messenger,
        message: 'Removed ${contact.displayName} from Khata',
        clearFloatingNav: clearFloatingNav,
      );
    }
  }
  return deleted;
}
