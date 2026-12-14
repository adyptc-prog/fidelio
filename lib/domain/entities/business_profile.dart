class BusinessProfile {
  const BusinessProfile({
    required this.businessId,
    required this.displayName,
    required this.createdAt,
    this.activityDomain,
    this.phone,
    this.email,
    this.address,
    this.cardAccentColor,
    this.activitySymbol,
    this.localPublicKey,
    this.referralProgramEnabled = false,
    this.birthdaySmsEnabled = false,
    this.birthdaySmsMessage,
    this.birthdaySmsHour = defaultBirthdaySmsHour,
  });

  static const defaultBirthdaySmsHour = 10;

  final String businessId;
  final String displayName;
  final DateTime createdAt;
  final String? activityDomain;
  final String? phone;
  final String? email;
  final String? address;
  final int? cardAccentColor;
  final String? activitySymbol;
  final String? localPublicKey;

  /// Whether customers can refer a friend for a reward on their loyalty
  /// cards from this business.
  final bool referralProgramEnabled;

  /// Whether the birthday SMS bot texts consenting customers on their
  /// birthday (sent by the phone itself; requires an active license).
  final bool birthdaySmsEnabled;

  /// The business's own birthday SMS text, with {name} and {business}
  /// placeholders. Null means the default text in the app language.
  final String? birthdaySmsMessage;

  /// The hour of the day (0-23) at which birthday SMS messages are sent.
  final int birthdaySmsHour;

  BusinessProfile copyWith({
    String? displayName,
    String? activityDomain,
    String? phone,
    String? email,
    String? address,
    int? cardAccentColor,
    String? activitySymbol,
    String? localPublicKey,
    bool? referralProgramEnabled,
    bool? birthdaySmsEnabled,
    String? birthdaySmsMessage,
    bool clearBirthdaySmsMessage = false,
    int? birthdaySmsHour,
  }) {
    return BusinessProfile(
      businessId: businessId,
      displayName: displayName ?? this.displayName,
      createdAt: createdAt,
      activityDomain: activityDomain ?? this.activityDomain,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      address: address ?? this.address,
      cardAccentColor: cardAccentColor ?? this.cardAccentColor,
      activitySymbol: activitySymbol ?? this.activitySymbol,
      localPublicKey: localPublicKey ?? this.localPublicKey,
      referralProgramEnabled:
          referralProgramEnabled ?? this.referralProgramEnabled,
      birthdaySmsEnabled: birthdaySmsEnabled ?? this.birthdaySmsEnabled,
      birthdaySmsMessage: clearBirthdaySmsMessage
          ? null
          : birthdaySmsMessage ?? this.birthdaySmsMessage,
      birthdaySmsHour: birthdaySmsHour ?? this.birthdaySmsHour,
    );
  }
}
