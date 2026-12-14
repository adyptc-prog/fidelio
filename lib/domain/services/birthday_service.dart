import '../entities/customer_record.dart';

/// How many days (the birthday itself included) the business still gets the
/// birthday reward prompt, in case Fidelio was not opened on the day.
const birthdayRewardWindowDays = 7;

/// A customer whose birthday reward prompt is due, with the date of the
/// birthday it is for (which may be a few days in the past).
class DueBirthday {
  const DueBirthday({required this.customer, required this.birthday});

  final CustomerRecord customer;

  /// The birthday date (local, midnight) this prompt is for.
  final DateTime birthday;

  /// Whether the birthday is on [today] (as opposed to a few days ago).
  bool isOn(DateTime today) {
    return birthday.year == today.year &&
        birthday.month == today.month &&
        birthday.day == today.day;
  }
}

/// The date on which a [month]/[day] birthday is celebrated in [year].
/// A February 29 birthday falls on February 28 in non-leap years.
DateTime birthdayInYear({
  required int month,
  required int day,
  required int year,
}) {
  if (month == 2 && day == 29 && !_isLeapYear(year)) {
    return DateTime(year, 2, 28);
  }
  return DateTime(year, month, day);
}

/// Customers (with a birthday set) whose most recent birthday was within the
/// last [windowDays] days (today included) and who have not already been
/// prompted for that birthday. Ordered oldest birthday first.
List<DueBirthday> customersWithBirthdayDue(
  List<CustomerRecord> customers, {
  required DateTime today,
  int windowDays = birthdayRewardWindowDays,
}) {
  final todayDate = DateTime(today.year, today.month, today.day);
  final due = <DueBirthday>[];
  for (final customer in customers) {
    final month = customer.birthMonth;
    final day = customer.birthDay;
    if (month == null || day == null) {
      continue;
    }
    var birthday = birthdayInYear(month: month, day: day, year: todayDate.year);
    if (birthday.isAfter(todayDate)) {
      birthday = birthdayInYear(
        month: month,
        day: day,
        year: todayDate.year - 1,
      );
    }
    if (_daysBetween(birthday, todayDate) >= windowDays) {
      continue;
    }
    final lastPromptYear = customer.lastBirthdayPromptYear;
    if (lastPromptYear != null && lastPromptYear >= birthday.year) {
      continue;
    }
    due.add(DueBirthday(customer: customer, birthday: birthday));
  }
  due.sort((a, b) => a.birthday.compareTo(b.birthday));
  return due;
}

/// The next date/time at which [month]/[day] occurs at [hour]:[minute],
/// strictly after [from]. Used to schedule a yearly-recurring reminder.
/// A February 29 birthday falls on February 28 in non-leap years.
DateTime nextBirthdayOccurrence({
  required int month,
  required int day,
  required DateTime from,
  int hour = 9,
  int minute = 0,
}) {
  DateTime at(int year) {
    final date = birthdayInYear(month: month, day: day, year: year);
    return DateTime(date.year, date.month, date.day, hour, minute);
  }

  var next = at(from.year);
  if (!next.isAfter(from)) {
    next = at(from.year + 1);
  }
  return next;
}

bool _isLeapYear(int year) {
  return (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;
}

/// Whole calendar days from [from] to [to], unaffected by daylight saving.
int _daysBetween(DateTime from, DateTime to) {
  final a = DateTime.utc(from.year, from.month, from.day);
  final b = DateTime.utc(to.year, to.month, to.day);
  return b.difference(a).inDays;
}
