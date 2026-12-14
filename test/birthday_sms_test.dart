import 'package:flutter_test/flutter_test.dart';
import 'package:fidelio/app/localization/app_language.dart';
import 'package:fidelio/domain/entities/business_profile.dart';
import 'package:fidelio/domain/entities/customer_record.dart';
import 'package:fidelio/domain/entities/license_status.dart';
import 'package:fidelio/domain/services/birthday_sms.dart';
import 'package:fidelio/domain/value_objects/customer_status.dart';

void main() {
  final created = DateTime(2026, 1, 1);

  BusinessProfile business({
    bool enabled = true,
    String? message,
    int hour = 10,
  }) {
    return BusinessProfile(
      businessId: 'business-1',
      displayName: 'Salon Ana',
      createdAt: created,
      birthdaySmsEnabled: enabled,
      birthdaySmsMessage: message,
      birthdaySmsHour: hour,
    );
  }

  CustomerRecord customer(
    String id, {
    String displayName = 'Maria',
    String? phone = '0712345678',
    bool consent = true,
    int? month = 12,
    int? day = 14,
    CustomerStatus status = CustomerStatus.active,
  }) {
    return CustomerRecord(
      customerId: id,
      businessId: 'business-1',
      displayName: displayName,
      createdAt: created,
      updatedAt: created,
      status: status,
      phone: phone,
      birthMonth: month,
      birthDay: day,
      birthdaySmsConsent: consent,
    );
  }

  const lifetime = LicenseStatus(
    state: LicenseState.active,
    message: '',
    isLifetime: true,
  );
  const missing = LicenseStatus(state: LicenseState.missing, message: '');

  group('renderBirthdaySms', () {
    test('fills in the Romanian and English placeholders', () {
      expect(
        renderBirthdaySms(
          template: 'La mulți ani, {nume}! Te așteptăm la {afacere}.',
          customerName: 'Maria',
          businessName: 'Salon Ana',
        ),
        'La mulți ani, Maria! Te așteptăm la Salon Ana.',
      );
      expect(
        renderBirthdaySms(
          template: 'Happy birthday, {name}! See you at {business}.',
          customerName: 'Maria',
          businessName: 'Salon Ana',
        ),
        'Happy birthday, Maria! See you at Salon Ana.',
      );
    });

    test('greets without a name when the customer has none', () {
      expect(
        renderBirthdaySms(
          template: 'La mulți ani, {nume}! Te așteptăm la {afacere}.',
          customerName: '',
          businessName: 'Salon Ana',
        ),
        'La mulți ani! Te așteptăm la Salon Ana.',
      );
    });
  });

  group('smsPartCount', () {
    test('counts 160 plain characters as one SMS', () {
      expect(smsPartCount('a' * 160), 1);
      expect(smsPartCount('a' * 161), 2);
    });

    test('counts 70 characters with diacritics as one SMS', () {
      expect(smsPartCount('ă' * 70), 1);
      expect(smsPartCount('ă' * 71), 2);
      expect(smsPartCount('ă' * 135), 3);
    });

    test('the default Romanian text fits in one SMS', () {
      AppLanguage.current.value = 'ro';
      addTearDown(() => AppLanguage.current.value = 'en');
      final text = renderBirthdaySms(
        template: defaultBirthdaySmsMessage(),
        customerName: 'Alexandra',
        businessName: 'Salon Ana',
      );
      expect(smsPartCount(text), 1);
    });
  });

  group('buildBirthdaySmsConfig', () {
    test(
      'sends only active customers who agreed and have a phone and birthday',
      () {
        final config = buildBirthdaySmsConfig(
          business: business(),
          customers: [
            customer('ok'),
            customer('no-consent', consent: false),
            customer('no-phone', phone: null),
            customer('blank-phone', phone: '  '),
            customer('no-birthday', month: null, day: null),
            customer('inactive', status: CustomerStatus.inactive),
          ],
          license: lifetime,
        );
        final customers = config['customers']! as List;
        expect(customers, hasLength(1));
        final only = customers.single as Map;
        expect(only['id'], 'ok');
        expect(only['phone'], '0712345678');
        expect(only['month'], 12);
        expect(only['day'], 14);
        expect(only['message'], contains('Maria'));
        expect(only['message'], contains('Salon Ana'));
      },
    );

    test('uses the business text when it has one', () {
      final config = buildBirthdaySmsConfig(
        business: business(message: 'Salut {nume}!'),
        customers: [customer('a')],
        license: lifetime,
      );
      expect(
        ((config['customers']! as List).single as Map)['message'],
        'Salut Maria!',
      );
    });

    test('does not use the phone number as a name', () {
      final config = buildBirthdaySmsConfig(
        business: business(message: 'La mulți ani, {nume}!'),
        customers: [customer('a', displayName: '0712345678')],
        license: lifetime,
      );
      expect(
        ((config['customers']! as List).single as Map)['message'],
        'La mulți ani!',
      );
    });

    test('is enabled only when turned on and the license is active', () {
      expect(
        buildBirthdaySmsConfig(
          business: business(),
          customers: const [],
          license: lifetime,
        )['enabled'],
        isTrue,
      );
      expect(
        buildBirthdaySmsConfig(
          business: business(enabled: false),
          customers: const [],
          license: lifetime,
        )['enabled'],
        isFalse,
      );
      expect(
        buildBirthdaySmsConfig(
          business: business(),
          customers: const [],
          license: missing,
        )['enabled'],
        isFalse,
      );
    });

    test('passes the license end date, or none for a lifetime license', () {
      const timed = LicenseStatus(
        state: LicenseState.active,
        message: '',
        isLifetime: false,
        validUntil: '2027-01-31T00:00:00Z',
      );
      expect(
        buildBirthdaySmsConfig(
          business: business(),
          customers: const [],
          license: timed,
        )['licenseValidUntil'],
        DateTime.utc(2027, 1, 31).millisecondsSinceEpoch,
      );
      expect(
        buildBirthdaySmsConfig(
          business: business(),
          customers: const [],
          license: lifetime,
        )['licenseValidUntil'],
        isNull,
      );
    });

    test('passes the sending hour', () {
      expect(
        buildBirthdaySmsConfig(
          business: business(hour: 12),
          customers: const [],
          license: lifetime,
        )['hour'],
        12,
      );
    });
  });
}
