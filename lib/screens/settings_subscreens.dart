import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_version.dart';
import '../services/sumi_controller.dart';
import '../services/sumi_platform.dart';
import '../theme/sumi_colors.dart';
import '../widgets/snowfall_layer.dart';
import '../widgets/sumi_app_bar.dart';
import 'key_entry_screen.dart';

class SplitTunnelScreen extends StatefulWidget {
  const SplitTunnelScreen({super.key, required this.controller});

  final SumiController controller;

  @override
  State<SplitTunnelScreen> createState() => _SplitTunnelScreenState();
}

class _SplitTunnelScreenState extends State<SplitTunnelScreen> {
  final TextEditingController _search = TextEditingController();
  List<SumiInstalledApp> _apps = const [];
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _search.addListener(_onSearchChanged);
    unawaited(_loadApps());
  }

  void _onSearchChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadApps() async {
    final apps = await loadInstalledApps();
    if (!mounted) return;
    setState(() {
      _apps = apps;
      _loading = false;
      _failed = apps.isEmpty;
    });
  }

  @override
  void dispose() {
    _search.removeListener(_onSearchChanged);
    _search.dispose();
    super.dispose();
  }

  void _togglePackage(String packageName, bool selected) {
    final next = List<String>.from(widget.controller.splitTunnelPackages);
    if (selected) {
      if (!next.contains(packageName)) next.add(packageName);
    } else {
      next.remove(packageName);
    }
    unawaited(widget.controller.setSplitTunnelPackages(next));
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final query = _search.text.trim().toLowerCase();
        final filtered = query.isEmpty
            ? _apps
            : _apps
                .where(
                  (app) =>
                      app.label.toLowerCase().contains(query) ||
                      app.packageName.toLowerCase().contains(query),
                )
                .toList();
        final visible = filtered.take(300).toList();
        final selected = controller.splitTunnelPackages.toSet();
        return WinterScaffold(
          snowEnabled: controller.snowEnabled,
          appBar: sumiAppBar(context, 'Сплит-туннелирование'),
          body: SafeArea(
            top: false,
            bottom: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 30),
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
                  decoration: BoxDecoration(
                    color: SumiColors.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: SumiColors.divider),
                  ),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Сплит-туннелирование',
                              style: TextStyle(
                                color: SumiColors.textPrimary,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'Выбранные приложения пойдут в обход VPN. '
                              'Изменения применятся при следующем подключении.',
                              style: TextStyle(
                                color: SumiColors.textSecondary,
                                fontSize: 12.5,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: controller.splitTunnelEnabled,
                        onChanged: (value) => unawaited(
                          controller.setSplitTunnelEnabled(value),
                        ),
                        activeThumbColor: Colors.white,
                        activeTrackColor: SumiColors.primary,
                        inactiveThumbColor: SumiColors.ice,
                        inactiveTrackColor: SumiColors.track,
                      ),
                    ],
                  ),
                ),
                if (controller.splitTunnelEnabled) ...[
                  const SizedBox(height: 16),
                  TextField(
                    controller: _search,
                    autocorrect: false,
                    style: const TextStyle(
                      color: SumiColors.textPrimary,
                      fontSize: 14,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Поиск приложения',
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        color: SumiColors.textSecondary,
                        size: 20,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      hintStyle: const TextStyle(
                        color: SumiColors.textMuted,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: SumiColors.primary,
                          strokeWidth: 2.4,
                        ),
                      ),
                    )
                  else if (_failed)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        'Не удалось получить список приложений на этом устройстве.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: SumiColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    )
                  else ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8, left: 2),
                      child: Text(
                        'Исключено приложений: ${selected.length}',
                        style: const TextStyle(
                          color: SumiColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    for (final app in visible)
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        decoration: BoxDecoration(
                          color: SumiColors.surface,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: CheckboxListTile(
                          value: selected.contains(app.packageName),
                          onChanged: (value) =>
                              _togglePackage(app.packageName, value ?? false),
                          activeColor: SumiColors.primary,
                          checkColor: Colors.white,
                          dense: true,
                          controlAffinity: ListTileControlAffinity.trailing,
                          title: Text(
                            app.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: SumiColors.textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          subtitle: Text(
                            app.packageName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: SumiColors.textMuted,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ),
                  ],
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class AdvancedSettingsScreen extends StatelessWidget {
  const AdvancedSettingsScreen({super.key, required this.controller});

  final SumiController controller;

  Future<void> _refreshServers(BuildContext context) async {
    if (controller.busy) return;
    if (controller.connected) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Отключите VPN, чтобы обновить серверы.'),
        ),
      );
      return;
    }
    final subscription = controller.selectedSubscription;
    final ok = subscription == null
        ? false
        : await controller.refreshSubscription(subscription.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Серверы и срок подписки обновлены.'
              : controller.keySyncError ?? 'Не удалось обновить серверы.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return WinterScaffold(
          snowEnabled: controller.snowEnabled,
          appBar: sumiAppBar(context, 'Расширенные настройки'),
          body: SafeArea(
            top: false,
            bottom: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 30),
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
                  decoration: BoxDecoration(
                    color: SumiColors.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: SumiColors.divider),
                  ),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Блокировать интернет без VPN',
                              style: TextStyle(
                                color: SumiColors.textPrimary,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'Kill Switch: трафик не уйдёт в открытую сеть при '
                              'обрыве VPN. Применится при следующем подключении.',
                              style: TextStyle(
                                color: SumiColors.textSecondary,
                                fontSize: 12.5,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: controller.killSwitch,
                        onChanged: (value) =>
                            unawaited(controller.setKillSwitch(value)),
                        activeThumbColor: Colors.white,
                        activeTrackColor: SumiColors.primary,
                        inactiveThumbColor: SumiColors.ice,
                        inactiveTrackColor: SumiColors.track,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Material(
                  color: SumiColors.surface,
                  borderRadius: BorderRadius.circular(18),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => unawaited(_refreshServers(context)),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Обновить подписку',
                                  style: TextStyle(
                                    color: SumiColors.textPrimary,
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                SizedBox(height: 3),
                                Text(
                                  'Загрузить актуальный список серверов и параметры подписки.',
                                  style: TextStyle(
                                    color: SumiColors.textSecondary,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (controller.syncingKey)
                            const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: SumiColors.primary,
                              ),
                            )
                          else
                            const Icon(
                              Icons.refresh_rounded,
                              color: SumiColors.primaryGlow,
                              size: 22,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: SumiColors.surface,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'О приложении',
                        style: TextStyle(
                          color: SumiColors.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        controller.coreVersion.isEmpty
                            ? 'Ядро sing-box · версия $appVersionLabel'
                            : 'Ядро sing-box ${controller.coreVersion} · версия $appVersionLabel',
                        style: const TextStyle(
                          color: SumiColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'SumiVPN распространяется по GNU GPL-3.0. Ключи хранятся '
                        'на устройстве в защищённом хранилище Android.',
                        style: TextStyle(
                          color: SumiColors.textMuted,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class DeviceSettingsScreen extends StatelessWidget {
  const DeviceSettingsScreen({super.key, required this.controller});

  final SumiController controller;

  Future<void> _open(
    BuildContext context,
    Future<bool> Function() action,
    String fallbackMessage,
  ) async {
    final opened = await action();
    if (opened || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(fallbackMessage)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return WinterScaffold(
          snowEnabled: controller.snowEnabled,
          appBar: sumiAppBar(context, 'Настройки устройства'),
          body: SafeArea(
            top: false,
            bottom: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 30),
              children: [
                const Text(
                  'Системные параметры VPN и приложения открываются в настройках Android.',
                  style: TextStyle(
                    color: SumiColors.textSecondary,
                    fontSize: 13.5,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 14),
                _DeviceTile(
                  icon: Icons.vpn_lock_rounded,
                  title: 'Настройки VPN Android',
                  subtitle: 'Always-on VPN, системный статус подключения',
                  onTap: () => unawaited(
                    _open(
                      context,
                      openVpnSettings,
                      'Не удалось открыть настройки VPN на этом устройстве.',
                    ),
                  ),
                ),
                _DeviceTile(
                  icon: Icons.apps_rounded,
                  title: 'Настройки приложения',
                  subtitle: 'Разрешения, батарея, хранилище',
                  onTap: () => unawaited(
                    _open(
                      context,
                      openAppSettings,
                      'Не удалось открыть настройки приложения.',
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    color: SumiColors.surface,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Text(
                    'Если VPN отключается в фоне, откройте настройки приложения '
                    'и разрешите работу без ограничений в разделе «Батарея».',
                    style: TextStyle(
                      color: SumiColors.textSecondary,
                      fontSize: 12.5,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: SumiColors.surface,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(15, 13, 10, 13),
            child: Row(
              children: [
                Icon(icon, color: SumiColors.primaryGlow, size: 22),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: SumiColors.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: SumiColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: SumiColors.textSecondary,
                  size: 24,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key, required this.controller});

  final SumiController controller;

  Future<void> _openLink(BuildContext context, String url) async {
    final opened = await openExternalUrl(url);
    if (opened) return;
    await Clipboard.setData(ClipboardData(text: url));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Ссылка скопирована.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return WinterScaffold(
          snowEnabled: controller.snowEnabled,
          appBar: sumiAppBar(context, 'Нужна помощь?'),
          body: SafeArea(
            top: false,
            bottom: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 30),
              children: [
                const Text(
                  'Ссылку подписки и подключение помогает настроить поддержка '
                  'SumiVPN в Telegram.',
                  style: TextStyle(
                    color: SumiColors.textSecondary,
                    fontSize: 14,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 52,
                  child: FilledButton.icon(
                    onPressed: () =>
                        unawaited(_openLink(context, sumiVpnBotUrl)),
                    style: FilledButton.styleFrom(
                      backgroundColor: SumiColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    icon: const Icon(Icons.send_rounded, size: 18),
                    label: const Text(
                      'Открыть Telegram-бот @sumivpnbot',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 50,
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        unawaited(_openLink(context, sumiVpnSupportUrl)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: SumiColors.textPrimary,
                      side: const BorderSide(color: SumiColors.divider),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    icon: const Icon(
                      Icons.support_agent_rounded,
                      size: 19,
                      color: SumiColors.primaryGlow,
                    ),
                    label: const Text('Написать в поддержку @sumisupport'),
                  ),
                ),
                const SizedBox(height: 20),
                const _FaqCard(
                  question: 'Где взять ссылку подписки?',
                  answer: 'Откройте Telegram-бот @sumivpnbot, получите ссылку '
                      'подписки и вставьте её на первом экране приложения.',
                ),
                const _FaqCard(
                  question: 'Ссылка не принимается',
                  answer: 'Проверьте, что скопирована полная HTTPS-ссылка. '
                      'Если подписка закончилась, продлите её в боте и '
                      'обновите подписку в расширенных настройках.',
                ),
                const _FaqCard(
                  question: 'VPN не подключается',
                  answer: 'Проверьте подключение к интернету, выберите другой '
                      'сервер и разрешите приложению работу без ограничений в '
                      'настройках батареи. Если серверы не загружены, откройте '
                      '«Настройки → Расширенные настройки» и обновите их по ключу.',
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FaqCard extends StatelessWidget {
  const _FaqCard({required this.question, required this.answer});

  final String question;
  final String answer;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: SumiColors.surface,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            question,
            style: const TextStyle(
              color: SumiColors.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            answer,
            style: const TextStyle(
              color: SumiColors.textSecondary,
              fontSize: 13,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key, required this.controller});

  final SumiController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return WinterScaffold(
          snowEnabled: controller.snowEnabled,
          appBar: sumiAppBar(context, 'Политика конфиденциальности'),
          body: SafeArea(
            top: false,
            bottom: false,
            child: FutureBuilder<String>(
              future: rootBundle.loadString('PRIVACY.md'),
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(
                    child: CircularProgressIndicator(
                      color: SumiColors.primary,
                      strokeWidth: 2.4,
                    ),
                  );
                }
                final data = snapshot.data;
                if (data == null) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Не удалось открыть политику конфиденциальности.',
                        style: TextStyle(color: SumiColors.textSecondary),
                      ),
                    ),
                  );
                }
                return _PolicyDocument(source: data);
              },
            ),
          ),
        );
      },
    );
  }
}

class _PolicyDocument extends StatelessWidget {
  const _PolicyDocument({required this.source});

  final String source;

  @override
  Widget build(BuildContext context) {
    final blocks = <Widget>[];
    final lines = source.replaceAll('\r\n', '\n').split('\n');
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) {
        if (blocks.isNotEmpty) blocks.add(const SizedBox(height: 10));
        continue;
      }
      if (line.startsWith('# ')) {
        blocks.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              line.substring(2).trim(),
              style: const TextStyle(
                color: SumiColors.textPrimary,
                fontSize: 19,
                fontWeight: FontWeight.w800,
                height: 1.25,
              ),
            ),
          ),
        );
      } else if (line.startsWith('## ')) {
        blocks.add(
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 4),
            child: Text(
              line.substring(3).trim(),
              style: const TextStyle(
                color: SumiColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        );
      } else if (line.startsWith('- ')) {
        blocks.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 6, right: 8),
                  child: CircleAvatar(
                    radius: 2,
                    backgroundColor: SumiColors.primaryGlow,
                  ),
                ),
                Expanded(
                  child: Text(
                    line.substring(2).trim(),
                    style: const TextStyle(
                      color: SumiColors.textSecondary,
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      } else {
        blocks.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              line,
              style: const TextStyle(
                color: SumiColors.textSecondary,
                fontSize: 13,
                height: 1.45,
              ),
            ),
          ),
        );
      }
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 34),
      children: blocks,
    );
  }
}
