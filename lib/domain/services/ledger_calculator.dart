import '../models/budget_plan.dart';
import '../models/contact_person.dart';
import '../models/loan_entry.dart';
import '../models/wallet.dart';
import '../models/wallet_transaction.dart';

/// Per-contact computed 1-on-1 net balance (`Pabo` vs `Debo`).
class ContactNetSummary {
  const ContactNetSummary({
    required this.contact,
    required this.netBalancePaisa,
    required this.activeEntryCount,
    required this.pendingResolutionCount,
    this.lastActivityAt,
  });

  final ContactPerson contact;

  /// `> 0` => Pabo (Friend owes viewer).
  /// `< 0` => Debo (Viewer owes friend).
  /// `== 0` => Settled up.
  final int netBalancePaisa;
  final int activeEntryCount;
  final int pendingResolutionCount;
  final DateTime? lastActivityAt;

  bool get isPabo => netBalancePaisa > 0;
  bool get isDebo => netBalancePaisa < 0;
  bool get isSettled => netBalancePaisa == 0;
  int get absBalancePaisa => netBalancePaisa.abs();
}

/// Aggregated lending/borrowing snapshot across all hostel contacts.
class OverallDebtSummary {
  const OverallDebtSummary({
    required this.totalPaboPaisa,
    required this.totalDeboPaisa,
    required this.pendingResolutionEntries,
    required this.contactSummaries,
  });

  /// Total money friends owe the viewer (`>= 0`).
  final int totalPaboPaisa;

  /// Total money the viewer owes friends (`>= 0`).
  final int totalDeboPaisa;

  /// Synced entries created by roommates awaiting the viewer's 1-tap wallet/expense resolution.
  final List<LoanEntry> pendingResolutionEntries;

  /// Sorted contact summaries for the Lending ("Khata") screen & Home Quick-Bar.
  final List<ContactNetSummary> contactSummaries;

  int get netPositionPaisa => totalPaboPaisa - totalDeboPaisa;
}

/// Computed monthly budget & daily safe-to-spend metrics.
class BudgetStatusSummary {
  const BudgetStatusSummary({
    required this.plan,
    required this.spentThisCyclePaisa,
    required this.spentTodayPaisa,
    required this.remainingDaysInCycle,
    required this.categorySpentPaisa,
  });

  final BudgetPlan plan;
  final int spentThisCyclePaisa;
  final int spentTodayPaisa;
  final int remainingDaysInCycle;
  final Map<String, int> categorySpentPaisa;

  int get remainingBudgetPaisa => plan.totalLimitPaisa - spentThisCyclePaisa;

  bool get isOverBudget => remainingBudgetPaisa < 0;

  /// Daily safe-to-spend allowance in integer paisa (`0` if already at/over cap).
  int get safeToSpendTodayPaisa {
    if (remainingBudgetPaisa <= 0) return 0;
    final safeDays = remainingDaysInCycle < 1 ? 1 : remainingDaysInCycle;
    return remainingBudgetPaisa ~/ safeDays;
  }

  /// Total inclusive calendar days in the active budget cycle (`>= 1`).
  int get totalDaysInCycle {
    final startDay = DateTime(
      plan.startDate.year,
      plan.startDate.month,
      plan.startDate.day,
    );
    final endDay = DateTime(
      plan.endDate.year,
      plan.endDate.month,
      plan.endDate.day,
    );
    final diff = endDay.difference(startDay).inDays + 1;
    return diff < 1 ? 1 : diff;
  }

  /// 1-indexed current day within the active budget cycle (`1..totalDaysInCycle`).
  int get currentDayOfCycle {
    final current = totalDaysInCycle - remainingDaysInCycle + 1;
    return current.clamp(1, totalDaysInCycle);
  }

  /// Even baseline daily allowance across the entire cycle (`cap ~/ totalDays`).
  int get baseDailyBudgetPaisa {
    if (plan.totalLimitPaisa <= 0) return 0;
    return plan.totalLimitPaisa ~/ totalDaysInCycle;
  }

  double get progressRatio {
    if (plan.totalLimitPaisa <= 0) return 0;
    return (spentThisCyclePaisa / plan.totalLimitPaisa).clamp(0.0, 1.5);
  }
}

/// Pure-Dart, zero-side-effect financial calculation engine.
///
/// RULE FOR CARBON & NEON:
/// Always consume `LedgerCalculator` (via Riverpod providers) instead of
/// writing custom loops inside Flutter widgets.
class LedgerCalculator {
  const LedgerCalculator._();

  /// Total available money across all active (non-archived) wallets.
  static int totalAvailableWalletsPaisa(List<Wallet> wallets) {
    var sum = 0;
    for (final w in wallets) {
      if (!w.isArchived) {
        sum += w.balancePaisa;
      }
    }
    return sum;
  }

  /// Matches a `LoanEntry` to its `ContactPerson` whether synced (`connectionId`)
  /// or local (`contactId`).
  static bool entryBelongsToContact(LoanEntry entry, ContactPerson contact) {
    if (contact.isSyncedAppUser && entry.isSharedSynced) {
      return entry.connectionId == contact.connectionId;
    }
    return entry.contactId == contact.id;
  }

  /// Computes net `Pabo` / `Debo` for every contact and overall hostel totals.
  static OverallDebtSummary computeDebtSummary({
    required String viewerUid,
    required List<ContactPerson> contacts,
    required List<LoanEntry> allEntries,
  }) {
    final activeEntries = allEntries.where((e) => !e.isDeleted).toList();
    final pendingResolutions = activeEntries
        .where((e) => e.needsWalletResolutionFor(viewerUid))
        .toList()
      ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));

    var totalPabo = 0;
    var totalDebo = 0;
    final summaries = <ContactNetSummary>[];
    final matchedEntryIds = <String>{};

    for (final contact in contacts) {
      var net = 0;
      var count = 0;
      var pendingCount = 0;
      DateTime? lastActivity;

      for (final entry in activeEntries) {
        if (matchedEntryIds.contains(entry.id)) continue;
        if (!entryBelongsToContact(entry, contact)) continue;
        matchedEntryIds.add(entry.id);
        net += entry.signedDeltaForViewer(viewerUid);
        count++;
        if (entry.needsWalletResolutionFor(viewerUid)) {
          pendingCount++;
        }
        if (lastActivity == null || entry.occurredAt.isAfter(lastActivity)) {
          lastActivity = entry.occurredAt;
        }
      }

      if (net > 0) {
        totalPabo += net;
      } else if (net < 0) {
        totalDebo += net.abs();
      }

      summaries.add(
        ContactNetSummary(
          contact: contact,
          netBalancePaisa: net,
          activeEntryCount: count,
          pendingResolutionCount: pendingCount,
          lastActivityAt: lastActivity,
        ),
      );
    }

    // Safety net: include any active loan whose contact row hasn't synced locally yet
    // so Pabo/Debo and Effective Net always account for 100% of active loans.
    final unmatchedGroups = <String, List<LoanEntry>>{};
    for (final entry in activeEntries) {
      if (matchedEntryIds.contains(entry.id)) continue;
      final groupKey = entry.connectionId ?? entry.contactId;
      if (groupKey.isEmpty) continue;
      (unmatchedGroups[groupKey] ??= <LoanEntry>[]).add(entry);
    }
    for (final group in unmatchedGroups.entries) {
      final groupEntries = group.value;
      var net = 0;
      var pendingCount = 0;
      DateTime? lastActivity;
      final sample = groupEntries.first;
      for (final entry in groupEntries) {
        net += entry.signedDeltaForViewer(viewerUid);
        if (entry.needsWalletResolutionFor(viewerUid)) {
          pendingCount++;
        }
        if (lastActivity == null || entry.occurredAt.isAfter(lastActivity)) {
          lastActivity = entry.occurredAt;
        }
      }
      if (net == 0 && pendingCount == 0) continue;
      if (net > 0) {
        totalPabo += net;
      } else if (net < 0) {
        totalDebo += net.abs();
      }
      final otherUid = sample.isSharedSynced
          ? (sample.lenderId == viewerUid ? sample.borrowerId : sample.lenderId)
          : null;
      final fallbackId =
          sample.contactId.isNotEmpty ? sample.contactId : group.key;
      summaries.add(
        ContactNetSummary(
          contact: ContactPerson(
            id: fallbackId,
            displayName:
                sample.isSharedSynced ? 'Synced Roommate' : 'Hostel Contact',
            linkedUid: otherUid,
            connectionId: sample.connectionId,
            createdAt: sample.createdAt,
          ),
          netBalancePaisa: net,
          activeEntryCount: groupEntries.length,
          pendingResolutionCount: pendingCount,
          lastActivityAt: lastActivity,
        ),
      );
    }

    // Sort: pending action first -> pinned roommates -> highest absolute debt -> alphabetical.
    summaries.sort((a, b) {
      if (a.pendingResolutionCount != b.pendingResolutionCount) {
        return b.pendingResolutionCount.compareTo(a.pendingResolutionCount);
      }
      if (a.contact.isPinned != b.contact.isPinned) {
        return a.contact.isPinned ? -1 : 1;
      }
      if (a.absBalancePaisa != b.absBalancePaisa) {
        return b.absBalancePaisa.compareTo(a.absBalancePaisa);
      }
      return a.contact.displayName
          .toLowerCase()
          .compareTo(b.contact.displayName.toLowerCase());
    });

    return OverallDebtSummary(
      totalPaboPaisa: totalPabo,
      totalDeboPaisa: totalDebo,
      pendingResolutionEntries: pendingResolutions,
      contactSummaries: summaries,
    );
  }

  /// Calculates the active monthly budget cycle boundaries for `referenceDate`
  /// given `cycleStartDay` (`1..28`, e.g., `5` if allowance arrives on the 5th).
  static ({String cycleKey, DateTime startDate, DateTime endDate})
      activeCycleWindow({
    required DateTime referenceDate,
    int cycleStartDay = 1,
  }) {
    final safeStartDay = cycleStartDay.clamp(1, 28);
    final today = DateTime(
      referenceDate.year,
      referenceDate.month,
      referenceDate.day,
    );

    late final DateTime start;
    late final DateTime nextCycleStart;

    if (today.day >= safeStartDay) {
      start = DateTime(today.year, today.month, safeStartDay);
      nextCycleStart = DateTime(today.year, today.month + 1, safeStartDay);
    } else {
      start = DateTime(today.year, today.month - 1, safeStartDay);
      nextCycleStart = DateTime(today.year, today.month, safeStartDay);
    }

    final end = nextCycleStart
        .subtract(const Duration(days: 1))
        .copyWith(hour: 23, minute: 59, second: 59);
    final key =
        '${start.year.toString().padLeft(4, '0')}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}';

    return (cycleKey: key, startDate: start, endDate: end);
  }

  /// Computes monthly spending against `plan` strictly from transactions with
  /// `countsTowardBudget == true` (personal expenses & fees — NEVER loans!).
  static BudgetStatusSummary computeBudgetStatus({
    required BudgetPlan plan,
    required List<WalletTransaction> transactions,
    required DateTime now,
  }) {
    final todayStart = DateTime(now.year, now.month, now.day);
    final endDayStart = DateTime(
      plan.endDate.year,
      plan.endDate.month,
      plan.endDate.day,
    );

    final remainingDays = todayStart.isAfter(endDayStart)
        ? 1
        : endDayStart.difference(todayStart).inDays + 1;

    var spentCycle = 0;
    var spentToday = 0;
    final byCategory = <String, int>{};

    for (final tx in transactions) {
      if (!tx.countsTowardBudget) continue;
      if (tx.occurredAt.isBefore(plan.startDate) ||
          tx.occurredAt.isAfter(plan.endDate)) {
        continue;
      }

      spentCycle += tx.amountPaisa;

      final catKey = tx.categoryId ?? 'other';
      byCategory[catKey] = (byCategory[catKey] ?? 0) + tx.amountPaisa;

      final txDay = DateTime(
        tx.occurredAt.year,
        tx.occurredAt.month,
        tx.occurredAt.day,
      );
      if (txDay == todayStart) {
        spentToday += tx.amountPaisa;
      }
    }

    return BudgetStatusSummary(
      plan: plan,
      spentThisCyclePaisa: spentCycle,
      spentTodayPaisa: spentToday,
      remainingDaysInCycle: remainingDays,
      categorySpentPaisa: byCategory,
    );
  }
}
