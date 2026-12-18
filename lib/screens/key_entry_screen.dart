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
const String sumiVpnKeyExample =
    'https://sumibot.surf/sub/7tbgGnYK';

/// First-launch screen for importing an HTTPS subscription URL.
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
  bool _obscure = false;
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
    if (_isAcceptedInput(_input.text)) return;
    if (_input.text.trim().isNotEmpty && !fromTelegram) return;
    final key = await _readClipboardKey();
    if (!mounted) return;
    if (key == null) {
      if (fromTelegram) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Скопируйте ссылку подписки или ключ в боте @sumivpnbot и вернитесь в приложение.',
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
          content: Text(
            'Данные из буфера подставлены. Нажмите «Продолжить».',
          ),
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

  Future<void> _openLink(String url, String label) async {
    final opened = await openExternalUrl(url);
    if (opened) return;
    try {
      await Clipboard.setData(ClipboardData(text: url));
    } catch (_) {
      // Ignore clipboard failures.
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Ссылка «$label» скопирована.')),
    );
  }

  bool _isSubscriptionUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    return uri != null &&
        uri.scheme.toLowerCase() == 'https' &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty;
  }

  String? _accessKeyOf(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty || trimmed.contains('://')) return null;
    final key = SumiAccessKey.normalize(trimmed);
    if (key.contains('://') || !SumiAccessKey.isValid(key)) return null;
    return key;
  }

  bool _isAcceptedInput(String value) =>
      _isSubscriptionUrl(value) || _accessKeyOf(value) != null;

  Future<String?> _readClipboardKey() async {
    try {
      final data = await Clipboard.getData('text/plain');
      final raw = data?.text;
      if (raw == null) return null;
      final value = raw.trim();
      if (_isSubscriptionUrl(value)) return value;
      return _accessKeyOf(value);
    } catch (_) {
      return null;
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final value = _input.text.trim();
    final isUrl = _isSubscriptionUrl(value);
    final key = isUrl ? null : _accessKeyOf(value);
    if (!isUrl && key == null) {
      setState(
        () => _error =
            'Вставьте ссылку подписки или ключ доступа. Например: $sumiVpnKeyExample',
      );
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      if (isUrl) {
        final imported = await widget.controller.importText(value);
        if (imported == 0 && mounted) {
          setState(() {
            _submitting = false;
            _error = 'В подписке не найдено ни одного поддерживаемого сервера.';
          });
        }
      } else {
        await widget.controller.activateAccessKey(key!);
      }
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
          _error = 'Не удалось импортировать подписку. Попробуйте ещё раз.';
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
    final valid = _isAcceptedInput(_input.text);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return WinterScaffold(
      snowEnabled: widget.controller.snowEnabled,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final scale =
                (constraints.maxWidth / 576).clamp(0.62, 1.15).toDouble();
            double s(double value) => value * scale;
            final linkStyle = TextStyle(
              color: SumiColors.primaryGlow,
              fontSize: s(17.5),
              height: 1.4,
              fontWeight: FontWeight.w500,
            );
            final bodyStyle = TextStyle(
              color: SumiColors.textSecondary,
              fontSize: s(17.5),
              height: 1.4,
            );
            return Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(horizontal: s(24)),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight - bottomInset,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.start,
                        children: [
                          SizedBox(
                            height:
                                (constraints.maxHeight * 0.11).clamp(44, 150),
                          ),
                          SumiLogo(
                            width: s(330),
                            showVpn: true,
                          ),
                          SizedBox(height: s(38)),
                          Text(
                            'Добавление подписки',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: SumiColors.textPrimary,
                              fontSize: s(33),
                              height: 1.12,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                            ),
                          ),
                          SizedBox(height: s(14)),
                          Text(
                            'Вставьте ссылку подписки или ключ\nSumiVPN для загрузки серверов',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: SumiColors.textSecondary,
                              fontSize: s(21),
                              height: 1.35,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                          SizedBox(height: s(40)),
                          Container(
                            height: s(78),
                            padding: EdgeInsets.only(
                              left: s(24),
                              right: s(8),
                            ),
                            decoration: BoxDecoration(
                              color: SumiColors.surface,
                              borderRadius: BorderRadius.circular(s(22)),
                              border: Border.all(
                                color: valid
                                    ? SumiColors.primary.withValues(alpha: 0.7)
                                    : Colors.white.withValues(alpha: 0.04),
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _input,
                                    focusNode: _focus,
                                    obscureText: _obscure,
                                    obscuringCharacter: '•',
                                    autocorrect: false,
                                    enableSuggestions: false,
                                    enableIMEPersonalizedLearning: false,
                                    keyboardType: TextInputType.visiblePassword,
                                    textInputAction: TextInputAction.done,
                                    textCapitalization:
                                        TextCapitalization.none,
                                    onSubmitted: (_) => unawaited(_submit()),
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(2048),
                                    ],
                                    style: TextStyle(
                                      color: SumiColors.textPrimary,
                                      fontSize: s(19),
                                      fontWeight: FontWeight.w500,
                                      letterSpacing: s(0.3),
                                    ),
                                    decoration: InputDecoration(
                                      filled: false,
                                      isDense: true,
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      contentPadding: EdgeInsets.zero,
                                      hintText: 'https://…/sub/…',
                                      hintStyle: TextStyle(
                                        color: SumiColors.textSecondary
                                            .withValues(alpha: 0.9),
                                        fontSize: s(19),
                                        fontWeight: FontWeight.w400,
                                      ),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip:
                                      _obscure ? 'Показать ссылку' : 'Скрыть ссылку',
                                  onPressed: () =>
                                      setState(() => _obscure = !_obscure),
                                  icon: Icon(
                                    _obscure
                                        ? Icons.visibility_rounded
                                        : Icons.visibility_off_rounded,
                                    color: SumiColors.textPrimary,
                                    size: s(27),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_error != null)
                            Padding(
                              padding: EdgeInsets.only(top: s(12)),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.info_outline_rounded,
                                    color: SumiColors.error,
                                    size: s(18),
                                  ),
                                  SizedBox(width: s(8)),
                                  Expanded(
                                    child: Text(
                                      _error!,
                                      style: TextStyle(
                                        color: SumiColors.error,
                                        fontSize: s(14),
                                        height: 1.35,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          SizedBox(height: s(28)),
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'Подтверждая вход, вы соглашаетесь с нашей ',
                                style: bodyStyle,
                              ),
                              GestureDetector(
                                onTap: () => unawaited(
                                  _openLink(
                                    '$sumiVpnSiteUrl/privacy',
                                    'политикой конфиденциальности',
                                  ),
                                ),
                                child: Text(
                                  'политикой конфиденциальности',
                                  style: linkStyle,
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: s(18)),
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'Ссылку подписки можно получить на нашем сайте ',
                                style: bodyStyle,
                              ),
                              GestureDetector(
                                onTap: () => unawaited(
                                  _openLink(sumiVpnSiteUrl, 'sumivpn.co'),
                                ),
                                child: Text('sumivpn.co', style: linkStyle),
                              ),
                            ],
                          ),
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text('или в телеграм-боте ', style: bodyStyle),
                              GestureDetector(
                                onTap: () => unawaited(
                                  _openLink(sumiVpnBotUrl, '@sumivpnbot'),
                                ),
                                child: Text('@sumivpnbot', style: linkStyle),
                              ),
                            ],
                          ),
                          SizedBox(height: s(26)),
                          GestureDetector(
                            onTap: _openHelp,
                            behavior: HitTestBehavior.opaque,
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                vertical: s(6),
                                horizontal: s(12),
                              ),
                              child: Text(
                                'Нужна помощь?',
                                style: TextStyle(
                                  color: SumiColors.textPrimary,
                                  fontSize: s(20),
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                          SizedBox(height: s(40)),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    s(22),
                    s(10),
                    s(22),
                    s(14) + bottomInset,
                  ),
                  child: Column(
                    children: [
                      SizedBox(
                        width: double.infinity,
                        height: s(66),
                        child: FilledButton(
                          onPressed: _submitting ? null : _submit,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF6A25F0),
                            disabledBackgroundColor:
                                const Color(0xFF6A25F0).withValues(alpha: 0.45),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(s(20)),
                            ),
                          ),
                          child: _submitting
                              ? SizedBox(
                                  width: s(22),
                                  height: s(22),
                                  child: const CircularProgressIndicator(
                                    strokeWidth: 2.4,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  'Продолжить',
                                  style: TextStyle(
                                    fontSize: s(20),
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                        ),
                      ),
                      SizedBox(height: s(10)),
                      SizedBox(
                        width: double.infinity,
                        height: s(62),
                        child: FilledButton(
                          onPressed: _submitting ? null : _loginWithTelegram,
                          style: FilledButton.styleFrom(
                            backgroundColor: SumiColors.surface,
                            disabledBackgroundColor:
                                SumiColors.surface.withValues(alpha: 0.5),
                            foregroundColor: SumiColors.textPrimary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(s(20)),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Transform.rotate(
                                angle: -0.25,
                                child: Icon(
                                  Icons.send_rounded,
                                  size: s(20),
                                  color: SumiColors.textPrimary,
                                ),
                              ),
                              SizedBox(width: s(10)),
                              Text(
                                'Получить ссылку в Telegram',
                                style: TextStyle(
                                  fontSize: s(19),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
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
      appBar: sumiAppBar(context, 'Где взять ссылку подписки?'),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 10, 22, 28),
          children: [
            const Text(
              'Ссылку подписки SumiVPN можно получить в Telegram-боте. Вставьте её целиком — приложение само загрузит серверы и параметры подписки.',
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
              title: 'Получите ссылку подписки',
              text: 'Скопируйте выданную ботом HTTPS-ссылку подписки целиком.',
            ),
            const _InstructionStep(
              number: '3',
              title: 'Вернитесь в это приложение',
              text: 'Вставьте ссылку в поле на первом экране и нажмите «Продолжить».',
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
              'Если ссылка не открывается или подписка закончилась, напишите в поддержку @sumisupport в Telegram.',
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
