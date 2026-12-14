import '../entities/business_profile.dart';
import '../entities/customer_record.dart';
import '../entities/license_status.dart';
import '../value_objects/customer_status.dart';
import 'package:fidelio/app/localization/app_language.dart';

/// The default birthday SMS text in the app language. Kept short: with
/// Romanian diacritics one SMS holds only 70 characters.
String defaultBirthdaySmsMessage() {
  return tr(
    'La mulți ani, {nume}! Te așteptăm cu un cadou la {afacere}.',
    'Happy birthday, {name}! A gift is waiting for you at {business}.',
  );
}

/// Writes the birthday SMS for [customerName] from [template], replacing
/// {nume}/{name} and {afacere}/{business}. A customer saved without a name
/// (only a phone number) is greeted without one.
String renderBirthdaySms({
  required String template,
  required String customerName,
  required String businessName,
}) {
  var text = template
      .replaceAll('{nume}', customerName)
      .replaceAll('{name}', customerName)
      .replaceAll('{afacere}', businessName)
      .replaceAll('{business}', businessName);
  if (customerName.trim().isEmpty) {
    // "La mulți ani, !" -> "La mulți ani!"
    text = text.replaceAll(RegExp(r',\s*(?=[!.?])'), '');
  }
  return text.replaceAll(RegExp(r' {2,}'), ' ').trim();
}

/// How many SMS messages [text] takes: 160/153 characters per part with
/// the basic alphabet, 70/67 once it contains diacritics or other symbols.
int smsPartCount(String text) {
  if (text.isEmpty) {
    return 0;
  }
  final unicode = text.runes.any((rune) => !_gsmBasic.contains(rune));
  final single = unicode ? 70 : 160;
  final multi = unicode ? 67 : 153;
  final length = text.runes.length;
  return length <= single ? 1 : (length / multi).ceil();
}

final Set<int> _gsmBasic =
    '@£\$¥èéùìòÇ\nØø\rÅåΔ_ΦΓΛΩΠΨΣΘΞÆæßÉ !"#¤%&\'()*+,-./0123456789:;<=>?'
            '¡ABCDEFGHIJKLMNOPQRSTUVWXYZÄÖÑÜ§¿abcdefghijklmnopqrstuvwxyzäöñüà'
        .runes
        .toSet();

/// The data the native bot needs, as sent over the platform channel: whether
/// it may send, until when the license is valid, the sending hour and the
/// consenting customers with their messages already written.
Map<String, Object?> buildBirthdaySmsConfig({
  required BusinessProfile business,
  required List<CustomerRecord> customers,
  required LicenseStatus license,
}) {
  final template = business.birthdaySmsMessage ?? defaultBirthdaySmsMessage();
  final recipients = customers
      .where(
        (customer) =>
            customer.status == CustomerStatus.active &&
            customer.birthdaySmsConsent &&
            customer.hasBirthday &&
            (customer.phone?.trim().isNotEmpty ?? false),
      )
      .map((customer) {
        final phone = customer.phone!.trim();
        final name = customer.displayName.trim() == phone
            ? ''
            : customer.displayName.trim();
        return <String, Object?>{
          'id': customer.customerId,
          'phone': phone,
          'message': renderBirthdaySms(
            template: template,
            customerName: name,
            businessName: business.displayName,
          ),
          'month': customer.birthMonth,
          'day': customer.birthDay,
        };
      })
      .toList();

  return {
    'enabled': business.birthdaySmsEnabled && license.isActive,
    'licenseValidUntil': license.isActive && license.isLifetime != true
        ? DateTime.tryParse(license.validUntil ?? '')?.millisecondsSinceEpoch
        : null,
    'hour': business.birthdaySmsHour,
    'customers': recipients,
  };
}

/// The last birthday SMS attempt for a customer, as recorded by the bot.
class BirthdaySmsLogEntry {
  const BirthdaySmsLogEntry({
    required this.date,
    required this.status,
    this.error,
  });

  final DateTime date;

  /// queued, sent or failed.
  final String status;
  final String? error;

  bool get isFailed => status == 'failed';
  bool get isSent => status == 'sent';
}
