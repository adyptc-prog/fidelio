import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:fidelio/app/app.dart';
import 'package:fidelio/app/providers/app_settings_providers.dart';
import 'package:fidelio/app/providers/birthday_sms_providers.dart';
import 'package:fidelio/app/providers/business_customers_providers.dart';
import 'package:fidelio/data/services/birthday_sms_service.dart';
import 'package:fidelio/app/providers/client_wallet_providers.dart';
import 'package:fidelio/app/providers/license_providers.dart';
import 'package:fidelio/core/constants/app_constants.dart';
import 'package:fidelio/data/local_db/app_database.dart';
import 'package:fidelio/data/repositories/drift_repositories.dart';
import 'package:fidelio/domain/entities/app_settings.dart';
import 'package:fidelio/domain/entities/business_profile.dart';
import 'package:fidelio/domain/entities/customer_record.dart';
import 'package:fidelio/domain/entities/license_status.dart';
import 'package:fidelio/domain/entities/loyalty_card.dart';
import 'package:fidelio/domain/entities/subscription_card.dart';
import 'package:fidelio/domain/entities/wallet_card.dart';
import 'package:fidelio/domain/value_objects/app_mode.dart';
import 'package:fidelio/domain/value_objects/card_status.dart';
import 'package:fidelio/domain/value_objects/loyalty_program_type.dart';
import 'package:fidelio/domain/value_objects/subscription_type.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _testClientWalletId = 'wallet-test';

/// Stands in for the native birthday SMS bot: records what it is given and
/// grants the SMS permission when asked.
class _FakeBirthdaySmsService extends BirthdaySmsService {
  final syncs = <Map<String, Object?>>[];
  bool permission = false;

  @override
  Future<void> sync(Map<String, Object?> config) async => syncs.add(config);

  @override
  Future<bool> hasSmsPermission() async => permission;

  @override
  Future<bool> requestSmsPermission() async => permission = true;

  @override
  Future<String> autostartState() async => 'notApplicable';
}

void main() {
  testWidgets('shows mode selection screen', (WidgetTester tester) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clientWalletIdProvider.overrideWith(
            (ref) async => _testClientWalletId,
          ),
        ],
        child: const LocalLoyaltyApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Fidelio'), findsOneWidget);
    expect(find.text('Choose how to use the app'), findsOneWidget);
    expect(find.text('Use as Business'), findsOneWidget);
    expect(find.text('Use as Client'), findsOneWidget);
  });

  testWidgets('saved business mode without profile shows setup', (
    tester,
  ) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);

    await DriftAppSettingsRepository(db).saveSelectedMode(AppMode.business);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const LocalLoyaltyApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Set Up Business'), findsOneWidget);
    expect(find.text('Choose how to use the app'), findsNothing);
  });

  testWidgets('saved business mode with profile starts in dashboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = AppDatabase.memory();
    addTearDown(db.close);

    await DriftAppSettingsRepository(db).saveSelectedMode(AppMode.business);
    await DriftBusinessRepository(db).saveBusinessProfile(
      BusinessProfile(
        businessId: 'business-1',
        displayName: 'Coffee Shop',
        createdAt: DateTime.utc(2026, 5, 12),
        activityDomain: 'Coffee',
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const LocalLoyaltyApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Business Mode'), findsOneWidget);
    expect(find.text('Set Up Business'), findsNothing);
    expect(find.text('Dashboard'), findsNothing);
    expect(find.text('Recent Scans'), findsOneWidget);
    expect(find.text('Create Membership'), findsNothing);
    expect(find.text('Create Loyalty Card'), findsNothing);
    expect(find.text(AppConstants.appVersionLabel), findsOneWidget);
    expect(find.text(AppConstants.appTagline), findsOneWidget);
    expect(find.text(AppConstants.appWebsite), findsOneWidget);
    expect(find.byTooltip('Settings'), findsOneWidget);
    expect(find.text('Leaderboard'), findsOneWidget);
  });

  testWidgets(
    'business leaderboard orders customers by rank and shows visits',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = AppDatabase.memory();
      addTearDown(db.close);

      await DriftAppSettingsRepository(db).saveSelectedMode(AppMode.business);
      await DriftBusinessRepository(db).saveBusinessProfile(
        BusinessProfile(
          businessId: 'business-1',
          displayName: 'Coffee Shop',
          createdAt: DateTime.utc(2026, 5, 13),
        ),
      );
      await DriftCustomerRepository(db).saveCustomer(
        CustomerRecord(
          customerId: 'customer-bronze',
          businessId: 'business-1',
          createdAt: DateTime.utc(2026, 5, 13),
          updatedAt: DateTime.utc(2026, 5, 13),
          displayName: 'Bronze Ana',
          rewardsEarned: 1,
        ),
      );
      await DriftCustomerRepository(db).saveCustomer(
        CustomerRecord(
          customerId: 'customer-vip',
          businessId: 'business-1',
          createdAt: DateTime.utc(2026, 5, 13),
          updatedAt: DateTime.utc(2026, 5, 13),
          displayName: 'VIP Radu',
          rewardsEarned: 12,
          lastVisitAt: DateTime.utc(2026, 6, 1),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const LocalLoyaltyApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Leaderboard'));
      await tester.pumpAndSettle();

      expect(find.text('VIP Radu'), findsOneWidget);
      expect(find.text('Bronze Ana'), findsOneWidget);
      expect(find.textContaining('2026-06-01'), findsOneWidget);
      expect(find.text('Never visited'), findsOneWidget);

      final vipOffset = tester.getTopLeft(find.text('VIP Radu')).dy;
      final bronzeOffset = tester.getTopLeft(find.text('Bronze Ana')).dy;
      expect(vipOffset, lessThan(bronzeOffset));
    },
  );

  testWidgets(
    'business dashboard prompts a birthday reward and grants a stamp',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = AppDatabase.memory();
      addTearDown(db.close);
      final today = DateTime.now();

      await DriftAppSettingsRepository(db).saveSelectedMode(AppMode.business);
      await DriftBusinessRepository(db).saveBusinessProfile(
        BusinessProfile(
          businessId: 'business-1',
          displayName: 'Coffee Shop',
          createdAt: DateTime.utc(2026, 5, 13),
        ),
      );
      await DriftCustomerRepository(db).saveCustomer(
        CustomerRecord(
          customerId: 'customer-1',
          businessId: 'business-1',
          createdAt: DateTime.utc(2026, 5, 13),
          updatedAt: DateTime.utc(2026, 5, 13),
          displayName: 'Ana Client',
          birthMonth: today.month,
          birthDay: today.day,
        ),
      );
      await DriftCardRepository(db).saveLoyaltyCard(
        LoyaltyCard(
          businessId: 'business-1',
          cardId: 'loyalty-1',
          customerId: 'customer-1',
          name: 'Coffee Loyalty',
          createdAt: DateTime.utc(2026, 5, 13),
          status: CardStatus.active,
          currentStamps: 2,
          rewardThreshold: 8,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const LocalLoyaltyApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Birthday Reward'), findsOneWidget);
      expect(find.textContaining("Ana Client's birthday"), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Yes'));
      await tester.pumpAndSettle();

      expect(find.text('Happy Birthday, Ana Client!'), findsOneWidget);

      final updatedCard = await DriftCardRepository(
        db,
      ).getLoyaltyCard('loyalty-1');
      expect(updatedCard?.currentStamps, 3);

      final updatedCustomer = await DriftCustomerRepository(
        db,
      ).getCustomer('customer-1');
      expect(updatedCustomer?.lastBirthdayPromptYear, today.year);
    },
  );

  testWidgets(
    'saving a customer with a birthday today closes the form; the reward prompt waits for the dashboard',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = AppDatabase.memory();
      addTearDown(db.close);
      await _seedBusinessWithCustomer(db);
      final today = DateTime.now();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const LocalLoyaltyApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.people));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ana Client'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit Customer'));
      await tester.pumpAndSettle();

      // Pick today's month/day through the date picker's text input mode.
      await tester.tap(find.byIcon(Icons.cake_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField).last,
        '${today.month}/${today.day}/2000',
      );
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      // The form closed and no reward prompt opened over the client screen.
      expect(find.text('Birthday optional'), findsNothing);
      expect(find.text('Birthday Reward'), findsNothing);
      final saved = await DriftCustomerRepository(db).getCustomer('customer-1');
      expect(saved?.birthMonth, today.month);
      expect(saved?.birthDay, today.day);

      // Back on the dashboard, the prompt shows up.
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(find.text('Birthday Reward'), findsOneWidget);
    },
  );

  testWidgets(
    'business dashboard prompts a birthday reward after midnight while it stays open',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = AppDatabase.memory();
      addTearDown(db.close);
      var now = DateTime(2026, 5, 12, 23, 59, 30);

      await DriftAppSettingsRepository(db).saveSelectedMode(AppMode.business);
      await DriftBusinessRepository(db).saveBusinessProfile(
        BusinessProfile(
          businessId: 'business-1',
          displayName: 'Coffee Shop',
          createdAt: DateTime.utc(2026, 5, 1),
        ),
      );
      await DriftCustomerRepository(db).saveCustomer(
        CustomerRecord(
          customerId: 'customer-1',
          businessId: 'business-1',
          createdAt: DateTime.utc(2026, 5, 1),
          updatedAt: DateTime.utc(2026, 5, 1),
          displayName: 'Ana Client',
          birthMonth: 5,
          birthDay: 13,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            birthdayClockProvider.overrideWithValue(() => now),
          ],
          child: const LocalLoyaltyApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Birthday Reward'), findsNothing);

      now = DateTime(2026, 5, 13, 0, 0, 30);
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();

      expect(find.text('Birthday Reward'), findsOneWidget);
      expect(find.textContaining("Ana Client's birthday"), findsOneWidget);
    },
  );

  testWidgets(
    'business dashboard still prompts a birthday reward a few days later',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = AppDatabase.memory();
      addTearDown(db.close);
      final now = DateTime.now();
      final birthday = DateTime(now.year, now.month, now.day - 3);
      const months = [
        'January',
        'February',
        'March',
        'April',
        'May',
        'June',
        'July',
        'August',
        'September',
        'October',
        'November',
        'December',
      ];

      await DriftAppSettingsRepository(db).saveSelectedMode(AppMode.business);
      await DriftBusinessRepository(db).saveBusinessProfile(
        BusinessProfile(
          businessId: 'business-1',
          displayName: 'Coffee Shop',
          createdAt: DateTime.utc(2026, 5, 13),
        ),
      );
      await DriftCustomerRepository(db).saveCustomer(
        CustomerRecord(
          customerId: 'customer-1',
          businessId: 'business-1',
          createdAt: DateTime.utc(2026, 5, 13),
          updatedAt: DateTime.utc(2026, 5, 13),
          displayName: 'Ana Client',
          birthMonth: birthday.month,
          birthDay: birthday.day,
        ),
      );
      await DriftCardRepository(db).saveLoyaltyCard(
        LoyaltyCard(
          businessId: 'business-1',
          cardId: 'loyalty-1',
          customerId: 'customer-1',
          name: 'Coffee Loyalty',
          createdAt: DateTime.utc(2026, 5, 13),
          status: CardStatus.active,
          currentStamps: 2,
          rewardThreshold: 8,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const LocalLoyaltyApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Birthday Reward'), findsOneWidget);
      expect(
        find.textContaining(
          "Ana Client's birthday was on "
          '${months[birthday.month - 1]} ${birthday.day}.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Yes'));
      await tester.pumpAndSettle();

      expect(find.text('Happy Birthday, Ana Client!'), findsOneWidget);

      final updatedCard = await DriftCardRepository(
        db,
      ).getLoyaltyCard('loyalty-1');
      expect(updatedCard?.currentStamps, 3);

      final updatedCustomer = await DriftCustomerRepository(
        db,
      ).getCustomer('customer-1');
      expect(updatedCustomer?.lastBirthdayPromptYear, birthday.year);
    },
  );

  testWidgets('declining a birthday reward does not change the loyalty card', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = AppDatabase.memory();
    addTearDown(db.close);
    final today = DateTime.now();

    await DriftAppSettingsRepository(db).saveSelectedMode(AppMode.business);
    await DriftBusinessRepository(db).saveBusinessProfile(
      BusinessProfile(
        businessId: 'business-1',
        displayName: 'Coffee Shop',
        createdAt: DateTime.utc(2026, 5, 13),
      ),
    );
    await DriftCustomerRepository(db).saveCustomer(
      CustomerRecord(
        customerId: 'customer-1',
        businessId: 'business-1',
        createdAt: DateTime.utc(2026, 5, 13),
        updatedAt: DateTime.utc(2026, 5, 13),
        displayName: 'Ana Client',
        birthMonth: today.month,
        birthDay: today.day,
      ),
    );
    await DriftCardRepository(db).saveLoyaltyCard(
      LoyaltyCard(
        businessId: 'business-1',
        cardId: 'loyalty-1',
        customerId: 'customer-1',
        name: 'Coffee Loyalty',
        createdAt: DateTime.utc(2026, 5, 13),
        status: CardStatus.active,
        currentStamps: 2,
        rewardThreshold: 8,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const LocalLoyaltyApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Birthday Reward'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'No'));
    await tester.pumpAndSettle();

    expect(find.text('Birthday Reward'), findsNothing);
    final updatedCard = await DriftCardRepository(
      db,
    ).getLoyaltyCard('loyalty-1');
    expect(updatedCard?.currentStamps, 2);

    final updatedCustomer = await DriftCustomerRepository(
      db,
    ).getCustomer('customer-1');
    expect(updatedCustomer?.lastBirthdayPromptYear, today.year);
  });

  testWidgets(
    'client home shows only wallet cards import and settings actions',
    (tester) async {
      final db = AppDatabase.memory();
      addTearDown(db.close);

      await DriftAppSettingsRepository(db).saveSelectedMode(AppMode.client);
      await DriftWalletRepository(db).saveWalletCard(
        WalletCard(
          walletCardId: 'wallet-card-1',
          walletId: _testClientWalletId,
          businessId: 'business-1',
          cardId: 'subscription-1',
          cardType: 'subscription',
          displayName: '10 entries',
          createdAt: DateTime.utc(2026, 5, 13),
          status: CardStatus.active,
          businessName: 'Coffee Shop',
          entriesTotal: 10,
          entriesRemaining: 8,
          validUntil: DateTime.utc(2026, 6, 13),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            clientWalletIdProvider.overrideWith(
              (ref) async => _testClientWalletId,
            ),
          ],
          child: const LocalLoyaltyApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('My Cards'), findsOneWidget);
      expect(find.text('Import Card'), findsOneWidget);
      expect(find.text('Recommend Fidelio'), findsOneWidget);
      expect(find.text('Copy Recommendation Text'), findsNothing);
      expect(find.byIcon(Icons.settings), findsOneWidget);
      expect(find.text('Settings'), findsNothing);
      expect(find.text('Portofel'), findsNothing);
      expect(find.text('Dynamic QR'), findsNothing);
    },
  );

  testWidgets('client can open and edit the Fidelio recommendation message', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = AppDatabase.memory();
    addTearDown(db.close);

    await DriftAppSettingsRepository(db).saveSelectedMode(AppMode.client);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clientWalletIdProvider.overrideWith(
            (ref) async => _testClientWalletId,
          ),
        ],
        child: const LocalLoyaltyApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Recommend Fidelio'));
    await tester.pumpAndSettle();

    expect(find.text('Recommend Fidelio'), findsWidgets);
    expect(find.text(AppConstants.recommendationText), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
    expect(find.text('Copy Text'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'A custom message.');
    await tester.pump();

    expect(find.text('A custom message.'), findsOneWidget);
    expect(find.text(AppConstants.recommendationText), findsNothing);
  });

  testWidgets('client settings control view zoom and dark mode', (
    tester,
  ) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);

    await DriftAppSettingsRepository(db).saveSelectedMode(AppMode.client);
    await DriftAppSettingsRepository(
      db,
    ).saveClientWalletId(_testClientWalletId);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const LocalLoyaltyApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byIcon(Icons.settings));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byIcon(Icons.settings));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle();

    expect(find.text('Card View'), findsOneWidget);
    expect(find.text('Grid'), findsOneWidget);
    expect(find.text('List'), findsOneWidget);
    expect(find.text('Zoom'), findsOneWidget);
    expect(find.text('Normal'), findsOneWidget);
    expect(find.text('Large'), findsOneWidget);
    expect(find.text('Dark Mode'), findsOneWidget);
    expect(find.text('Wallet ID'), findsOneWidget);
    expect(find.text(_testClientWalletId), findsOneWidget);
    expect(find.byTooltip('Copy Wallet ID'), findsOneWidget);

    await tester.tap(find.text('Grid'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -260));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Large'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();

    final settings = await DriftAppSettingsRepository(db).loadSettings();
    expect(settings.clientCardsViewMode, ClientCardsViewMode.grid);
    expect(settings.zoomMode, AppZoomMode.large);
    expect(settings.darkMode, isTrue);
  });

  testWidgets('client cards use grid view setting', (tester) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);

    final settingsRepository = DriftAppSettingsRepository(db);
    await settingsRepository.saveSelectedMode(AppMode.client);
    await settingsRepository.saveClientCardsViewMode(ClientCardsViewMode.grid);
    await DriftWalletRepository(db).saveWalletCard(
      WalletCard(
        walletCardId: 'wallet-card-1',
        walletId: _testClientWalletId,
        businessId: 'business-1',
        cardId: 'subscription-1',
        cardType: 'subscription',
        displayName: '10 entries',
        createdAt: DateTime.utc(2026, 5, 13),
        status: CardStatus.active,
        businessName: 'Coffee Shop',
        entriesTotal: 10,
        entriesRemaining: 8,
        scanValue: 1,
        validUntil: DateTime.utc(2026, 6, 13),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clientWalletIdProvider.overrideWith(
            (ref) async => _testClientWalletId,
          ),
        ],
        child: const LocalLoyaltyApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('My Cards'));
    await tester.pumpAndSettle();

    expect(find.byType(GridView), findsOneWidget);
    expect(find.text('10 entries'), findsOneWidget);
  });

  testWidgets('business creates subscription from client details', (
    tester,
  ) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    await _seedBusinessWithCustomer(db);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const LocalLoyaltyApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.people));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana Client'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Create Membership'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final subscriptions = await DriftCardRepository(
      db,
    ).listSubscriptionCards('business-1');
    expect(subscriptions, hasLength(1));
    expect(subscriptions.single.customerId, 'customer-1');
    expect(find.text('Membership monthly'), findsOneWidget);
  });

  testWidgets('business creates loyalty card from client details', (
    tester,
  ) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    await _seedBusinessWithCustomer(db);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const LocalLoyaltyApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.people));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana Client'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Create Loyalty Card'));
    await tester.pumpAndSettle();

    expect(find.text('Loyalty Program Type'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final loyaltyCards = await DriftCardRepository(
      db,
    ).listLoyaltyCards('business-1');
    expect(loyaltyCards, hasLength(1));
    expect(loyaltyCards.single.customerId, 'customer-1');
    expect(loyaltyCards.single.rewardThreshold, 8);
    expect(loyaltyCards.single.programType, LoyaltyProgramType.stamps);
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.text('Loyalty Card'), findsOneWidget);
    expect(find.text('0/8 stamps'), findsOneWidget);
  });

  testWidgets('business creates delivery loyalty card from client details', (
    tester,
  ) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    await _seedBusinessWithCustomer(db);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const LocalLoyaltyApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.people));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana Client'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Create Loyalty Card'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Stamps'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delivery').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final loyaltyCards = await DriftCardRepository(
      db,
    ).listLoyaltyCards('business-1');
    expect(loyaltyCards, hasLength(1));
    expect(loyaltyCards.single.programType, LoyaltyProgramType.delivery);
    expect(loyaltyCards.single.rewardThreshold, 5);
  });

  testWidgets('business delivery loyalty details adds stamp without QR or NFC', (
    tester,
  ) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    await _seedBusinessWithCustomer(db);
    await DriftCardRepository(db).saveLoyaltyCard(
      LoyaltyCard(
        businessId: 'business-1',
        cardId: 'loyalty-delivery-1',
        customerId: 'customer-1',
        name: 'Delivery Pizza',
        createdAt: DateTime.utc(2026, 5, 19),
        status: CardStatus.active,
        currentStamps: 4,
        rewardThreshold: 5,
        programType: LoyaltyProgramType.delivery,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clientWalletIdProvider.overrideWith(
            (ref) async => _testClientWalletId,
          ),
        ],
        child: const LocalLoyaltyApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.people));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana Client'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delivery Pizza'));
    await tester.pumpAndSettle();

    expect(find.text('Send to Client by QR'), findsNothing);
    expect(find.text('Send to Client by NFC'), findsNothing);
    expect(find.text('Add Stamp'), findsOneWidget);

    await tester.tap(find.text('Add Stamp'));
    await tester.pumpAndSettle();

    final updated = await DriftCardRepository(
      db,
    ).getLoyaltyCard('loyalty-delivery-1');
    expect(updated?.currentStamps, 5);
    expect(updated?.isBonusPending, isTrue);
    expect(
      find.text(
        'Stamp added. Progress: 5/5. All entries reached! The next entry will be the bonus one.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Redeem Bonus Entry'));
    await tester.pumpAndSettle();
    expect(find.text('Redeem bonus entry?'), findsOneWidget);
    await tester.tap(find.text('Redeem'));
    await tester.pumpAndSettle();

    final redeemed = await DriftCardRepository(
      db,
    ).getLoyaltyCard('loyalty-delivery-1');
    expect(redeemed?.isCompleted, isTrue);
    expect(
      find.text(
        'This card has been fully used. Create a new card for this client.',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'business membership shows license message before the form at free limit',
    (tester) async {
      final db = AppDatabase.memory();
      addTearDown(db.close);
      await _seedBusinessWithCustomer(db);
      await _seedFreeLimitCards(db);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const LocalLoyaltyApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.people));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ana Client'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Create Membership'));
      await tester.pumpAndSettle();

      // Limita e verificată înainte de formular — nu se mai completează degeaba.
      expect(find.text('Save'), findsNothing);

      expect(find.text('License required'), findsOneWidget);
      expect(find.textContaining('voltacademy007@gmail.com'), findsOneWidget);
      expect(
        await DriftCardRepository(db).listSubscriptionCards('business-1'),
        hasLength(10),
      );
    },
  );

  testWidgets(
    'business loyalty shows license message before the form at free limit',
    (tester) async {
      final db = AppDatabase.memory();
      addTearDown(db.close);
      await _seedBusinessWithCustomer(db);
      await _seedFreeLimitCards(db);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const LocalLoyaltyApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.people));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ana Client'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Create Loyalty Card'));
      await tester.pumpAndSettle();

      // Limita e verificată înainte de formular — nu se mai completează degeaba.
      expect(find.text('Save'), findsNothing);

      expect(find.text('License required'), findsOneWidget);
      expect(find.textContaining('voltacademy007@gmail.com'), findsOneWidget);
      expect(
        await DriftCardRepository(db).listLoyaltyCards('business-1'),
        isEmpty,
      );
    },
  );

  testWidgets('business deletes customer from client details', (tester) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    await _seedBusinessWithCustomer(db);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const LocalLoyaltyApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.people));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana Client'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Delete Customer'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Are you sure you want to permanently delete this customer from the local database?',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(await DriftCustomerRepository(db).getCustomer('customer-1'), isNull);
  });

  testWidgets('business settings exposes company data section', (tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = AppDatabase.memory();
    addTearDown(db.close);
    await _seedBusinessWithCustomer(db);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const LocalLoyaltyApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byIcon(Icons.settings));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle();

    expect(find.text('Business Details'), findsOneWidget);
    expect(find.text('Business Name'), findsNothing);

    await tester.tap(find.text('Business Details'));
    await tester.pumpAndSettle();

    expect(find.text('Business Name'), findsOneWidget);
    expect(find.text('Activity Symbol'), findsOneWidget);
    expect(find.text('Card Color'), findsOneWidget);
    expect(find.text('Default'), findsWidgets);
    expect(find.text('Save Changes'), findsOneWidget);
  });

  testWidgets('business settings toggles the referral program', (tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = AppDatabase.memory();
    addTearDown(db.close);
    await _seedBusinessWithCustomer(db);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const LocalLoyaltyApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byIcon(Icons.settings));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle();

    expect(find.text('Referral Program'), findsOneWidget);
    final initialSwitch = tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'Referral Program'),
    );
    expect(initialSwitch.value, isFalse);

    await tester.tap(find.widgetWithText(SwitchListTile, 'Referral Program'));
    await tester.pumpAndSettle();

    final updated = await DriftBusinessRepository(
      db,
    ).getBusinessProfile('business-1');
    expect(updated?.referralProgramEnabled, isTrue);
  });

  testWidgets('business settings control view zoom and dark mode', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = AppDatabase.memory();
    addTearDown(db.close);
    await _seedBusinessWithCustomer(db);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const LocalLoyaltyApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle();

    expect(find.text('Customer View'), findsOneWidget);
    expect(find.text('Grid'), findsOneWidget);
    expect(find.text('List'), findsOneWidget);
    expect(find.text('Zoom'), findsOneWidget);
    expect(find.text('Dark Mode'), findsOneWidget);

    await tester.tap(find.text('Grid'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -260));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Large'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(SwitchListTile, 'Dark Mode'));
    await tester.pumpAndSettle();

    final settings = await DriftAppSettingsRepository(db).loadSettings();
    expect(settings.businessClientsViewMode, BusinessClientsViewMode.grid);
    expect(settings.zoomMode, AppZoomMode.large);
    expect(settings.darkMode, isTrue);
  });

  testWidgets('business clients list shows the customer rank', (tester) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    await DriftAppSettingsRepository(db).saveSelectedMode(AppMode.business);
    await DriftBusinessRepository(db).saveBusinessProfile(
      BusinessProfile(
        businessId: 'business-1',
        displayName: 'Coffee Shop',
        createdAt: DateTime.utc(2026, 5, 13),
      ),
    );
    await DriftCustomerRepository(db).saveCustomer(
      CustomerRecord(
        customerId: 'customer-1',
        businessId: 'business-1',
        createdAt: DateTime.utc(2026, 5, 13),
        updatedAt: DateTime.utc(2026, 5, 13),
        displayName: 'Ana Client',
        rewardsEarned: 4,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const LocalLoyaltyApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.people));
    await tester.pumpAndSettle();

    expect(find.textContaining('Silver'), findsOneWidget);
    expect(find.byIcon(Icons.workspace_premium), findsOneWidget);
  });

  testWidgets('business clients use grid view setting', (tester) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    await _seedBusinessWithCustomer(db);
    await DriftAppSettingsRepository(
      db,
    ).saveBusinessClientsViewMode(BusinessClientsViewMode.grid);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const LocalLoyaltyApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.people));
    await tester.pumpAndSettle();

    expect(find.byType(GridView), findsOneWidget);
    expect(find.text('Ana Client'), findsOneWidget);
  });

  testWidgets('business can create customer with phone only', (tester) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    await _seedBusinessWithCustomer(db);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const LocalLoyaltyApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.people));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add Customer'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(1), '0711111111');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final customers = await DriftCustomerRepository(
      db,
    ).searchCustomers('business-1', '0711111111');
    expect(customers.single.displayName, '0711111111');
    expect(customers.single.phone, '0711111111');
  });

  testWidgets('client card details opens dynamic QR access page', (
    tester,
  ) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);

    await DriftAppSettingsRepository(db).saveSelectedMode(AppMode.client);
    await DriftWalletRepository(db).saveWalletCard(
      WalletCard(
        walletCardId: 'wallet-card-1',
        walletId: _testClientWalletId,
        businessId: 'business-1',
        cardId: 'subscription-1',
        cardType: 'subscription',
        displayName: '10 entries',
        createdAt: DateTime.utc(2026, 5, 13),
        status: CardStatus.active,
        businessName: 'Coffee Shop',
        entriesTotal: 10,
        entriesRemaining: 8,
        validUntil: DateTime.utc(2026, 6, 13),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clientWalletIdProvider.overrideWith(
            (ref) async => _testClientWalletId,
          ),
        ],
        child: const LocalLoyaltyApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('My Cards'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('10 entries'));
    await tester.pumpAndSettle();
    expect(find.text('Update my card'), findsNothing);

    await tester.tap(find.text('Generate QR Code'));
    await tester.pumpAndSettle();

    expect(find.text('QR Access'), findsOneWidget);
    expect(find.text('Show this code for scanning.'), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);
    await tester.drag(find.byType(ListView).last, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'After the business scans this access code, tap Update to refresh this phone wallet locally.',
      ),
      findsOneWidget,
    );
    expect(find.text('Update local card'), findsOneWidget);
  });

  testWidgets(
    'client card details shows Refer a Friend for any active loyalty card',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = AppDatabase.memory();
      addTearDown(db.close);

      await DriftAppSettingsRepository(db).saveSelectedMode(AppMode.client);
      // referralEnabled is false here on purpose: it only reflects the
      // business's toggle state at the moment this card was imported, and
      // must not hide the button — the business enforces the toggle live,
      // at redemption time, not the client at display time.
      await DriftWalletRepository(db).saveWalletCard(
        WalletCard(
          walletCardId: 'wallet-card-referral',
          walletId: _testClientWalletId,
          businessId: 'business-1',
          cardId: 'loyalty-1',
          cardType: 'loyalty',
          displayName: 'Coffee Loyalty',
          createdAt: DateTime.utc(2026, 5, 13),
          status: CardStatus.active,
          businessName: 'Coffee Shop',
          entriesTotal: 8,
          entriesRemaining: 5,
          scanValue: 1,
          programType: 'stamps',
          referralEnabled: false,
        ),
      );
      await DriftWalletRepository(db).saveWalletCard(
        WalletCard(
          walletCardId: 'wallet-card-subscription',
          walletId: _testClientWalletId,
          businessId: 'business-2',
          cardId: 'subscription-2',
          cardType: 'subscription',
          displayName: 'Bakery Membership',
          createdAt: DateTime.utc(2026, 5, 13),
          status: CardStatus.active,
          businessName: 'Bakery',
          entriesTotal: 8,
          entriesRemaining: 5,
          scanValue: 1,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            clientWalletIdProvider.overrideWith(
              (ref) async => _testClientWalletId,
            ),
          ],
          child: const LocalLoyaltyApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('My Cards'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Coffee Loyalty'));
      await tester.pumpAndSettle();
      expect(find.text('Refer a Friend'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Bakery Membership'));
      await tester.pumpAndSettle();
      expect(find.text('Refer a Friend'), findsNothing);
    },
  );

  testWidgets('client can update a wallet card locally after check-in', (
    tester,
  ) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);

    await DriftAppSettingsRepository(db).saveSelectedMode(AppMode.client);
    await DriftWalletRepository(db).saveWalletCard(
      WalletCard(
        walletCardId: 'wallet-card-1',
        walletId: _testClientWalletId,
        businessId: 'business-1',
        cardId: 'subscription-1',
        cardType: 'subscription',
        displayName: '10 entries',
        createdAt: DateTime.utc(2026, 5, 13),
        status: CardStatus.active,
        businessName: 'Coffee Shop',
        entriesTotal: 10,
        entriesRemaining: 8,
        scanValue: 1,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clientWalletIdProvider.overrideWith(
            (ref) async => _testClientWalletId,
          ),
        ],
        child: const LocalLoyaltyApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('My Cards'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('10 entries'));
    await tester.pumpAndSettle();
    expect(find.text('Update my card'), findsNothing);

    await tester.tap(find.text('Generate QR Code'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Update local card'));
    await tester.pumpAndSettle();

    expect(find.text('Card Details'), findsOneWidget);
    expect(
      (await DriftWalletRepository(
        db,
      ).getWalletCard('wallet-card-1'))?.entriesRemaining,
      7,
    );
  });

  testWidgets('client can delete a wallet card', (tester) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);

    await DriftAppSettingsRepository(db).saveSelectedMode(AppMode.client);
    await DriftWalletRepository(db).saveWalletCard(
      WalletCard(
        walletCardId: 'wallet-card-1',
        walletId: _testClientWalletId,
        businessId: 'business-1',
        cardId: 'subscription-1',
        cardType: 'subscription',
        displayName: '10 entries',
        createdAt: DateTime.utc(2026, 5, 13),
        status: CardStatus.active,
        businessName: 'Coffee Shop',
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clientWalletIdProvider.overrideWith(
            (ref) async => _testClientWalletId,
          ),
        ],
        child: const LocalLoyaltyApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('My Cards'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('10 entries'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete Card'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(
      await DriftWalletRepository(db).getWalletCard('wallet-card-1'),
      isNull,
    );
  });

  testWidgets(
    'business membership shows expiry warning snackbar when license expires soon',
    (tester) async {
      final db = AppDatabase.memory();
      addTearDown(db.close);
      await _seedBusinessWithCustomer(db);
      await _seedFreeLimitCards(db);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            businessLicenseStatusProvider.overrideWith(
              (ref, businessId) async => const LicenseStatus(
                state: LicenseState.active,
                message: 'License active. 5 days remaining.',
                isLifetime: false,
                daysUntilExpiry: 5,
                validUntil: '2026-06-29T00:00:00Z',
              ),
            ),
          ],
          child: const LocalLoyaltyApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.people));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ana Client'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create Membership'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('License required'), findsNothing);
      expect(find.textContaining('License expires in 5 days'), findsOneWidget);
      expect(
        await DriftCardRepository(db).listSubscriptionCards('business-1'),
        hasLength(11),
      );
    },
  );

  testWidgets(
    'business loyalty card shows tomorrow expiry warning when 1 day remains',
    (tester) async {
      final db = AppDatabase.memory();
      addTearDown(db.close);
      await _seedBusinessWithCustomer(db);
      await _seedFreeLimitCards(db);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            businessLicenseStatusProvider.overrideWith(
              (ref, businessId) async => const LicenseStatus(
                state: LicenseState.active,
                message: 'License expires tomorrow.',
                isLifetime: false,
                daysUntilExpiry: 1,
                validUntil: '2026-06-25T00:00:00Z',
              ),
            ),
          ],
          child: const LocalLoyaltyApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.people));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ana Client'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create Loyalty Card'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('License required'), findsNothing);
      expect(find.textContaining('expires tomorrow'), findsOneWidget);
      expect(
        await DriftCardRepository(db).listLoyaltyCards('business-1'),
        hasLength(1),
      );
    },
  );

  testWidgets(
    'business membership does not show expiry warning when license has 11 days remaining',
    (tester) async {
      final db = AppDatabase.memory();
      addTearDown(db.close);
      await _seedBusinessWithCustomer(db);
      await _seedFreeLimitCards(db);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            businessLicenseStatusProvider.overrideWith(
              (ref, businessId) async => const LicenseStatus(
                state: LicenseState.active,
                message: 'License active. 11 days remaining.',
                isLifetime: false,
                daysUntilExpiry: 11,
                validUntil: '2026-07-05T00:00:00Z',
              ),
            ),
          ],
          child: const LocalLoyaltyApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.people));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ana Client'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create Membership'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('License required'), findsNothing);
      expect(find.textContaining('expires in'), findsNothing);
      expect(find.textContaining('expires tomorrow'), findsNothing);
      expect(
        await DriftCardRepository(db).listSubscriptionCards('business-1'),
        hasLength(11),
      );
    },
  );

  testWidgets(
    'birthday SMS: the bot gets consenting customers and can be turned on from settings',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = AppDatabase.memory();
      addTearDown(db.close);
      await _seedBusinessWithCustomer(db);
      await DriftCustomerRepository(db).saveCustomer(
        CustomerRecord(
          customerId: 'customer-2',
          businessId: 'business-1',
          createdAt: DateTime.utc(2026, 5, 13),
          updatedAt: DateTime.utc(2026, 5, 13),
          displayName: 'Maria',
          phone: '0712345678',
          birthMonth: 3,
          birthDay: 8,
          birthdaySmsConsent: true,
        ),
      );
      final sms = _FakeBirthdaySmsService();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            birthdaySmsServiceProvider.overrideWithValue(sms),
          ],
          child: const LocalLoyaltyApp(),
        ),
      );
      await tester.pumpAndSettle();

      // The dashboard handed the bot the one customer who agreed.
      expect(sms.syncs, isNotEmpty);
      final recipients = sms.syncs.last['customers']! as List;
      expect(recipients, hasLength(1));
      expect((recipients.single as Map)['id'], 'customer-2');
      expect(sms.syncs.last['enabled'], isFalse);

      await tester.tap(find.byIcon(Icons.settings));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Birthday SMS'), 200);
      await tester.tap(find.text('Birthday SMS'));
      await tester.pumpAndSettle();

      expect(find.text('1 customers agreed to a birthday SMS'), findsOneWidget);
      // Tests have no license: the screen says the bot needs one.
      expect(
        find.text('The bot sends messages only with an active license.'),
        findsOneWidget,
      );

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      expect(sms.permission, isTrue);
      final business = await DriftBusinessRepository(
        db,
      ).getBusinessProfile('business-1');
      expect(business?.birthdaySmsEnabled, isTrue);
      expect(find.text('SMS permission'), findsOneWidget);
    },
  );
}

Future<void> _seedBusinessWithCustomer(AppDatabase db) async {
  await DriftAppSettingsRepository(db).saveSelectedMode(AppMode.business);
  await DriftBusinessRepository(db).saveBusinessProfile(
    BusinessProfile(
      businessId: 'business-1',
      displayName: 'Coffee Shop',
      createdAt: DateTime.utc(2026, 5, 13),
    ),
  );
  await DriftCustomerRepository(db).saveCustomer(
    CustomerRecord(
      customerId: 'customer-1',
      businessId: 'business-1',
      createdAt: DateTime.utc(2026, 5, 13),
      updatedAt: DateTime.utc(2026, 5, 13),
      displayName: 'Ana Client',
    ),
  );
}

Future<void> _seedFreeLimitCards(AppDatabase db) async {
  final repository = DriftCardRepository(db);
  for (var index = 0; index < 10; index += 1) {
    await repository.saveSubscriptionCard(
      SubscriptionCard(
        businessId: 'business-1',
        cardId: 'subscription-$index',
        customerId: 'customer-1',
        name: 'Membership $index',
        createdAt: DateTime.utc(2026, 5, 13),
        status: CardStatus.active,
        subscriptionType: SubscriptionType.monthly,
        startsAt: DateTime.utc(2026, 5, 13),
        expiresAt: DateTime.utc(2026, 6, 13),
        validUntil: DateTime.utc(2026, 6, 13),
      ),
    );
  }
}
