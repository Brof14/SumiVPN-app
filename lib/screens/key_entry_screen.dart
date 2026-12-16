import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/sumi_access_key.dart';
import '../services/sumi_controller.dart';
import '../services/sumi_platform.dart';
import '../services/vless_uri_parser.dart';
import '../theme/sumi_colors.dart';
import '../widgets/snowfall_layer.dart';
import '../widgets/sumi_app_bar.dart';
import '../widgets/sumi_logo.dart';

const String sumiVpnBotUrl = 'https://t.me/sumivpnbot';
const String sumiVpnChannelUrl = 'https://t.me/sumivpn';
const String sumiVpnSupportUrl = 'https://t.me/sumisupport';
const String sumiVpnSiteUrl = 'https://sumivpn.co';
const String sumiVpnKeyExample = 'b831381d-6324-4d53-ad4f-8cda48b30811';

/// First-launch screen that asks for the UUID access key.
class KeyEntryScreen extends StatefulWidget {
  const KeyEntryScreen({super.key, required this.controller});

  final SumiController controller;

  @override
  State<KeyEntryScreen> createState() => _KeyEntryScreenState();
}

class _KeyEntryScreenState extends State<KeyEntryScreen>
    with WidgetsBindingObserver {
  final TextEditingController _input = TextEditingController();
  final FocusNode _focus = FocusNode();
  String? _error;
  bool _submitting = false;
  bool _telegramReturnPending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _input.addListener(_onChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _prefillFromClipboard());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final fromTelegram = _telegramReturnPending;
      _telegramReturnPending = false;
      unawaited(_prefillFromClipboard(fromTelegram: fromTelegram));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _input.removeListener(_onChanged);
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (_error != null) setState(() => _error = null);
  }

  Future<void> _prefillFromClipboard({bool fromTelegram = false}) async {
    if (!mounted) return;
    if (SumiAccessKey.isValid(_input.text)) return;
    if (_input.text.trim().isNotEmpty && !fromTelegram) return;
    final key = await _readClipboardKey();
    if (!mounted) return;
    if (key == null) {
      if (fromTelegram) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Скопируйте ключ в боте @sumivpnbot и вернитесь в приложение.',
            ),
          ),
        );
      }
      return;
    }
    _input.text = key;
    _input.selection = TextSelection.collapsed(offset: key.length);
    setState(() => _error = null);
    if (fromTelegram) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ключ из буфера подставлен. Нажмите «Подтвердить».'),
        ),
      );
    }
  }

  Future<void> _loginWithTelegram() async {
    if (_submitting) return;
    _telegramReturnPending = true;
    setState(() => _error = null);
    final opened = await openExternalUrl('$sumiVpnBotUrl?start=android');
    if (opened) return;
    _telegramReturnPending = false;
    try {
      await Clipboard.setData(const ClipboardData(text: sumiVpnBotUrl));
    } catch (_) {
      // Still show the fallback message below.
    }
    if (!mounted) return;
    setState(() {
      _error =
          'Не удалось открыть Telegram. Ссылка на бота скопирована — откройте её вручную.';
    });
  }

  Future<String?> _readClipboardKey() async {
    try {
      final data = await Clipboard.getData('text/plain');
      final raw = data?.text;
      if (raw == null) return null;
      final normalized = SumiAccessKey.normalize(raw);
      return SumiAccessKey.isValid(normalized) ? normalized : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _pasteFromClipboard() async {
    final key = await _readClipboardKey();
    if (!mounted) return;
    if (key == null) {
      setState(() => _error = 'В буфере обмена нет ключа в формате UUID.');
      return;
    }
    _input.text = key;
    _input.selection = TextSelection.collapsed(offset: key.length);
    setState(() => _error = null);
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final key = SumiAccessKey.normalize(_input.text);
    if (!SumiAccessKey.isValid(key)) {
      setState(
        () => _error =
            'Ключ должен быть в формате UUID. Пример: $sumiVpnKeyExample',
      );
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.controller.activateAccessKey(key);
    } on VlessParseException catch (error) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = 'Не удалось сохранить ключ. Попробуйте ещё раз.';
        });
      }
    }
  }

  void _openHelp() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => KeyHelpScreen(
          snowEnabled: widget.controller.snowEnabled,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final valid = SumiAccessKey.isValid(_input.text);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return WinterScaffold(
      snowEnabled: widget.controller.snowEnabled,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + bottomInset),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - 48,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SumiLogo(),
                        const SizedBox(height: 30),
                        const Text(
                          'Введите ключ доступа',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: SumiColors.textPrimary,
                            fontSize: 25,
                            height: 1.15,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Вставьте UUID-ключ из Telegram-бота @sumivpnbot или войдите через Telegram.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: SumiColors.textSecondary,
                            fontSize: 14,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 28),
                        Container(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                          decoration: BoxDecoration(
                            color: SumiColors.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: valid
                                  ? SumiColors.primary.withValues(alpha: 0.7)
                                  : SumiColors.divider,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Ключ доступа',
                                style: TextStyle(
                                  color: SumiColors.textSecondary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              TextField(
                                controller: _input,
                                focusNode: _focus,
                                autocorrect: false,
                                enableSuggestions: false,
                                enableIMEPersonalizedLearning: false,
                                keyboardType: TextInputType.visiblePassword,
                                textInputAction: TextInputAction.done,
                                textCapitalization: TextCapitalization.none,
                                onSubmitted: (_) => unawaited(_submit()),
                                inputFormatters: [
                                  LengthLimitingTextInputFormatter(256),
                                ],
                                style: const TextStyle(
                                  color: SumiColors.textPrimary,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.2,
                                  fontFamily: 'monospace',
                                ),
                                decoration: InputDecoration(
                                  filled: false,
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  contentPadding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                  hintText: sumiVpnKeyExample,
                                  hintStyle: TextStyle(
                                    color: SumiColors.textMuted.withValues(
                                      alpha: 0.85,
                                    ),
                                    fontSize: 14,
                                    fontWeight: FontWeight.w400,
                                    fontFamily: 'monospace',
                                  ),
                                  suffixIcon: valid
                                      ? const Icon(
                                          Icons.check_circle_rounded,
                                          color: SumiColors.primaryGlow,
                                          size: 21,
                                        )
                                      : null,
                                ),
                              ),
                              Row(
                                children: [
                                  TextButton.icon(
                                    onPressed: _pasteFromClipboard,
                                    style: TextButton.styleFrom(
                                      foregroundColor: SumiColors.primaryGlow,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                      ),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    icon: const Icon(
                                      Icons.content_paste_rounded,
                                      size: 17,
                                    ),
                                    label: const Text(
                                      'Вставить из буфера',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        if (_error != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.info_outline_rounded,
                                  color: SumiColors.error,
                                  size: 17,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _error!,
                                    style: const TextStyle(
                                      color: SumiColors.error,
                                      fontSize: 12.5,
                                      height: 1.35,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          height: 54,
                          child: FilledButton(
                            onPressed: _submitting ? null : _submit,
                            style: FilledButton.styleFrom(
                              backgroundColor: SumiColors.primary,
                              disabledBackgroundColor:
                                  SumiColors.primary.withValues(alpha: 0.4),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(17),
                              ),
                            ),
                            child: _submitting
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.4,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text(
                                    'Подтвердить',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            const Expanded(
                              child: Divider(color: SumiColors.divider),
                            ),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              child: const Text(
                                'или',
                                style: TextStyle(
                                  color: SumiColors.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            const Expanded(
                              child: Divider(color: SumiColors.divider),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: FilledButton.icon(
                            onPressed:
                                _submitting ? null : _loginWithTelegram,
                            style: FilledButton.styleFrom(
                              backgroundColor: SumiColors.telegram,
                              disabledBackgroundColor: SumiColors.telegram
                                  .withValues(alpha: 0.4),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(17),
                              ),
                            ),
                            icon: const Icon(Icons.send_rounded, size: 19),
                            label: const Text(
                              'Войти через Telegram',
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Откроется @sumivpnbot. Скопируйте ключ и вернитесь — '
                          'приложение подставит его само.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: SumiColors.textMuted,
                            fontSize: 11.5,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: _openHelp,
                          style: TextButton.styleFrom(
                            foregroundColor: SumiColors.textSecondary,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                          ),
                          icon: const Icon(
                            Icons.help_outline_rounded,
                            size: 18,
                            color: SumiColors.primaryGlow,
                          ),
                          label: const Text(
                            'Не знаете, где взять ключ?',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Full-screen instruction that explains how to get the key in the bot.
class KeyHelpScreen extends StatelessWidget {
  const KeyHelpScreen({super.key, required this.snowEnabled});

  final bool snowEnabled;

  Future<void> _openBot(BuildContext context) async {
    final opened = await openExternalUrl(sumiVpnBotUrl);
    if (opened) return;
    await Clipboard.setData(const ClipboardData(text: sumiVpnBotUrl));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Ссылка на бота скопирована.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return WinterScaffold(
      snowEnabled: snowEnabled,
      appBar: sumiAppBar(context, 'Где взять ключ?'),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 10, 22, 28),
          children: [
            const Text(
              'Ключ доступа бесплатно выдаёт Telegram-бот SumiVPN. Это UUID из букв, цифр и дефисов.',
              style: TextStyle(
                color: SumiColors.textSecondary,
                fontSize: 14,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 18),
            const _InstructionStep(
              number: '1',
              title: 'Откройте Telegram-бот @sumivpnbot',
              text: 'Нажмите «Открыть бота» ниже или найдите @sumivpnbot в Telegram.',
            ),
            const _InstructionStep(
              number: '2',
              title: 'Получите свой ключ',
              text: 'Бот покажет ключ доступа. Скопируйте его целиком — это и есть ключ для входа в приложение.',
            ),
            const _InstructionStep(
              number: '3',
              title: 'Вернитесь в это приложение',
              text: 'Вставьте скопированный ключ в поле на первом экране и нажмите «Подтвердить».',
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: SumiColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: SumiColors.divider),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Ключ выглядит так:',
                    style: TextStyle(
                      color: SumiColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  SizedBox(height: 6),
                  SelectableText(
                    sumiVpnKeyExample,
                    style: TextStyle(
                      color: SumiColors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 52,
              child: FilledButton.icon(
                onPressed: () => unawaited(_openBot(context)),
                style: FilledButton.styleFrom(
                  backgroundColor: SumiColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: const Icon(Icons.send_rounded, size: 19),
                label: const Text(
                  'Открыть @sumivpnbot',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 50,
              child: OutlinedButton(
                onPressed: () async {
                  await Clipboard.setData(
                    const ClipboardData(text: sumiVpnBotUrl),
                  );
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Ссылка https://t.me/sumivpnbot скопирована.'),
                    ),
                  );
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: SumiColors.textPrimary,
                  side: const BorderSide(color: SumiColors.divider),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Text('Скопировать ссылку на бота'),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Если ключ не принимается или подписка закончилась, напишите в поддержку @sumisupport в Telegram.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: SumiColors.textMuted,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InstructionStep extends StatelessWidget {
  const _InstructionStep({
    required this.number,
    required this.title,
    required this.text,
  });

  final String number;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                colors: [SumiColors.primary, SumiColors.primaryDeep],
              ),
            ),
            child: Text(
              number,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: SumiColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  text,
                  style: const TextStyle(
                    color: SumiColors.textSecondary,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
