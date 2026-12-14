import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/services/birthday_sms_service.dart';
import '../../domain/services/birthday_sms.dart';
import 'business_customers_providers.dart';
import 'business_profile_providers.dart';
import 'license_providers.dart';

final birthdaySmsServiceProvider = Provider<BirthdaySmsService>((ref) {
  return BirthdaySmsService();
});

/// What the native bot should know right now. Rebuilt whenever the business
/// settings, the customers or the license change; the dashboard hands every
/// new value to the bot.
final birthdaySmsConfigProvider = FutureProvider<Map<String, Object?>?>((
  ref,
) async {
  final business = await ref.watch(businessProfileControllerProvider.future);
  if (business == null) {
    return null;
  }
  // Re-run when customers are added, edited or deleted. The list itself is
  // read from the repository: the controller's list may be a search result.
  ref.watch(businessCustomersControllerProvider);
  final license = await ref.watch(
    businessLicenseStatusProvider(business.businessId).future,
  );
  final customers = await ref
      .read(customerRepositoryProvider)
      .listCustomers(business.businessId);
  return buildBirthdaySmsConfig(
    business: business,
    customers: customers,
    license: license,
  );
});

/// The bot's last attempt per customer id (for the client screen).
final birthdaySmsLogProvider =
    FutureProvider.autoDispose<Map<String, BirthdaySmsLogEntry>>((ref) {
      return ref.read(birthdaySmsServiceProvider).sentLog();
    });
