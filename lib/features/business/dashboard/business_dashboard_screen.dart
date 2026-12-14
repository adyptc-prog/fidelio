import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers/birthday_sms_providers.dart';
import '../../../app/providers/business_customers_providers.dart';
import '../../../app/providers/business_check_in_providers.dart';
import '../../../app/providers/business_profile_providers.dart';
import '../../../app/providers/business_subscriptions_providers.dart';
import '../../../app/providers/license_providers.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/route_names.dart';
import '../../../domain/entities/license_status.dart';
import '../../../domain/services/birthday_service.dart';
import '../../../presentation/layouts/section_shell.dart';
import '../clients/birthday_reward_dialog.dart';
import 'package:fidelio/app/localization/app_language.dart';

class BusinessDashboardScreen extends ConsumerStatefulWidget {
  const BusinessDashboardScreen({super.key});

  @override
  ConsumerState<BusinessDashboardScreen> createState() =>
      _BusinessDashboardScreenState();
}

class _BusinessDashboardScreenState
    extends ConsumerState<BusinessDashboardScreen>
    with WidgetsBindingObserver {
  bool _checkingBirthdays = false;
  ModalRoute<dynamic>? _route;

  /// Re-checks birthdays every minute, so a business that keeps Fidelio open
  /// all day still gets the prompt (e.g. right after midnight).
  Timer? _birthdayTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _birthdayTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _checkBirthdays(),
    );
    // Keeps the native birthday SMS bot up to date with the customers,
    // the settings and the license.
    ref.listenManual(birthdaySmsConfigProvider, (previous, next) {
      final config = next.valueOrNull;
      if (config != null) {
        ref.read(birthdaySmsServiceProvider).sync(config);
      }
    }, fireImmediately: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Also rebuilds this screen when it becomes the top route again (e.g. a
    // pushed screen or dialog was closed), which re-runs the birthday check.
    _route = ModalRoute.of(context);
  }

  /// Whether the dashboard is the visible, top route. The birthday prompt
  /// must not open on top of another screen or dialog (such as the customer
  /// form, whose Save would then close the prompt instead of itself).
  bool get _isTopRoute => _route?.isCurrent ?? true;

  @override
  void dispose() {
    _birthdayTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkBirthdays();
    }
  }

  Future<void> _checkBirthdays() async {
    if (_checkingBirthdays) {
      return;
    }
    _checkingBirthdays = true;
    try {
      while (mounted && _isTopRoute) {
        final customers = ref
            .read(businessCustomersControllerProvider)
            .valueOrNull
            ?.customers;
        if (customers == null) {
          return;
        }
        final due = customersWithBirthdayDue(
          customers,
          today: ref.read(birthdayClockProvider)(),
        );
        if (due.isEmpty) {
          return;
        }
        await showBirthdayRewardDialog(
          context,
          customer: due.first.customer,
          birthday: due.first.birthday,
        );
      }
    } finally {
      _checkingBirthdays = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(businessCustomersControllerProvider, (previous, next) {
      if (next.hasValue) {
        _checkBirthdays();
      }
    });

    final business = ref.watch(businessProfileControllerProvider);
    final customers = ref.watch(businessCustomersControllerProvider);
    if (customers.hasValue) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkBirthdays());
    }

    return SectionShell(
      title: t('Business Mode'),
      showBackButton: false,
      actions: [
        IconButton(
          tooltip: t('Settings'),
          icon: const Icon(Icons.settings),
          onPressed: () => context.push(RouteNames.businessSettings),
        ),
      ],
      child: business.when(
        data: (business) {
          if (business == null) {
            return Center(
              child: Text(t('Business profile is not configured.')),
            );
          }

          final subscriptions = ref.watch(
            businessSubscriptionCardsProvider(business.businessId),
          );
          final loyaltyCards = ref.watch(
            businessLoyaltyCardsProvider(business.businessId),
          );
          final checkIns = ref.watch(
            businessCheckInsProvider(business.businessId),
          );

          final totalCards =
              (subscriptions.valueOrNull?.length ?? 0) +
              (loyaltyCards.valueOrNull?.length ?? 0);

          return ListView(
            children: [
              _MetricsCard(
                customers: customers.valueOrNull?.customers.length,
                subscriptions: subscriptions.valueOrNull?.length,
                loyaltyCards: loyaltyCards.valueOrNull?.length,
                hasLoading:
                    customers.isLoading ||
                    subscriptions.isLoading ||
                    loyaltyCards.isLoading,
                errorMessage:
                    customers.error?.toString() ??
                    subscriptions.error?.toString() ??
                    loyaltyCards.error?.toString() ??
                    checkIns.error?.toString(),
              ),
              const SizedBox(height: 12),
              _ScanHistoryEntryCard(
                scanCount: checkIns.valueOrNull?.length,
                isLoading: checkIns.isLoading,
                onTap: () => context.push(RouteNames.businessScanHistory),
              ),
              if (totalCards >= 10) ...[
                const SizedBox(height: 12),
                _LicenseStatusBanner(businessId: business.businessId),
              ],
              const SizedBox(height: 12),
              _DashboardActionsGrid(
                actions: [
                  _DashboardAction(
                    title: t('Customers'),
                    icon: Icons.people,
                    colors: const [Color(0xFF0B3B34), Color(0xFF16705F)],
                    onTap: () => context.push(RouteNames.businessClients),
                  ),
                  _DashboardAction(
                    title: t('QR Scan'),
                    icon: Icons.qr_code_scanner,
                    colors: const [Color(0xFF123A52), Color(0xFF2A7C96)],
                    onTap: () => context.push(RouteNames.businessScanner),
                  ),
                  _DashboardAction(
                    title: t('NFC'),
                    icon: Icons.nfc,
                    colors: const [Color(0xFF4E2D6B), Color(0xFF8B5BC0)],
                    onTap: () => context.push(RouteNames.businessNfcScanner),
                  ),
                  _DashboardAction(
                    title: t('Leaderboard'),
                    icon: Icons.leaderboard,
                    colors: const [Color(0xFF5D4210), Color(0xFFD6AA2F)],
                    onTap: () => context.push(RouteNames.businessLeaderboard),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const _AppVersionLabel(),
              const SizedBox(height: 32),
              const _AppFooter(),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(
          child: Text(
            tr(
              'Panoul nu a putut fi încărcat: $error',
              'Could not load dashboard: $error',
            ),
          ),
        ),
      ),
    );
  }
}

class _AppVersionLabel extends StatelessWidget {
  const _AppVersionLabel();

  @override
  Widget build(BuildContext context) {
    final subtleColor = Theme.of(
      context,
    ).textTheme.bodySmall?.color?.withValues(alpha: 0.6);
    return Center(
      child: Text(
        AppConstants.appVersionLabel,
        style: TextStyle(color: subtleColor, fontSize: 12),
      ),
    );
  }
}

class _AppFooter extends StatelessWidget {
  const _AppFooter();

  @override
  Widget build(BuildContext context) {
    final subtleColor = Theme.of(
      context,
    ).textTheme.bodySmall?.color?.withValues(alpha: 0.6);
    return Column(
      children: [
        Text(
          AppConstants.appTagline,
          style: TextStyle(color: subtleColor, fontSize: 12),
        ),
        const SizedBox(height: 2),
        Text(
          AppConstants.appWebsite,
          style: TextStyle(
            color: subtleColor,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _ScanHistoryEntryCard extends StatelessWidget {
  const _ScanHistoryEntryCard({
    required this.scanCount,
    required this.isLoading,
    required this.onTap,
  });

  final int? scanCount;
  final bool isLoading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.history),
        title: Text(t('Recent Scans')),
        subtitle: Text(
          isLoading
              ? t('Loading...')
              : scanCount == 0
              ? t('No scans recorded')
              : tr(
                  '$scanCount scanări înregistrate',
                  '$scanCount scans recorded',
                ),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}

class _MetricsCard extends StatelessWidget {
  const _MetricsCard({
    required this.customers,
    required this.subscriptions,
    required this.loyaltyCards,
    required this.hasLoading,
    required this.errorMessage,
  });

  final int? customers;
  final int? subscriptions;
  final int? loyaltyCards;
  final bool hasLoading;
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF071F1C), Color(0xFF0E4A40), Color(0xFF5D4210)],
        ),
        border: Border.all(color: Colors.white24),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33061412),
            blurRadius: 26,
            offset: Offset(0, 14),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: _Metric(label: t('Customers'), value: customers),
                ),
                Expanded(
                  child: _Metric(label: t('Memberships'), value: subscriptions),
                ),
                Expanded(
                  child: _Metric(label: t('Loyalty'), value: loyaltyCards),
                ),
              ],
            ),
            if (hasLoading) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(color: Color(0xFFD6AA2F)),
            ],
            if (errorMessage != null) ...[
              const SizedBox(height: 12),
              Text(
                tr(
                  'Nu s-au putut încărca toate statisticile: $errorMessage',
                  'Could not load all statistics: $errorMessage',
                ),
                style: const TextStyle(color: Colors.white),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});

  final String label;
  final int? value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            value?.toString() ?? '-',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white.withValues(alpha: 0.72)),
          ),
        ],
      ),
    );
  }
}

class _DashboardActionsGrid extends StatelessWidget {
  const _DashboardActionsGrid({required this.actions});

  final List<_DashboardAction> actions;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 1,
      children: actions
          .map((action) => _DashboardActionTile(action: action))
          .toList(),
    );
  }
}

class _DashboardAction {
  const _DashboardAction({
    required this.title,
    required this.icon,
    required this.colors,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final List<Color> colors;
  final VoidCallback onTap;
}

class _LicenseStatusBanner extends ConsumerWidget {
  const _LicenseStatusBanner({required this.businessId});

  final String businessId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(businessLicenseStatusProvider(businessId));

    return status.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (status) => switch (status.state) {
        LicenseState.active => Card(
          child: ListTile(
            leading: Icon(
              Icons.verified,
              color: status.isExpiringSoon ? Colors.orange : Colors.green,
            ),
            title: Text(
              status.isExpiringSoon
                  ? t('License expiring soon')
                  : t('License active'),
            ),
            subtitle: Text(
              status.isExpiringSoon && status.daysUntilExpiry != null
                  ? status.daysUntilExpiry! <= 1
                        ? t('Expires tomorrow! Renew to avoid interruptions.')
                        : tr(
                            '${status.daysUntilExpiry} zile rămase. Reînnoiește ca să eviți întreruperile.',
                            '${status.daysUntilExpiry} days remaining. Renew to avoid interruptions.',
                          )
                  : t('Unlimited cards enabled.'),
            ),
          ),
        ),
        LicenseState.missing => Card(
          child: ListTile(
            leading: const Icon(Icons.usb_off, color: Colors.orange),
            title: Text(t('License required')),
            subtitle: Text(t('Free limit reached. Tap to configure.')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(RouteNames.businessLicense),
          ),
        ),
        LicenseState.invalid => Card(
          child: ListTile(
            leading: Icon(Icons.error_outline, color: Colors.red.shade600),
            title: Text(t('License invalid')),
            subtitle: Text(status.message),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(RouteNames.businessLicense),
          ),
        ),
      },
    );
  }
}

class _DashboardActionTile extends StatelessWidget {
  const _DashboardActionTile({required this.action});

  final _DashboardAction action;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: action.onTap,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: action.colors,
            ),
            border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
            boxShadow: [
              BoxShadow(
                color: action.colors.last.withValues(alpha: 0.28),
                blurRadius: 20,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(action.icon, size: 34, color: Colors.white),
                const SizedBox(height: 10),
                Text(
                  action.title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
