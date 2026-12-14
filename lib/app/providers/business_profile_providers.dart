import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/drift_repositories.dart';
import '../../data/repositories/repository_interfaces.dart';
import '../../domain/entities/business_profile.dart';
import 'app_settings_providers.dart';

final businessRepositoryProvider = Provider<BusinessRepository>((ref) {
  return DriftBusinessRepository(ref.watch(appDatabaseProvider));
});

final businessProfileControllerProvider =
    AsyncNotifierProvider<BusinessProfileController, BusinessProfile?>(
      BusinessProfileController.new,
    );

class BusinessProfileController extends AsyncNotifier<BusinessProfile?> {
  @override
  Future<BusinessProfile?> build() {
    return ref.watch(businessRepositoryProvider).getActiveBusiness();
  }

  Future<void> saveProfile(BusinessProfile profile) async {
    final repository = ref.read(businessRepositoryProvider);
    final existing = await repository.getBusinessProfile(profile.businessId);
    final profileToSave = BusinessProfile(
      businessId: profile.businessId,
      displayName: profile.displayName,
      createdAt: profile.createdAt,
      activityDomain: profile.activityDomain,
      phone: profile.phone,
      email: profile.email,
      address: profile.address,
      cardAccentColor: profile.cardAccentColor,
      activitySymbol: profile.activitySymbol,
      localPublicKey: _localSigningKey(profile, existing),
      referralProgramEnabled:
          existing?.referralProgramEnabled ?? profile.referralProgramEnabled,
      birthdaySmsEnabled:
          existing?.birthdaySmsEnabled ?? profile.birthdaySmsEnabled,
      birthdaySmsMessage:
          existing?.birthdaySmsMessage ?? profile.birthdaySmsMessage,
      birthdaySmsHour: existing?.birthdaySmsHour ?? profile.birthdaySmsHour,
    );
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await repository.saveBusinessProfile(profileToSave);
      return repository.getBusinessProfile(profileToSave.businessId);
    });
  }

  /// Enables or disables the customer referral program for the active
  /// business.
  Future<void> setReferralProgramEnabled(bool enabled) async {
    final repository = ref.read(businessRepositoryProvider);
    final current = state.valueOrNull;
    if (current == null) {
      return;
    }
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final updated = current.copyWith(referralProgramEnabled: enabled);
      await repository.saveBusinessProfile(updated);
      return repository.getBusinessProfile(updated.businessId);
    });
  }

  /// Updates the birthday SMS bot settings of the active business. An empty
  /// [message] goes back to the default text.
  Future<void> setBirthdaySmsSettings({
    bool? enabled,
    String? message,
    int? hour,
  }) async {
    final repository = ref.read(businessRepositoryProvider);
    final current = state.valueOrNull;
    if (current == null) {
      return;
    }
    final trimmed = message?.trim();
    final updated = current.copyWith(
      birthdaySmsEnabled: enabled,
      birthdaySmsMessage: trimmed == null || trimmed.isEmpty ? null : trimmed,
      clearBirthdaySmsMessage: trimmed != null && trimmed.isEmpty,
      birthdaySmsHour: hour,
    );
    state = await AsyncValue.guard(() async {
      await repository.saveBusinessProfile(updated);
      return repository.getBusinessProfile(updated.businessId);
    });
  }

  String _localSigningKey(BusinessProfile profile, BusinessProfile? existing) {
    final current = profile.localPublicKey?.trim();
    if (current != null && current.isNotEmpty) {
      return current;
    }
    final previous = existing?.localPublicKey?.trim();
    if (previous != null && previous.isNotEmpty) {
      return previous;
    }
    return _newLocalSigningKey();
  }

  String _newLocalSigningKey() {
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    return base64UrlEncode(bytes);
  }
}
