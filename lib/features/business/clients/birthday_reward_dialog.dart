import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/business_customers_providers.dart';
import '../../../app/providers/business_profile_providers.dart';
import '../../../app/providers/business_subscriptions_providers.dart';
import '../../../domain/entities/customer_record.dart';
import '../../../domain/entities/loyalty_card.dart';
import '../../../domain/value_objects/card_status.dart';
import 'birthday_reward_card_screen.dart';
import 'package:fidelio/app/localization/app_language.dart';

/// Shows the "grant a birthday reward?" prompt for [customer]'s [birthday]
/// (today, or a few days ago). Handles the whole flow: Yes/No choice,
/// picking a loyalty card when the customer has more than one, granting the
/// bonus entry, and opening the shareable birthday card. Always marks the
/// customer as prompted for that birthday, regardless of the outcome.
Future<void> showBirthdayRewardDialog(
  BuildContext context, {
  required CustomerRecord customer,
  required DateTime birthday,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) =>
        _BirthdayRewardDialog(customer: customer, birthday: birthday),
  );
}

class _BirthdayRewardDialog extends ConsumerStatefulWidget {
  const _BirthdayRewardDialog({required this.customer, required this.birthday});

  final CustomerRecord customer;
  final DateTime birthday;

  @override
  ConsumerState<_BirthdayRewardDialog> createState() =>
      _BirthdayRewardDialogState();
}

class _BirthdayRewardDialogState extends ConsumerState<_BirthdayRewardDialog> {
  bool _isProcessing = false;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(t('Birthday Reward')),
      content: Text(_question()),
      actions: [
        TextButton(
          onPressed: _isProcessing ? null : _decline,
          child: Text(t('No')),
        ),
        FilledButton(
          onPressed: _isProcessing ? null : _accept,
          child: Text(_isProcessing ? t('Working...') : t('Yes')),
        ),
      ],
    );
  }

  String _question() {
    final name = widget.customer.displayName;
    final birthday = widget.birthday;
    final now = ref.read(birthdayClockProvider)();
    final isToday =
        birthday.year == now.year &&
        birthday.month == now.month &&
        birthday.day == now.day;
    if (isToday) {
      return tr(
        'Acorzi un cadou de ziua lui $name?',
        'Do you want to grant a reward for $name\'s birthday?',
      );
    }
    final month = _monthName(birthday.month);
    return tr(
      '$name a avut ziua pe ${birthday.day} $month. Acorzi un cadou?',
      '$name\'s birthday was on $month ${birthday.day}. '
          'Do you want to grant a birthday reward?',
    );
  }

  Future<void> _decline() async {
    await _markPrompted();
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _accept() async {
    setState(() => _isProcessing = true);

    final business = await ref.read(businessProfileControllerProvider.future);
    if (business == null || !mounted) {
      await _markPrompted();
      if (mounted) {
        Navigator.of(context).pop();
      }
      return;
    }

    final allCards = await ref.read(
      customerLoyaltyCardsProvider(widget.customer.customerId).future,
    );
    final eligibleCards = allCards
        .where(
          (card) =>
              card.businessId == business.businessId &&
              card.status == CardStatus.active &&
              !card.isCompleted,
        )
        .toList();

    if (!mounted) {
      return;
    }

    if (eligibleCards.isEmpty) {
      await _markPrompted();
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              '${widget.customer.displayName} nu are niciun card de fidelitate activ pentru cadou.',
              '${widget.customer.displayName} has no active loyalty card to reward.',
            ),
          ),
        ),
      );
      return;
    }

    LoyaltyCard? target = eligibleCards.first;
    if (eligibleCards.length > 1) {
      target = await _pickCard(eligibleCards);
      if (target == null) {
        setState(() => _isProcessing = false);
        return;
      }
    }

    try {
      await ref
          .read(businessSubscriptionActionsProvider)
          .grantBonusEntry(target.cardId);
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _isProcessing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Cadoul nu a putut fi acordat: $error',
              'Could not grant the reward: $error',
            ),
          ),
        ),
      );
      return;
    }

    await _markPrompted();
    if (!mounted) {
      return;
    }
    Navigator.of(context).pop();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => BirthdayRewardCardScreen(
          customerName: widget.customer.displayName,
          businessName: business.displayName,
        ),
      ),
    );
  }

  Future<LoyaltyCard?> _pickCard(List<LoyaltyCard> cards) {
    return showDialog<LoyaltyCard>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(t('Which card gets the reward?')),
        children: cards
            .map(
              (card) => SimpleDialogOption(
                onPressed: () => Navigator.of(context).pop(card),
                child: Text(card.name),
              ),
            )
            .toList(),
      ),
    );
  }

  Future<void> _markPrompted() {
    return ref
        .read(businessCustomersControllerProvider.notifier)
        .markBirthdayPrompted(
          widget.customer.customerId,
          birthdayYear: widget.birthday.year,
        );
  }
}

String _monthName(int month) {
  final months = [
    t('January'),
    t('February'),
    t('March'),
    t('April'),
    t('May'),
    t('June'),
    t('July'),
    t('August'),
    t('September'),
    t('October'),
    t('November'),
    t('December'),
  ];
  return months[month - 1];
}
