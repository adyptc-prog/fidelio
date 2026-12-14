import 'package:flutter_test/flutter_test.dart';
import 'package:fidelio/domain/entities/customer_record.dart';
import 'package:fidelio/domain/services/birthday_service.dart';
import 'package:fidelio/domain/value_objects/customer_status.dart';

void main() {
  CustomerRecord customer({
    required String id,
    int? birthMonth,
    int? birthDay,
    int? lastBirthdayPromptYear,
  }) {
    final created = DateTime(2026, 1, 1);
    return CustomerRecord(
      customerId: id,
      businessId: 'business-1',
      displayName: 'Customer $id',
      createdAt: created,
      updatedAt: created,
      status: CustomerStatus.active,
      birthMonth: birthMonth,
      birthDay: birthDay,
      lastBirthdayPromptYear: lastBirthdayPromptYear,
    );
  }

  group('customersWithBirthdayDue', () {
    final today = DateTime(2026, 5, 13, 15, 30);

    test('includes a customer whose birthday is today', () {
      final result = customersWithBirthdayDue([
        customer(id: 'a', birthMonth: 5, birthDay: 13),
      ], today: today);
      expect(result, hasLength(1));
      expect(result.single.customer.customerId, 'a');
      expect(result.single.birthday, DateTime(2026, 5, 13));
      expect(result.single.isOn(today), isTrue);
    });

    test('excludes customers without a birthday set', () {
      final result = customersWithBirthdayDue([
        customer(id: 'a'),
      ], today: today);
      expect(result, isEmpty);
    });

    test('excludes a birthday that has not come yet', () {
      final result = customersWithBirthdayDue([
        customer(id: 'a', birthMonth: 5, birthDay: 14),
        customer(id: 'b', birthMonth: 6, birthDay: 13),
      ], today: today);
      expect(result, isEmpty);
    });

    test('includes a birthday up to 6 days ago (7-day window)', () {
      final result = customersWithBirthdayDue([
        customer(id: 'a', birthMonth: 5, birthDay: 7),
      ], today: today);
      expect(result, hasLength(1));
      expect(result.single.birthday, DateTime(2026, 5, 7));
      expect(result.single.isOn(today), isFalse);
    });

    test('excludes a birthday 7 days ago (window closed)', () {
      final result = customersWithBirthdayDue([
        customer(id: 'a', birthMonth: 5, birthDay: 6),
      ], today: today);
      expect(result, isEmpty);
    });

    test('excludes customers already prompted for this birthday', () {
      final result = customersWithBirthdayDue([
        customer(
          id: 'a',
          birthMonth: 5,
          birthDay: 13,
          lastBirthdayPromptYear: 2026,
        ),
        customer(
          id: 'b',
          birthMonth: 5,
          birthDay: 10,
          lastBirthdayPromptYear: 2026,
        ),
      ], today: today);
      expect(result, isEmpty);
    });

    test('includes a customer prompted in a previous year', () {
      final result = customersWithBirthdayDue([
        customer(
          id: 'a',
          birthMonth: 5,
          birthDay: 13,
          lastBirthdayPromptYear: 2025,
        ),
      ], today: today);
      expect(result, hasLength(1));
    });

    test('orders several due birthdays oldest first', () {
      final result = customersWithBirthdayDue([
        customer(id: 'today', birthMonth: 5, birthDay: 13),
        customer(id: 'older', birthMonth: 5, birthDay: 9),
        customer(id: 'middle', birthMonth: 5, birthDay: 11),
      ], today: today);
      expect(result.map((due) => due.customer.customerId), [
        'older',
        'middle',
        'today',
      ]);
    });

    group('across the new year', () {
      final january3 = DateTime(2027, 1, 3, 10);

      test('a December 30 birthday is still due on January 3', () {
        final result = customersWithBirthdayDue([
          customer(
            id: 'a',
            birthMonth: 12,
            birthDay: 30,
            lastBirthdayPromptYear: 2025,
          ),
        ], today: january3);
        expect(result, hasLength(1));
        expect(result.single.birthday, DateTime(2026, 12, 30));
      });

      test('is not due again when already prompted for it in December', () {
        final result = customersWithBirthdayDue([
          customer(
            id: 'a',
            birthMonth: 12,
            birthDay: 30,
            lastBirthdayPromptYear: 2026,
          ),
        ], today: january3);
        expect(result, isEmpty);
      });
    });

    group('February 29 birthday', () {
      test('is due on February 28 in a non-leap year', () {
        final result = customersWithBirthdayDue([
          customer(id: 'a', birthMonth: 2, birthDay: 29),
        ], today: DateTime(2027, 2, 28, 9));
        expect(result, hasLength(1));
        expect(result.single.birthday, DateTime(2027, 2, 28));
        expect(result.single.isOn(DateTime(2027, 2, 28)), isTrue);
      });

      test('is due on February 29 in a leap year, not on the 28th', () {
        final leapBirthday = customer(id: 'a', birthMonth: 2, birthDay: 29);
        expect(
          customersWithBirthdayDue([
            leapBirthday,
          ], today: DateTime(2028, 2, 28)),
          isEmpty,
        );
        final onTheDay = customersWithBirthdayDue([
          leapBirthday,
        ], today: DateTime(2028, 2, 29));
        expect(onTheDay.single.birthday, DateTime(2028, 2, 29));
      });
    });
  });

  group('birthdayInYear', () {
    test('keeps an ordinary date as is', () {
      expect(
        birthdayInYear(month: 5, day: 13, year: 2027),
        DateTime(2027, 5, 13),
      );
    });

    test('moves February 29 to February 28 in non-leap years only', () {
      expect(
        birthdayInYear(month: 2, day: 29, year: 2027),
        DateTime(2027, 2, 28),
      );
      expect(
        birthdayInYear(month: 2, day: 29, year: 2100),
        DateTime(2100, 2, 28),
      );
      expect(
        birthdayInYear(month: 2, day: 29, year: 2028),
        DateTime(2028, 2, 29),
      );
      expect(
        birthdayInYear(month: 2, day: 29, year: 2000),
        DateTime(2000, 2, 29),
      );
    });
  });

  group('nextBirthdayOccurrence', () {
    test('schedules later this year when the date has not passed yet', () {
      final from = DateTime(2026, 5, 1, 8);
      final next = nextBirthdayOccurrence(month: 5, day: 13, from: from);
      expect(next, DateTime(2026, 5, 13, 9));
    });

    test('schedules next year when the date already passed', () {
      final from = DateTime(2026, 6, 1, 8);
      final next = nextBirthdayOccurrence(month: 5, day: 13, from: from);
      expect(next, DateTime(2027, 5, 13, 9));
    });

    test('schedules next year when it is today but past the target hour', () {
      final from = DateTime(2026, 5, 13, 10);
      final next = nextBirthdayOccurrence(month: 5, day: 13, from: from);
      expect(next, DateTime(2027, 5, 13, 9));
    });

    test('schedules a February 29 birthday on February 28 in 2027', () {
      final from = DateTime(2026, 12, 14, 12);
      final next = nextBirthdayOccurrence(month: 2, day: 29, from: from);
      expect(next, DateTime(2027, 2, 28, 9));
    });

    test('schedules a February 29 birthday on February 29 in 2028', () {
      final from = DateTime(2027, 3, 1, 12);
      final next = nextBirthdayOccurrence(month: 2, day: 29, from: from);
      expect(next, DateTime(2028, 2, 29, 9));
    });
  });
}
