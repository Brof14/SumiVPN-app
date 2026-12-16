import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_version.dart';
import '../models/sumi_server.dart';
import '../services/sumi_access_key.dart';
import '../services/sumi_controller.dart';
import '../services/sumi_platform.dart';
import '../theme/sumi_colors.dart';
import '../widgets/snowfall_layer.dart';
import '../widgets/sumi_app_bar.dart';
import 'key_entry_screen.dart';
import 'settings_subscreens.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.controller});

  final SumiController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return WinterScaffold(
          snowEnabled: controller.snowEnabled,
          appBar: sumiAppBar(context, 'Настройки'),
          body: SafeArea(
            top: false,
            bottom: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 30),
              children: [
                const _SectionTitle('Управление аккаунтом', first: true),
                _AccountCard(controller: controller),
                const _SectionTitle('Настройки подключения'),
                _DropdownCard(
                  label: 'DNS-сервер',
                  value: controller.dns.label,
                  onTap: () => _pickDns(context),
                ),
                const _SectionTitle('Маршрутизация'),
                _NavCard(
                  title: 'Настройки сплит-туннелирования',
                  onTap: () => _push(
                    context,
                    SplitTunnelScreen(controller: controller),
                  ),
                ),
                const _SectionTitle('Система'),
                _DropdownCard(
                  label: 'Язык',
                  value: 'Русский',
                  onTap: () => _pickLanguage(context),
                ),
                _SnowCard(controller: controller),
                _NavCard(
                  title: 'Расширенные настройки',
                  onTap: () => _push(
                    context,
                    AdvancedSettingsScreen(controller: controller),
                  ),
                ),
                _NavCard(
                  title: 'Настройки устройства',
                  onTap: () => _push(
                    context,
                    DeviceSettingsScreen(controller: controller),
                  ),
                ),
                _NavCard(
                  title: 'Нужна помощь?',
                  leading: Icons.support_agent_rounded,
                  onTap: () => _push(
                    context,
                    HelpScreen(controller: controller),
                  ),
                ),
                const _SectionTitle('Контакты'),
                _NavCard(
                  title: 'Сайт',
                  leading: Icons.public_rounded,
                  onTap: () =>
                      _openLink(context, sumiVpnSiteUrl, 'Сайт SumiVPN'),
                ),
                _NavCard(
                  title: 'Telegram-бот',
                  leading: Icons.send_rounded,
                  onTap: () =>
                      _openLink(context, sumiVpnBotUrl, 'Telegram-бот'),
                ),
                const SizedBox(height: 18),
                Center(
                  child: TextButton(
                    onPressed: () => _push(
                      context,
                      PrivacyPolicyScreen(controller: controller),
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: SumiColors.primaryGlow,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    child: const Text(
                      'Политика конфиденциальности',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Center(
                  child: Text(
                    'Версия приложения $appVersionLabel',
                    style: const TextStyle(
                      color: SumiColors.textMuted,
                      fontSize: 11.5,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Center(
                  child: SizedBox(
                    width: 244,
                    height: 48,
                    child: TextButton(
                      onPressed: () => _confirmSignOut(context),
                      style: TextButton.styleFrom(
                        backgroundColor: SumiColors.surface,
                        foregroundColor: SumiColors.textPrimary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(
                        'Выйти из аккаунта',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(height: MediaQuery.of(context).padding.bottom + 8),
              ],
            ),
          ),
        );
      },
    );
  }

  void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  Future<void> _openLink(
    BuildContext context,
    String url,
    String label,
  ) async {
    final opened = await openExternalUrl(url);
    if (opened) return;
    await Clipboard.setData(ClipboardData(text: url));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Ссылка «$label» скопирована.')),
    );
  }

  Future<void> _pickDns(BuildContext context) async {
    final selected = await showModalBottomSheet<SumiDns>(
      context: context,
      useSafeArea: true,
      backgroundColor: SumiColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetContext) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: SumiColors.textMuted,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'DNS-сервер',
                style: TextStyle(
                  color: SumiColors.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Новый DNS применяется при следующем подключении.',
                style: TextStyle(
                  color: SumiColors.textSecondary,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 10),
              for (final dns in SumiDns.values)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  onTap: () => Navigator.of(sheetContext).pop(dns),
                  title: Text(
                    dns.label,
                    style: TextStyle(
                      color: dns == controller.dns
                          ? SumiColors.primaryGlow
                          : SumiColors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  trailing: dns == controller.dns
                      ? const Icon(
                          Icons.check_circle_rounded,
                          color: SumiColors.primary,
                        )
                      : null,
                ),
            ],
          ),
        );
      },
    );
    if (selected == null || !context.mounted) return;
    final saved = await controller.setDns(selected);
    if (!saved && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Не удалось сохранить DNS. Попробуйте ещё раз.'),
        ),
      );
    }
  }

  Future<void> _pickLanguage(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: SumiColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetContext) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: SumiColors.textMuted,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Язык',
                style: TextStyle(
                  color: SumiColors.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              ListTile(
                contentPadding: EdgeInsets.zero,
                onTap: () => Navigator.of(sheetContext).pop(),
                title: const Text(
                  'Русский',
                  style: TextStyle(
                    color: SumiColors.primaryGlow,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                trailing: const Icon(
                  Icons.check_circle_rounded,
                  color: SumiColors.primary,
                ),
              ),
              const Text(
                'Другие языки появятся в следующих обновлениях.',
                style: TextStyle(
                  color: SumiColors.textMuted,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _confirmSignOut(BuildContext context) async {
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            backgroundColor: SumiColors.surfaceRaised,
            title: const Text(
              'Выйти из аккаунта?',
              style: TextStyle(color: SumiColors.textPrimary),
            ),
            content: const Text(
              'Ключ доступа и сохранённые серверы будут удалены с этого '
              'устройства. VPN будет отключён.',
              style: TextStyle(color: SumiColors.textSecondary, height: 1.4),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                style: FilledButton.styleFrom(
                  backgroundColor: SumiColors.error,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Выйти'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !context.mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    await controller.signOut();
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.first = false});

  final String title;
  final bool first;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: first ? 6 : 20, bottom: 10),
      child: Text(
        title,
        style: const TextStyle(
          color: SumiColors.textPrimary,
          fontSize: 16.5,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.1,
        ),
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(18);
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: SumiColors.surface,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Container(
            width: double.infinity,
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.035),
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.controller});

  final SumiController controller;

  @override
  Widget build(BuildContext context) {
    final key = controller.accessKey;
    final expiry = controller.accessExpiresAt;
    final remaining = SumiAccessKey.formatRemaining(expiry);
    final expired = expiry != null && !expiry.isAfter(DateTime.now().toUtc());
    final subtitle = key.isEmpty
        ? 'Ключ не указан'
        : expiry == null
            ? 'Срок действия не указан'
            : remaining;
    return _SettingsCard(
      padding: const EdgeInsets.fromLTRB(15, 14, 8, 14),
      onTap: key.isEmpty ? null : () => _showFullKey(context, key),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: SumiColors.primary.withValues(alpha: 0.22),
              boxShadow: [
                BoxShadow(
                  color: SumiColors.primary.withValues(alpha: 0.34),
                  blurRadius: 16,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: const Icon(
              Icons.vpn_key_rounded,
              color: SumiColors.primaryGlow,
              size: 22,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  key.isEmpty ? '—' : SumiAccessKey.masked(key),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: SumiColors.textPrimary,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.1,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: expired ? SumiColors.error : SumiColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Скопировать ключ',
            onPressed: key.isEmpty
                ? null
                : () async {
                    await Clipboard.setData(ClipboardData(text: key));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Ключ доступа скопирован.')),
                    );
                  },
            icon: const Icon(
              Icons.copy_rounded,
              color: SumiColors.primaryGlow,
              size: 21,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showFullKey(BuildContext context, String key) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: SumiColors.surfaceRaised,
        title: const Text(
          'Ключ доступа',
          style: TextStyle(color: SumiColors.textPrimary),
        ),
        content: SelectableText(
          key,
          style: const TextStyle(
            color: SumiColors.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w600,
            fontFamily: 'monospace',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Закрыть'),
          ),
          FilledButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: key));
              if (!dialogContext.mounted) return;
              Navigator.pop(dialogContext);
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Ключ доступа скопирован.')),
              );
            },
            style: FilledButton.styleFrom(
              backgroundColor: SumiColors.primary,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.copy_rounded, size: 17),
            label: const Text('Скопировать'),
          ),
        ],
      ),
    );
  }
}

class _DropdownCard extends StatelessWidget {
  const _DropdownCard({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _SettingsCard(
      padding: const EdgeInsets.fromLTRB(16, 11, 12, 11),
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: SumiColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: SumiColors.textPrimary,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.expand_more_rounded,
            color: SumiColors.textSecondary,
            size: 24,
          ),
        ],
      ),
    );
  }
}

class _SnowCard extends StatelessWidget {
  const _SnowCard({required this.controller});

  final SumiController controller;

  @override
  Widget build(BuildContext context) {
    return _SettingsCard(
      padding: const EdgeInsets.fromLTRB(16, 5, 8, 5),
      onTap: () => unawaited(controller.setSnowEnabled(!controller.snowEnabled)),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Снег на главном экране',
              style: TextStyle(
                color: SumiColors.textPrimary,
                fontSize: 15.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Switch(
            value: controller.snowEnabled,
            onChanged: (value) => unawaited(controller.setSnowEnabled(value)),
            activeThumbColor: Colors.white,
            activeTrackColor: SumiColors.primary,
            inactiveThumbColor: SumiColors.ice,
            inactiveTrackColor: SumiColors.track,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ],
      ),
    );
  }
}

class _NavCard extends StatelessWidget {
  const _NavCard({
    required this.title,
    required this.onTap,
    this.leading,
  });

  final String title;
  final VoidCallback onTap;
  final IconData? leading;

  @override
  Widget build(BuildContext context) {
    return _SettingsCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      onTap: onTap,
      child: Row(
        children: [
          if (leading != null) ...[
            Icon(leading, color: SumiColors.primaryGlow, size: 21),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: SumiColors.textPrimary,
                fontSize: 15.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const Icon(
            Icons.chevron_right_rounded,
            color: SumiColors.textSecondary,
            size: 24,
          ),
        ],
      ),
    );
  }
}
