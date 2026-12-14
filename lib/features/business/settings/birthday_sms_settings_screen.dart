import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers/birthday_sms_providers.dart';
import '../../../app/providers/business_profile_providers.dart';
import '../../../app/providers/license_providers.dart';
import '../../../core/constants/route_names.dart';
import '../../../domain/entities/business_profile.dart';
import '../../../domain/services/birthday_sms.dart';
import 'package:fidelio/app/localization/app_language.dart';

/// Settings of the birthday SMS bot: on/off, the SMS permission, Xiaomi
/// "Autostart", the sending hour and the message text.
class BirthdaySmsSettingsScreen extends ConsumerStatefulWidget {
  const BirthdaySmsSettingsScreen({super.key});

  @override
  ConsumerState<BirthdaySmsSettingsScreen> createState() =>
      _BirthdaySmsSettingsScreenState();
}

class _BirthdaySmsSettingsScreenState
    extends ConsumerState<BirthdaySmsSettingsScreen>
    with WidgetsBindingObserver {
  final _messageController = TextEditingController();
  bool _messageLoaded = false;
  bool? _hasPermission;
  String? _autostart;

  static const _hours = [8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _messageController.addListener(() => setState(() {}));
    _refreshPhoneState();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _messageController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from the system settings (permission, Autostart).
    if (state == AppLifecycleState.resumed) {
      _refreshPhoneState();
    }
  }

  Future<void> _refreshPhoneState() async {
    final service = ref.read(birthdaySmsServiceProvider);
    final permission = await service.hasSmsPermission();
    final autostart = await service.autostartState();
    if (!mounted) {
      return;
    }
    setState(() {
      _hasPermission = permission;
      _autostart = autostart;
    });
  }

  @override
  Widget build(BuildContext context) {
    final business = ref.watch(businessProfileControllerProvider).valueOrNull;
    if (business == null) {
      return Scaffold(
        appBar: AppBar(title: Text(_title)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (!_messageLoaded) {
      _messageController.text =
          business.birthdaySmsMessage ?? defaultBirthdaySmsMessage();
      _messageLoaded = true;
    }
    final license = ref
        .watch(businessLicenseStatusProvider(business.businessId))
        .valueOrNull;
    final licenseActive = license?.isActive ?? false;
    final config = ref.watch(birthdaySmsConfigProvider).valueOrNull;
    final recipients = (config?['customers'] as List?)?.length ?? 0;

    return Scaffold(
      appBar: AppBar(title: Text(_title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              tr(
                'În ziua lor de naștere, clienții primesc automat un SMS de pe '
                    'cartela acestui telefon. Primesc doar clienții cu număr de '
                    'telefon și cu „Acceptă SMS de ziua lui” bifat.',
                'On their birthday, customers automatically get an SMS from '
                    "this phone's SIM. Only customers with a phone number and "
                    '"Agrees to a birthday SMS" ticked get it.',
              ),
            ),
            const SizedBox(height: 12),
            if (license != null && !licenseActive) ...[
              Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: Text(
                    tr(
                      'Botul trimite SMS-uri doar cu licență activă.',
                      'The bot sends messages only with an active license.',
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(RouteNames.businessLicense),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Card(
              child: SwitchListTile(
                secondary: const Icon(Icons.cake_outlined),
                title: Text(
                  tr(
                    'Trimite automat SMS de ziua clientului',
                    'Send birthday SMS automatically',
                  ),
                ),
                subtitle: Text(
                  tr(
                    '$recipients clienți acceptă SMS de ziua lor',
                    '$recipients customers agreed to a birthday SMS',
                  ),
                ),
                value: business.birthdaySmsEnabled,
                onChanged: (enabled) => _setEnabled(enabled),
              ),
            ),
            if (business.birthdaySmsEnabled) ...[
              const SizedBox(height: 12),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(
                        _hasPermission == true
                            ? Icons.check_circle
                            : Icons.error_outline,
                        color: _hasPermission == true
                            ? Colors.green
                            : Theme.of(context).colorScheme.error,
                      ),
                      title: Text(tr('Permisiune SMS', 'SMS permission')),
                      subtitle: Text(
                        _hasPermission == true
                            ? tr('Acordată', 'Granted')
                            : tr(
                                'Lipsește — fără ea nu pleacă niciun SMS.',
                                'Missing — no SMS can be sent without it.',
                              ),
                      ),
                      trailing: _hasPermission == true
                          ? null
                          : TextButton(
                              onPressed: _requestPermission,
                              child: Text(tr('Acordă', 'Grant')),
                            ),
                    ),
                    if (_autostart != null && _autostart != 'notApplicable')
                      ListTile(
                        leading: Icon(
                          _autostart == 'allowed'
                              ? Icons.check_circle
                              : Icons.error_outline,
                          color: _autostart == 'allowed'
                              ? Colors.green
                              : Theme.of(context).colorScheme.error,
                        ),
                        title: Text(
                          tr('Pornire automată (Xiaomi)', 'Autostart (Xiaomi)'),
                        ),
                        subtitle: Text(
                          _autostart == 'allowed'
                              ? tr('Permisă', 'Allowed')
                              : tr(
                                  'Permite-o, altfel SMS-urile nu pleacă cu '
                                      'aplicația închisă.',
                                  'Allow it, otherwise no SMS is sent while '
                                      'the app is closed.',
                                ),
                        ),
                        trailing: _autostart == 'allowed'
                            ? null
                            : TextButton(
                                onPressed: () => ref
                                    .read(birthdaySmsServiceProvider)
                                    .openAutostartSettings(),
                                child: Text(tr('Deschide', 'Open')),
                              ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.schedule),
                title: Text(tr('Ora de trimitere', 'Sending time')),
                trailing: DropdownButton<int>(
                  value: _hours.contains(business.birthdaySmsHour)
                      ? business.birthdaySmsHour
                      : BusinessProfile.defaultBirthdaySmsHour,
                  items: _hours
                      .map(
                        (hour) => DropdownMenuItem(
                          value: hour,
                          child: Text('${hour.toString().padLeft(2, '0')}:00'),
                        ),
                      )
                      .toList(),
                  onChanged: (hour) => ref
                      .read(businessProfileControllerProvider.notifier)
                      .setBirthdaySmsSettings(hour: hour),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Textul mesajului', 'Message text'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _messageController,
                      minLines: 2,
                      maxLines: 5,
                      decoration: InputDecoration(
                        border: const OutlineInputBorder(),
                        helperText: tr(
                          '{nume} = numele clientului, {afacere} = numele afacerii',
                          '{name} = customer name, {business} = business name',
                        ),
                        helperMaxLines: 2,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      tr('Exemplu', 'Example'),
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    Text(_preview(business)),
                    const SizedBox(height: 4),
                    Text(
                      _partsLabel(business),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton(
                          onPressed: _saveMessage,
                          child: Text(tr('Salvează textul', 'Save text')),
                        ),
                        OutlinedButton(
                          onPressed: _resetMessage,
                          child: Text(tr('Text implicit', 'Default text')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String get _title => tr('SMS de ziua clientului', 'Birthday SMS');

  String _preview(BusinessProfile business) {
    return renderBirthdaySms(
      template: _messageController.text,
      customerName: 'Ana',
      businessName: business.displayName,
    );
  }

  String _partsLabel(BusinessProfile business) {
    final preview = _preview(business);
    final parts = smsPartCount(preview);
    final length = preview.runes.length;
    return tr(
      '$length caractere · $parts SMS per client',
      '$length characters · $parts SMS per customer',
    );
  }

  Future<void> _setEnabled(bool enabled) async {
    if (enabled && _hasPermission != true) {
      final granted = await ref
          .read(birthdaySmsServiceProvider)
          .requestSmsPermission();
      if (!mounted) {
        return;
      }
      setState(() => _hasPermission = granted);
      if (!granted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'Fără permisiunea SMS botul nu poate trimite mesaje.',
                'Without the SMS permission the bot cannot send messages.',
              ),
            ),
          ),
        );
        return;
      }
    }
    await ref
        .read(businessProfileControllerProvider.notifier)
        .setBirthdaySmsSettings(enabled: enabled);
  }

  Future<void> _requestPermission() async {
    final granted = await ref
        .read(birthdaySmsServiceProvider)
        .requestSmsPermission();
    if (mounted) {
      setState(() => _hasPermission = granted);
    }
  }

  Future<void> _saveMessage() async {
    final text = _messageController.text.trim();
    // Saving the default text keeps following the app language.
    final isDefault = text == defaultBirthdaySmsMessage();
    await ref
        .read(businessProfileControllerProvider.notifier)
        .setBirthdaySmsSettings(message: isDefault ? '' : text);
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(tr('Textul a fost salvat.', 'Text saved.'))),
    );
  }

  Future<void> _resetMessage() async {
    _messageController.text = defaultBirthdaySmsMessage();
    await ref
        .read(businessProfileControllerProvider.notifier)
        .setBirthdaySmsSettings(message: '');
  }
}
