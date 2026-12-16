import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/sumi_server.dart';
import '../models/sumi_subscription.dart';
import '../services/sumi_controller.dart';
import '../theme/sumi_colors.dart';
import '../widgets/sumi_logo.dart';
import 'settings_screen.dart';

const MethodChannel _subscriptionLinkChannel =
    MethodChannel('dev.sumi.vpn/subscription-links');

class SumiHomeScreen extends StatefulWidget {
  const SumiHomeScreen({super.key, required this.controller});

  final SumiController controller;

  @override
  State<SumiHomeScreen> createState() => _SumiHomeScreenState();
}

class _SumiHomeScreenState extends State<SumiHomeScreen>
    with WidgetsBindingObserver {
  SumiController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(controller.refreshDueSubscriptions());
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        if (controller.initializing) {
          return const Scaffold(
            backgroundColor: SumiColors.background,
            body: Center(
              child: CircularProgressIndicator(color: SumiColors.primary),
            ),
          );
        }

        if (controller.initializationError != null) {
          return _InitializationFailure(
            message: controller.initializationError!,
            onRetry: controller.initialize,
          );
        }

        final server = controller.selectedServer;
        return Scaffold(
          backgroundColor: SumiColors.background,
          body: Stack(
            children: [
              const Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: _WinterBackgroundPainter()),
                ),
              ),
              const Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: _SnowBottomPainter()),
                ),
              ),
              SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final scale =
                        (constraints.maxWidth / 576).clamp(0.5, 1.0).toDouble();
                    final compact = constraints.maxHeight < 900 * scale;
                    return Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 576),
                        child: SingleChildScrollView(
                          padding: EdgeInsets.fromLTRB(
                            22 * scale,
                            (compact ? 28 : 62) * scale,
                            22 * scale,
                            52 * scale,
                          ),
                          child: Column(
                            children: [
                              _Header(
                                scale: scale,
                                onNotifications: _openNotifications,
                                onSettings: _openSettings,
                              ),
                              SizedBox(height: (compact ? 24 : 54) * scale),
                              _ServerSelector(
                                scale: scale,
                                server: server,
                                onTap: _openServerPicker,
                              ),
                              SizedBox(height: (compact ? 80 : 124) * scale),
                              _PowerButton(
                                size: 230 * scale,
                                connected: controller.connected,
                                busy: controller.busy || controller.transitioning,
                                enabled: server != null,
                                onTap: server == null
                                    ? _openServerPicker
                                    : controller.toggleConnection,
                              ),
                              SizedBox(height: (compact ? 24 : 54) * scale),
                              _ConnectionStatus(controller: controller),
                              SizedBox(height: (compact ? 10 : 32) * scale),
                              if (controller.connected)
                                Text(
                                  _formatDuration(
                                    controller.connectionDuration,
                                  ),
                                  style: const TextStyle(
                                    color: SumiColors.textPrimary,
                                    fontSize: 56,
                                    height: 1.0,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -1.8,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                )
                              else
                                SizedBox(
                                  height: 56,
                                  child: Center(
                                    child: Text(
                                      controller.connecting
                                          ? 'Устанавливаем соединение'
                                          : controller.disconnecting
                                              ? 'Завершаем соединение'
                                              : server == null
                                                  ? 'Добавьте подписку'
                                                  : 'Нажмите, чтобы подключиться',
                                      style: const TextStyle(
                                        color: SumiColors.textSecondary,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ),
                              if (controller.lastError != null) ...[
                                const SizedBox(height: 14),
                                _ErrorBanner(
                                  message: controller.lastError!,
                                  onDismiss: controller.clearError,
                                ),
                              ],
                              SizedBox(height: (compact ? 70 : 140) * scale),
                              _BestServers(
                                scale: scale,
                                servers: controller.servers,
                                onSelect: controller.selectServer,
                                onEmptyTap: _openImportSheet,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(controller: controller),
      ),
    );
  }

  Future<void> _openNotifications() async {
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: SumiColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetContext) {
        final announcements = controller.subscriptions
            .where((item) => item.visibleAnnouncement?.isNotEmpty == true)
            .toList();

        return Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SheetHandle(),
              const SizedBox(height: 22),
              const Text(
                'Уведомления',
                style: TextStyle(
                  color: SumiColors.textPrimary,
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              if (announcements.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 22),
                  child: Center(
                    child: Text(
                      'Уведомлений пока нет',
                      style: TextStyle(color: SumiColors.textSecondary),
                    ),
                  ),
                )
              else
                ...announcements.map(
                  (item) => Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: SumiColors.surfaceRaised,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          style: const TextStyle(
                            color: SumiColors.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        _AnnouncementText(text: item.visibleAnnouncement!),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _openImportSheet() async {
    final input = TextEditingController();
    final messenger = ScaffoldMessenger.of(context);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: SumiColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetContext) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            22,
            18,
            22,
            MediaQuery.of(sheetContext).viewInsets.bottom + 22,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SheetHandle(),
              const SizedBox(height: 22),
              const Text(
                'Добавить подписку',
                style: TextStyle(
                  color: SumiColors.textPrimary,
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Вставьте HTTPS-ссылку от VPN-провайдера. Sumi загрузит серверы и данные тарифа автоматически.',
                style: TextStyle(
                  color: SumiColors.textSecondary,
                  height: 1.45,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: input,
                minLines: 2,
                maxLines: 5,
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.url,
                style: const TextStyle(
                  color: SumiColors.textPrimary,
                  fontSize: 13,
                ),
                decoration: const InputDecoration(
                  hintText: 'https://provider.example/subscription/…',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: () async {
                      final data = await Clipboard.getData('text/plain');
                      if (data?.text != null) input.text = data!.text!.trim();
                    },
                    icon: const Icon(Icons.content_paste_rounded, size: 18),
                    label: const Text('Вставить'),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: controller.busy
                        ? null
                        : () async {
                            final value = input.text.trim();
                            if (value.isEmpty) return;
                            Navigator.of(sheetContext).pop();
                            try {
                              final count = await controller.importText(value);
                              if (!mounted) return;
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    count == 0
                                        ? 'Подписка уже добавлена.'
                                        : 'Серверов в подписке: $count',
                                  ),
                                ),
                              );
                            } catch (_) {
                              // The main screen shows the actionable error.
                            }
                          },
                    style: FilledButton.styleFrom(
                      backgroundColor: SumiColors.primary,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(112, 46),
                    ),
                    child: const Text(
                      'Добавить',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
    input.dispose();
  }

  Future<void> _openServerPicker() async {
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: SumiColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetContext) {
        return AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            return SizedBox(
              height: MediaQuery.of(sheetContext).size.height * 0.88,
              child: SafeArea(
                child: Column(
                  children: [
                    const SizedBox(height: 12),
                    const _SheetHandle(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Серверы и подписки',
                              style: TextStyle(
                                color: SumiColors.textPrimary,
                                fontSize: 21,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Добавить подписку',
                            onPressed: controller.busy
                                ? null
                                : () {
                                    Navigator.of(sheetContext).pop();
                                    _openImportSheet();
                                  },
                            icon: const Icon(
                              Icons.add_link_rounded,
                              color: SumiColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
                        children: [
                          if (controller.subscriptions.isNotEmpty) ...[
                            const _SectionLabel('ПОДПИСКИ'),
                            const SizedBox(height: 9),
                            for (final subscription
                                in controller.subscriptions) ...[
                              _SubscriptionCard(
                                subscription: subscription,
                                enabled: !controller.busy,
                                refreshEnabled: !controller.busy &&
                                    !controller.connected &&
                                    !controller.transitioning,
                                onRefresh: () async {
                                  await controller.refreshSubscription(
                                    subscription.id,
                                  );
                                },
                                onRemove: () => _confirmRemoveSubscription(
                                  sheetContext,
                                  subscription,
                                ),
                              ),
                              const SizedBox(height: 10),
                            ],
                            const SizedBox(height: 12),
                          ],
                          const _SectionLabel('СЕРВЕРЫ'),
                          const SizedBox(height: 9),
                          if (controller.servers.isEmpty)
                            Container(
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                color: SumiColors.surfaceRaised,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: const Text(
                                'Сохранённых серверов нет. Добавьте ссылку подписки от провайдера.',
                                style: TextStyle(
                                  color: SumiColors.textSecondary,
                                  height: 1.4,
                                ),
                              ),
                            )
                          else
                            ...controller.servers.map((server) {
                              final selected =
                                  server.id == controller.selectedServer?.id;
                              final subscription =
                                  controller.subscriptionForServer(server);
                              return Container(
                                margin: const EdgeInsets.only(bottom: 7),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? SumiColors.surfaceSelected
                                      : SumiColors.surfaceRaised,
                                  borderRadius: BorderRadius.circular(15),
                                  border: Border.all(
                                    color: selected
                                        ? SumiColors.primary.withValues(alpha: 0.55)
                                        : Colors.transparent,
                                  ),
                                ),
                                child: ListTile(
                                  onTap: controller.busy
                                      ? null
                                      : () async {
                                          final changed =
                                              await controller.selectServer(
                                            server.id,
                                          );
                                          if (changed && sheetContext.mounted) {
                                            Navigator.of(sheetContext).pop();
                                          }
                                        },
                                  leading: _CountryFlag(
                                    country: _countryForServer(server),
                                    size: 42,
                                  ),
                                  title: Text(
                                    server.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: SumiColors.textPrimary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    subscription?.title ??
                                        _formatServerAddress(server),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: SumiColors.textSecondary,
                                      fontSize: 11,
                                    ),
                                  ),
                                  trailing: Icon(
                                    selected
                                        ? Icons.check_circle_rounded
                                        : Icons.circle_outlined,
                                    color: selected
                                        ? SumiColors.primary
                                        : SumiColors.textSecondary,
                                  ),
                                ),
                              );
                            }),
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 50,
                            child: OutlinedButton.icon(
                              onPressed: controller.busy
                                  ? null
                                  : () {
                                      Navigator.of(sheetContext).pop();
                                      _openImportSheet();
                                    },
                              icon: const Icon(Icons.add_rounded, size: 19),
                              label: const Text('Добавить подписку'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: SumiColors.primary,
                                side: const BorderSide(
                                  color: SumiColors.divider,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(15),
                                ),
                              ),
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
      },
    );
  }

  Future<void> _confirmRemoveSubscription(
    BuildContext sheetContext,
    SumiSubscription subscription,
  ) async {
    final confirmed = await showDialog<bool>(
          context: sheetContext,
          builder: (dialogContext) => AlertDialog(
            backgroundColor: SumiColors.surfaceRaised,
            title: const Text(
              'Удалить подписку?',
              style: TextStyle(color: SumiColors.textPrimary),
            ),
            content: Text(
              'Ссылка «${subscription.title}» и её серверы будут удалены с этого устройства.',
              style: const TextStyle(color: SumiColors.textSecondary),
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
                ),
                child: const Text('Удалить'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;
    await controller.removeSubscription(subscription.id);
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.scale,
    required this.onNotifications,
    required this.onSettings,
  });

  final double scale;
  final VoidCallback onNotifications;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56 * scale,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Center(
            child: Transform.scale(
              scale: scale,
              child: const SumiLogo(),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Уведомления',
                  onPressed: onNotifications,
                  constraints: BoxConstraints.tightFor(
                    width: 48 * scale,
                    height: 48 * scale,
                  ),
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    Icons.notifications_none_rounded,
                    color: SumiColors.textPrimary,
                    size: 24 * scale,
                  ),
                ),
                IconButton(
                  tooltip: 'Настройки',
                  onPressed: onSettings,
                  constraints: BoxConstraints.tightFor(
                    width: 48 * scale,
                    height: 48 * scale,
                  ),
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    Icons.settings_rounded,
                    color: SumiColors.textPrimary,
                    size: 24 * scale,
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

class _ServerSelector extends StatelessWidget {
  const _ServerSelector({
    required this.scale,
    required this.server,
    required this.onTap,
  });

  final double scale;
  final SumiServer? server;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final country = server == null ? null : _countryForServer(server!);
    return Material(
      color: SumiColors.surface,
      borderRadius: BorderRadius.circular(23 * scale),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(23 * scale),
        child: Stack(
          children: [
            Container(
              height: 106 * scale,
              padding: EdgeInsets.symmetric(
                horizontal: 18 * scale,
                vertical: 14 * scale,
              ),
              decoration: BoxDecoration(
                color: SumiColors.surface,
                borderRadius: BorderRadius.circular(23 * scale),
                border: Border.all(color: SumiColors.divider),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.22),
                    blurRadius: 22 * scale,
                    offset: Offset(0, 8 * scale),
                  ),
                ],
              ),
              child: Row(
                children: [
                  if (country != null)
                    _CountryFlag(country: country, size: 48 * scale)
                  else
                    _AddSubscriptionMark(size: 48 * scale),
                  SizedBox(width: 14 * scale),
                  Expanded(
                    child: Text(
                      country?.name ?? 'Добавить подписку',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: SumiColors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: SumiColors.textPrimary,
                    size: 26 * scale,
                  ),
                ],
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _IceCardPainter()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddSubscriptionMark extends StatelessWidget {
  const _AddSubscriptionMark({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [SumiColors.primary, SumiColors.primaryDeep],
        ),
      ),
      child: Icon(
        Icons.add_link_rounded,
        color: Colors.white,
        size: size * 0.48,
      ),
    );
  }
}

class _PowerButton extends StatelessWidget {
  const _PowerButton({
    required this.size,
    required this.connected,
    required this.busy,
    required this.enabled,
    required this.onTap,
  });

  final double size;
  final bool connected;
  final bool busy;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scale = size / 230;
    final glow = connected ? SumiColors.primaryGlow : SumiColors.primary;
    return Semantics(
      button: true,
      label: connected ? 'Отключить VPN' : 'Подключить VPN',
      child: GestureDetector(
        onTap: busy ? null : onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          width: size,
          height: size,
          padding: EdgeInsets.all(7 * scale),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: SumiColors.ice,
            boxShadow: [
              BoxShadow(
                color: glow.withValues(alpha: connected ? 0.48 : 0.32),
                blurRadius: (connected ? 52 : 38) * scale,
                spreadRadius: (connected ? 7 : 3) * scale,
              ),
              BoxShadow(
                color: Colors.white.withValues(alpha: 0.18),
                blurRadius: 12 * scale,
                spreadRadius: -3 * scale,
              ),
            ],
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              DecoratedBox(
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    center: Alignment(-0.2, -0.42),
                    radius: 1.1,
                    colors: [
                      Color(0xFF6928E9),
                      Color(0xFF7732F8),
                      Color(0xFFA366FE),
                    ],
                    stops: [0, 0.55, 1],
                  ),
                ),
                child: Center(
                  child: busy
                      ? SizedBox(
                          width: 38 * scale,
                          height: 38 * scale,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.8 * scale,
                            color: Colors.white,
                          ),
                        )
                      : Icon(
                          Icons.power_settings_new_rounded,
                          size: 52 * scale,
                          color: enabled
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.45),
                        ),
                ),
              ),
              const IgnorePointer(
                child: CustomPaint(painter: _PowerIcePainter()),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConnectionStatus extends StatelessWidget {
  const _ConnectionStatus({required this.controller});

  final SumiController controller;

  @override
  Widget build(BuildContext context) {
    final label = controller.connecting
        ? 'Подключение'
        : controller.disconnecting
            ? 'Отключение'
            : controller.connected
                ? 'Подключено'
                : 'Отключено';

    return Text(
      label,
      style: const TextStyle(
        color: SumiColors.textSecondary,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
      ),
    );
  }
}

class _BestServers extends StatelessWidget {
  const _BestServers({
    required this.scale,
    required this.servers,
    required this.onSelect,
    required this.onEmptyTap,
  });

  final double scale;
  final List<SumiServer> servers;
  final Future<bool> Function(String id) onSelect;
  final VoidCallback onEmptyTap;

  @override
  Widget build(BuildContext context) {
    final choices = servers.take(3).toList();
    final highlightedIndex = choices.length >= 3 ? 1 : 0;
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.bolt_rounded,
              color: SumiColors.primary,
              size: 30 * scale,
            ),
            SizedBox(width: 8 * scale),
            const Text(
              'Лучшие сервера',
              style: TextStyle(
                color: SumiColors.textPrimary,
                fontSize: 19,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.1,
              ),
            ),
          ],
        ),
        SizedBox(height: 19 * scale),
        if (choices.isEmpty)
          TextButton(
            onPressed: onEmptyTap,
            child: const Text(
              'Добавить подписку',
              style: TextStyle(color: SumiColors.primary),
            ),
          )
        else
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var index = 0; index < choices.length; index++) ...[
                _BestServerItem(
                  scale: scale,
                  server: choices[index],
                  selected: index == highlightedIndex,
                  showLabel: index == highlightedIndex,
                  onTap: () => onSelect(choices[index].id),
                ),
              ],
            ],
          ),
      ],
    );
  }
}

class _BestServerItem extends StatelessWidget {
  const _BestServerItem({
    required this.scale,
    required this.server,
    required this.selected,
    required this.showLabel,
    required this.onTap,
  });

  final double scale;
  final SumiServer server;
  final bool selected;
  final bool showLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final country = _countryForServer(server);
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 96 * scale,
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: (selected ? 80 : 50) * scale,
              height: (selected ? 80 : 50) * scale,
              padding: EdgeInsets.all((selected ? 2 : 1) * scale),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: selected
                    ? Border.all(color: SumiColors.ice, width: 2.2 * scale)
                    : Border.all(
                        color: Colors.white.withValues(alpha: 0.08),
                      ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: SumiColors.primary.withValues(alpha: 0.4),
                          blurRadius: 20 * scale,
                          spreadRadius: 1 * scale,
                        ),
                      ]
                    : const [],
              ),
              child: _CountryFlag(
                country: country,
                size: (selected ? 74 : 46) * scale,
              ),
            ),
            if (showLabel) ...[
              SizedBox(height: 11 * scale),
              Text(
                country.shortName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: SumiColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SubscriptionCard extends StatelessWidget {
  const _SubscriptionCard({
    required this.subscription,
    required this.enabled,
    required this.refreshEnabled,
    required this.onRefresh,
    required this.onRemove,
  });

  final SumiSubscription subscription;
  final bool enabled;
  final bool refreshEnabled;
  final Future<void> Function() onRefresh;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final trafficText = !subscription.hasUserInfo
        ? 'Данные о трафике не предоставлены'
        : subscription.hasTrafficLimit
            ? '${_formatBytes(subscription.usedBytes)} из ${_formatBytes(subscription.totalBytes)}'
            : 'Использовано ${_formatBytes(subscription.usedBytes)} · безлимит';
    final expiryText = subscription.expiresAt == null
        ? 'Срок действия не указан'
        : subscription.isExpired
            ? 'Подписка закончилась'
            : 'До ${_formatDate(subscription.expiresAt!)}';

    return Container(
      padding: const EdgeInsets.fromLTRB(15, 13, 12, 13),
      decoration: BoxDecoration(
        color: SumiColors.surfaceRaised,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: SumiColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  subscription.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: SumiColors.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
              IconButton(
                tooltip: refreshEnabled
                    ? 'Обновить подписку'
                    : 'Отключите VPN для обновления',
                visualDensity: VisualDensity.compact,
                onPressed: refreshEnabled ? onRefresh : null,
                icon: const Icon(
                  Icons.refresh_rounded,
                  color: SumiColors.primary,
                  size: 21,
                ),
              ),
              IconButton(
                tooltip: 'Удалить подписку',
                visualDensity: VisualDensity.compact,
                onPressed: enabled ? onRemove : null,
                icon: const Icon(
                  Icons.more_horiz_rounded,
                  color: SumiColors.textSecondary,
                  size: 22,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(
                Icons.dns_outlined,
                color: SumiColors.textSecondary,
                size: 14,
              ),
              const SizedBox(width: 6),
              Text(
                '${subscription.serverIds.length} серверов',
                style: const TextStyle(
                  color: SumiColors.textSecondary,
                  fontSize: 11,
                ),
              ),
              const Spacer(),
              Text(
                'Обновлено ${_formatDateTime(subscription.updatedAt)}',
                style: const TextStyle(
                  color: SumiColors.textMuted,
                  fontSize: 10,
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          if (subscription.hasTrafficLimit) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: subscription.usageFraction,
                minHeight: 6,
                backgroundColor: SumiColors.track,
                valueColor: const AlwaysStoppedAnimation<Color>(
                  SumiColors.primary,
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              const Icon(
                Icons.data_usage_rounded,
                color: SumiColors.primary,
                size: 15,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  trafficText,
                  style: const TextStyle(
                    color: SumiColors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Row(
            children: [
              Icon(
                subscription.isExpired
                    ? Icons.event_busy_rounded
                    : Icons.calendar_month_rounded,
                color: subscription.isExpired
                    ? SumiColors.error
                    : SumiColors.textSecondary,
                size: 15,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  expiryText,
                  style: TextStyle(
                    color: subscription.isExpired
                        ? SumiColors.error
                        : SumiColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ),
              Text(
                'Автообновление: ${subscription.updateIntervalHours} ч',
                style: const TextStyle(
                  color: SumiColors.textMuted,
                  fontSize: 10,
                ),
              ),
            ],
          ),
          if (subscription.visibleAnnouncement?.isNotEmpty == true) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: SumiColors.primary.withValues(alpha: 0.09),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    subscription.visibleAnnouncement!,
                    style: const TextStyle(
                      color: SumiColors.textPrimary,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                  if (subscription.visibleAnnouncementButtonText != null &&
                      subscription.visibleAnnouncementButtonUrl != null) ...[
                    const SizedBox(height: 7),
                    _OpenLinkChip(
                      label: subscription.visibleAnnouncementButtonText!,
                      url: subscription.visibleAnnouncementButtonUrl ?? '',
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (subscription.webPageUrl != null ||
              subscription.supportUrl != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                if (subscription.webPageUrl != null)
                  _OpenLinkChip(
                    label: 'Сайт',
                    url: subscription.webPageUrl!,
                  ),
                if (subscription.supportUrl != null)
                  _OpenLinkChip(
                    label: 'Поддержка',
                    url: subscription.supportUrl!,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _OpenLinkChip extends StatelessWidget {
  const _OpenLinkChip({required this.label, required this.url});

  final String label;
  final String url;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      avatar: const Icon(Icons.link_rounded, size: 15),
      label: Text(label),
      onPressed: () => _openProviderLink(context, url, label),
      backgroundColor: SumiColors.surface,
      side: BorderSide.none,
      labelStyle: const TextStyle(
        color: SumiColors.textSecondary,
        fontSize: 11,
      ),
      visualDensity: VisualDensity.compact,
    );
  }
}


Future<void> _openProviderLink(
  BuildContext context,
  String url,
  String label,
) async {
  try {
    await _subscriptionLinkChannel.invokeMethod<void>(
      'open',
      {'url': url},
    );
  } catch (_) {
    await Clipboard.setData(ClipboardData(text: url));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Ссылка «$label» скопирована')),
    );
  }
}

class _AnnouncementText extends StatefulWidget {
  const _AnnouncementText({
    required this.text,
    this.baseColor = SumiColors.textSecondary,
  });

  final String text;
  final Color baseColor;

  @override
  State<_AnnouncementText> createState() => _AnnouncementTextState();
}

class _AnnouncementTextState extends State<_AnnouncementText> {
  final List<TapGestureRecognizer> _recognizers = [];
  List<InlineSpan> _spans = [];

  static final _linkPattern = RegExp(
    r'https?://[^\s<>()\[\]{}]+|tg://[^\s<>()\[\]{}]+|@[A-Za-z0-9_]{5,}',
    caseSensitive: false,
  );
  static final _trailingPunctuation = RegExp(r'[.,!?;:]+
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        color: SumiColors.textMuted,
        fontSize: 10,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.1,
      ),
    );
  }
}

class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 38,
        height: 4,
        decoration: BoxDecoration(
          color: SumiColors.textMuted,
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onDismiss});

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 9, 6, 9),
      decoration: BoxDecoration(
        color: SumiColors.error.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: SumiColors.error.withValues(alpha: 0.24),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline_rounded,
            color: SumiColors.error,
            size: 18,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: SumiColors.textPrimary,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Закрыть',
            onPressed: onDismiss,
            icon: const Icon(Icons.close, size: 17),
          ),
        ],
      ),
    );
  }
}

class _InitializationFailure extends StatelessWidget {
  const _InitializationFailure({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SumiColors.background,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SumiLogo(),
                const SizedBox(height: 24),
                const Text(
                  'Не удалось запустить Sumi',
                  style: TextStyle(
                    color: SumiColors.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 10),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: SumiColors.textSecondary,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: onRetry,
                  style: FilledButton.styleFrom(
                    backgroundColor: SumiColors.primary,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Повторить'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CountryInfo {
  const _CountryInfo(this.code, this.name, this.shortName);

  final String code;
  final String name;
  final String shortName;
}

_CountryInfo _countryForServer(SumiServer server) {
  final candidate = '${server.name} ${server.host}'.toLowerCase();
  const countries = <String, _CountryInfo>{
    'fi': _CountryInfo('fi', 'Финляндия', 'Финляндия'),
    'se': _CountryInfo('se', 'Швеция', 'Швеция'),
    'nl': _CountryInfo('nl', 'Нидерланды', 'Нидерланды'),
    'de': _CountryInfo('de', 'Германия', 'Германия'),
    'pl': _CountryInfo('pl', 'Польша', 'Польша'),
    'fr': _CountryInfo('fr', 'Франция', 'Франция'),
    'gb': _CountryInfo('gb', 'Великобритания', 'Британия'),
    'uk': _CountryInfo('gb', 'Великобритания', 'Британия'),
    'us': _CountryInfo('us', 'США', 'США'),
    'ru': _CountryInfo('ru', 'Россия', 'Россия'),
    'tr': _CountryInfo('tr', 'Турция', 'Турция'),
    'ch': _CountryInfo('ch', 'Швейцария', 'Швейцария'),
    'at': _CountryInfo('at', 'Австрия', 'Австрия'),
    'cz': _CountryInfo('cz', 'Чехия', 'Чехия'),
    'ee': _CountryInfo('ee', 'Эстония', 'Эстония'),
    'lv': _CountryInfo('lv', 'Латвия', 'Латвия'),
    'lt': _CountryInfo('lt', 'Литва', 'Литва'),
    'es': _CountryInfo('es', 'Испания', 'Испания'),
    'it': _CountryInfo('it', 'Италия', 'Италия'),
  };

  const names = <String, String>{
    'финлянд': 'fi',
    'finland': 'fi',
    'швец': 'se',
    'sweden': 'se',
    'нидерланд': 'nl',
    'голланд': 'nl',
    'netherlands': 'nl',
    'holland': 'nl',
    'герман': 'de',
    'germany': 'de',
    'польш': 'pl',
    'poland': 'pl',
    'франц': 'fr',
    'france': 'fr',
    'британ': 'gb',
    'england': 'gb',
    'united kingdom': 'gb',
    'usa': 'us',
    'united states': 'us',
    'сша': 'us',
    'росси': 'ru',
    'russia': 'ru',
    'турци': 'tr',
    'turkey': 'tr',
    'швейцар': 'ch',
    'switzerland': 'ch',
    'австри': 'at',
    'austria': 'at',
    'чех': 'cz',
    'czech': 'cz',
    'эстон': 'ee',
    'estonia': 'ee',
    'латви': 'lv',
    'latvia': 'lv',
    'литв': 'lt',
    'lithuania': 'lt',
    'испани': 'es',
    'spain': 'es',
    'итали': 'it',
    'italy': 'it',
  };
  for (final entry in names.entries) {
    if (candidate.contains(entry.key)) return countries[entry.value]!;
  }
  for (final entry in countries.entries) {
    if (server.host.toLowerCase().endsWith('.${entry.key}')) {
      return entry.value;
    }
  }
  return _CountryInfo('xx', server.name, server.name);
}

class _CountryFlag extends StatelessWidget {
  const _CountryFlag({required this.country, required this.size});

  final _CountryInfo country;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _CountryFlagPainter(country.code),
      ),
    );
  }
}

class _CountryFlagPainter extends CustomPainter {
  const _CountryFlagPainter(this.code);

  final String code;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final circle = Path()..addOval(bounds);
    canvas.save();
    canvas.clipPath(circle);

    void rect(Color color, Rect rect) {
      canvas.drawRect(rect, Paint()..color = color);
    }

    switch (code) {
      case 'fi':
        rect(Colors.white, bounds);
        rect(
          const Color(0xFF1766A5),
          Rect.fromLTWH(size.width * 0.29, 0, size.width * 0.13, size.height),
        );
        rect(
          const Color(0xFF1766A5),
          Rect.fromLTWH(0, size.height * 0.42, size.width, size.height * 0.15),
        );
        break;
      case 'se':
        rect(const Color(0xFF006AA7), bounds);
        rect(
          const Color(0xFFFECC00),
          Rect.fromLTWH(size.width * 0.31, 0, size.width * 0.12, size.height),
        );
        rect(
          const Color(0xFFFECC00),
          Rect.fromLTWH(0, size.height * 0.43, size.width, size.height * 0.13),
        );
        break;
      case 'nl':
        rect(const Color(0xFFAE1C28), bounds);
        rect(
          Colors.white,
          Rect.fromLTWH(0, size.height / 3, size.width, size.height / 3),
        );
        rect(
          const Color(0xFF21468B),
          Rect.fromLTWH(0, size.height * 2 / 3, size.width, size.height / 3),
        );
        break;
      case 'de':
        rect(const Color(0xFF171717), bounds);
        rect(
          const Color(0xFFDD0000),
          Rect.fromLTWH(0, size.height / 3, size.width, size.height / 3),
        );
        rect(
          const Color(0xFFFFCE00),
          Rect.fromLTWH(0, size.height * 2 / 3, size.width, size.height / 3),
        );
        break;
      case 'pl':
        rect(Colors.white, bounds);
        rect(
          const Color(0xFFDC143C),
          Rect.fromLTWH(0, size.height / 2, size.width, size.height / 2),
        );
        break;
      case 'fr':
        rect(const Color(0xFFED2939), bounds);
        rect(
          Colors.white,
          Rect.fromLTWH(size.width / 3, 0, size.width / 3, size.height),
        );
        rect(
          const Color(0xFF002395),
          Rect.fromLTWH(0, 0, size.width / 3, size.height),
        );
        break;
      case 'gb':
        rect(const Color(0xFF012169), bounds);
        final white = Paint()
          ..color = Colors.white
          ..strokeWidth = size.width * 0.23
          ..strokeCap = StrokeCap.square;
        canvas.drawLine(
          Offset(size.width * 0.12, size.height * 0.12),
          Offset(size.width * 0.88, size.height * 0.88),
          white,
        );
        canvas.drawLine(
          Offset(size.width * 0.88, size.height * 0.12),
          Offset(size.width * 0.12, size.height * 0.88),
          white,
        );
        final red = Paint()
          ..color = const Color(0xFFC8102E)
          ..strokeWidth = size.width * 0.09
          ..strokeCap = StrokeCap.square;
        canvas.drawLine(
          Offset(size.width * 0.12, size.height * 0.12),
          Offset(size.width * 0.88, size.height * 0.88),
          red,
        );
        canvas.drawLine(
          Offset(size.width * 0.88, size.height * 0.12),
          Offset(size.width * 0.12, size.height * 0.88),
          red,
        );
        rect(
          Colors.white,
          Rect.fromLTWH(size.width * 0.42, 0, size.width * 0.16, size.height),
        );
        rect(
          Colors.white,
          Rect.fromLTWH(0, size.height * 0.42, size.width, size.height * 0.16),
        );
        rect(
          const Color(0xFFC8102E),
          Rect.fromLTWH(size.width * 0.455, 0, size.width * 0.09, size.height),
        );
        rect(
          const Color(0xFFC8102E),
          Rect.fromLTWH(0, size.height * 0.455, size.width, size.height * 0.09),
        );
        break;
      case 'us':
        rect(Colors.white, bounds);
        for (var i = 0; i < 7; i++) {
          rect(
            const Color(0xFFB22234),
            Rect.fromLTWH(
              0,
              size.height * i / 7,
              size.width,
              size.height / 13,
            ),
          );
        }
        rect(
          const Color(0xFF3C3B6E),
          Rect.fromLTWH(0, 0, size.width * 0.48, size.height * 0.55),
        );
        break;
      case 'ru':
        rect(Colors.white, bounds);
        rect(
          const Color(0xFF0039A6),
          Rect.fromLTWH(0, size.height / 3, size.width, size.height / 3),
        );
        rect(
          const Color(0xFFD52B1E),
          Rect.fromLTWH(0, size.height * 2 / 3, size.width, size.height / 3),
        );
        break;
      case 'tr':
        rect(const Color(0xFFE30A17), bounds);
        canvas.drawCircle(
          Offset(size.width * 0.44, size.height * 0.5),
          size.width * 0.25,
          Paint()..color = Colors.white,
        );
        canvas.drawCircle(
          Offset(size.width * 0.51, size.height * 0.5),
          size.width * 0.20,
          Paint()..color = const Color(0xFFE30A17),
        );
        canvas.drawCircle(
          Offset(size.width * 0.67, size.height * 0.5),
          size.width * 0.06,
          Paint()..color = Colors.white,
        );
        break;
      case 'ch':
        rect(const Color(0xFFD52B1E), bounds);
        rect(
          Colors.white,
          Rect.fromLTWH(size.width * 0.42, size.height * 0.22, size.width * 0.16, size.height * 0.56),
        );
        rect(
          Colors.white,
          Rect.fromLTWH(size.width * 0.22, size.height * 0.42, size.width * 0.56, size.height * 0.16),
        );
        break;
      case 'at':
        rect(const Color(0xFFED2939), bounds);
        rect(
          Colors.white,
          Rect.fromLTWH(0, size.height / 3, size.width, size.height / 3),
        );
        break;
      case 'cz':
        rect(Colors.white, bounds);
        rect(
          const Color(0xFFD7141A),
          Rect.fromLTWH(0, size.height / 2, size.width, size.height / 2),
        );
        final triangle = Path()
          ..moveTo(0, 0)
          ..lineTo(size.width * 0.58, size.height * 0.5)
          ..lineTo(0, size.height)
          ..close();
        canvas.drawPath(triangle, Paint()..color = const Color(0xFF11457E));
        break;
      case 'ee':
        rect(Colors.white, bounds);
        rect(
          const Color(0xFF4891D9),
          Rect.fromLTWH(0, 0, size.width, size.height / 3),
        );
        rect(
          Colors.black,
          Rect.fromLTWH(0, size.height / 3, size.width, size.height / 3),
        );
        break;
      case 'lv':
        rect(const Color(0xFF9E3039), bounds);
        rect(
          Colors.white,
          Rect.fromLTWH(0, size.height * 0.42, size.width, size.height * 0.16),
        );
        break;
      case 'lt':
        rect(const Color(0xFFC1272D), bounds);
        rect(
          Colors.white,
          Rect.fromLTWH(0, size.height / 3, size.width, size.height / 3),
        );
        rect(
          const Color(0xFFFFC72C),
          Rect.fromLTWH(0, 0, size.width, size.height / 3),
        );
        break;
      case 'es':
        rect(const Color(0xFFAA151B), bounds);
        rect(
          const Color(0xFFF1BF00),
          Rect.fromLTWH(0, size.height * 0.25, size.width, size.height * 0.5),
        );
        break;
      case 'it':
        rect(const Color(0xFFCE2B37), bounds);
        rect(
          Colors.white,
          Rect.fromLTWH(size.width / 3, 0, size.width / 3, size.height),
        );
        rect(
          const Color(0xFF009246),
          Rect.fromLTWH(0, 0, size.width / 3, size.height),
        );
        break;
      default:
        rect(const Color(0xFF393347), bounds);
        canvas.drawCircle(
          Offset(size.width / 2, size.height / 2),
          size.width * 0.27,
          Paint()
            ..color = SumiColors.textSecondary
            ..style = PaintingStyle.stroke
            ..strokeWidth = size.width * 0.055,
        );
        canvas.drawLine(
          Offset(size.width * 0.23, size.height / 2),
          Offset(size.width * 0.77, size.height / 2),
          Paint()
            ..color = SumiColors.textSecondary
            ..strokeWidth = size.width * 0.045,
        );
    }

    canvas.restore();
    canvas.drawCircle(
      Offset(size.width / 2, size.height / 2),
      size.width / 2 - 0.6,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.34)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(covariant _CountryFlagPainter oldDelegate) =>
      oldDelegate.code != code;
}

class _IceCardPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.height / 106;
    final path = Path()
      ..moveTo(12 * scale, 3 * scale)
      ..cubicTo(
        size.width * 0.16, 0,
        size.width * 0.18, 7 * scale,
        size.width * 0.29, 4 * scale,
      )
      ..cubicTo(
        size.width * 0.42, 0,
        size.width * 0.45, 8 * scale,
        size.width * 0.57, 4 * scale,
      )
      ..cubicTo(
        size.width * 0.72, 0,
        size.width * 0.77, 8 * scale,
        size.width - 12 * scale, 3 * scale,
      );
    canvas.drawPath(
      path,
      Paint()
        ..color = SumiColors.ice
        ..strokeWidth = 4 * scale
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );
    canvas.drawCircle(
      Offset(size.width * 0.20, 5 * scale),
      3 * scale,
      Paint()..color = Colors.white.withValues(alpha: 0.75),
    );
    canvas.drawCircle(
      Offset(size.width * 0.74, 4 * scale),
      2.3 * scale,
      Paint()..color = SumiColors.iceGlow,
    );
  }

  @override
  bool shouldRepaint(covariant _IceCardPainter oldDelegate) => false;
}

class _PowerIcePainter extends CustomPainter {
  const _PowerIcePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 230;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 2 * scale;
    final ringRect = Rect.fromCircle(center: center, radius: radius - scale);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2 * scale,
    );
    canvas.drawArc(
      ringRect,
      math.pi * 1.08,
      math.pi * 0.84,
      false,
      Paint()
        ..color = SumiColors.ice
        ..strokeWidth = 7 * scale
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );
    for (final point in [
      Offset(size.width * 0.18, size.height * 0.24),
      Offset(size.width * 0.82, size.height * 0.23),
      Offset(size.width * 0.76, size.height * 0.29),
    ]) {
      canvas.drawCircle(
        point,
        4.2 * scale,
        Paint()..color = Colors.white.withValues(alpha: 0.86),
      );
    }
    final flakePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.8)
      ..strokeWidth = 1.3 * scale
      ..strokeCap = StrokeCap.round;
    final flake = Offset(size.width * 0.78, size.height * 0.28);
    canvas.drawLine(
      flake.translate(-4 * scale, 0),
      flake.translate(4 * scale, 0),
      flakePaint,
    );
    canvas.drawLine(
      flake.translate(0, -4 * scale),
      flake.translate(0, 4 * scale),
      flakePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _PowerIcePainter oldDelegate) => false;
}

class _WinterBackgroundPainter extends CustomPainter {
  const _WinterBackgroundPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 576;
    final shurikenCenters = [
      Offset(size.width * 0.21, size.height * 0.34),
      Offset(size.width * 0.91, size.height * 0.50),
      Offset(size.width * 0.07, size.height * 0.57),
      Offset(size.width * 0.78, size.height * 0.68),
      Offset(size.width * 0.22, size.height * 0.79),
    ];
    for (var i = 0; i < shurikenCenters.length; i++) {
      _drawShuriken(
        canvas,
        shurikenCenters[i],
        size.width * (i == 1 ? 0.09 : 0.075),
        i.isEven ? 0.56 : -0.38,
      );
    }

    final snowflakes = [
      Offset(size.width * 0.11, size.height * 0.31),
      Offset(size.width * 0.67, size.height * 0.30),
      Offset(size.width * 0.94, size.height * 0.41),
      Offset(size.width * 0.12, size.height * 0.65),
      Offset(size.width * 0.86, size.height * 0.74),
      Offset(size.width * 0.53, size.height * 0.76),
      Offset(size.width * 0.36, size.height * 0.44),
    ];
    for (var index = 0; index < snowflakes.length; index++) {
      _drawSnowflake(
        canvas,
        snowflakes[index],
        (index.isEven ? 7 : 4.5) * scale,
        Colors.white.withValues(alpha: index.isEven ? 0.22 : 0.13),
      );
    }

    final dots = [
      Offset(size.width * 0.09, size.height * 0.40),
      Offset(size.width * 0.84, size.height * 0.31),
      Offset(size.width * 0.50, size.height * 0.25),
      Offset(size.width * 0.21, size.height * 0.72),
      Offset(size.width * 0.91, size.height * 0.60),
    ];
    for (final point in dots) {
      canvas.drawCircle(
        point,
        1.5 * scale,
        Paint()..color = Colors.white.withValues(alpha: 0.24),
      );
    }
  }

  void _drawShuriken(Canvas canvas, Offset center, double radius, double angle) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    final path = Path()
      ..moveTo(0, -radius)
      ..lineTo(radius * 0.32, -radius * 0.28)
      ..lineTo(radius, -radius * 0.12)
      ..lineTo(radius * 0.34, radius * 0.30)
      ..lineTo(0, radius)
      ..lineTo(-radius * 0.34, radius * 0.30)
      ..lineTo(-radius, radius * 0.12)
      ..lineTo(-radius * 0.32, -radius * 0.28)
      ..close();
    canvas.drawPath(
      path,
      Paint()..color = const Color(0xFF242033).withValues(alpha: 0.52),
    );
    canvas.drawCircle(
      Offset.zero,
      radius * 0.16,
      Paint()..color = SumiColors.background,
    );
    canvas.restore();
  }

  void _drawSnowflake(
    Canvas canvas,
    Offset center,
    double radius,
    Color color,
  ) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.45 * (radius / 7)
      ..strokeCap = StrokeCap.round;
    for (var index = 0; index < 3; index++) {
      final angle = math.pi * index / 3;
      final delta = Offset(math.cos(angle), math.sin(angle)) * radius;
      canvas.drawLine(center - delta, center + delta, paint);
      final endA = center + delta;
      final branchA = delta * -0.22;
      final normal = Offset(-delta.dy, delta.dx) * 0.18;
      canvas.drawLine(endA, endA + branchA + normal, paint);
      canvas.drawLine(endA, endA + branchA - normal, paint);
      final endB = center - delta;
      canvas.drawLine(endB, endB - branchA + normal, paint);
      canvas.drawLine(endB, endB - branchA - normal, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WinterBackgroundPainter oldDelegate) => false;
}

class _SnowBottomPainter extends CustomPainter {
  const _SnowBottomPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 576;
    final top = size.height - 36 * scale;
    final path = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, top + 8 * scale)
      ..cubicTo(
        size.width * 0.12,
        top - 8 * scale,
        size.width * 0.20,
        top + 15 * scale,
        size.width * 0.34,
        top + 4 * scale,
      )
      ..cubicTo(
        size.width * 0.50,
        top - 7 * scale,
        size.width * 0.65,
        top + 13 * scale,
        size.width * 0.77,
        top + 1 * scale,
      )
      ..cubicTo(
        size.width * 0.88,
        top - 7 * scale,
        size.width * 0.93,
        top + 8 * scale,
        size.width,
        top - 1 * scale,
      )
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFCAC5F4),
            Color(0xFFF3F0FF),
            Color(0xFFB3A7E5),
          ],
        ).createShader(
          Rect.fromLTWH(0, top - 10 * scale, size.width, 46 * scale),
        ),
    );
    final highlight = Path()
      ..moveTo(0, top + 8 * scale)
      ..cubicTo(
        size.width * 0.12,
        top - 8 * scale,
        size.width * 0.20,
        top + 15 * scale,
        size.width * 0.34,
        top + 4 * scale,
      )
      ..cubicTo(
        size.width * 0.50,
        top - 7 * scale,
        size.width * 0.65,
        top + 13 * scale,
        size.width * 0.77,
        top + 1 * scale,
      )
      ..cubicTo(
        size.width * 0.88,
        top - 7 * scale,
        size.width * 0.93,
        top + 8 * scale,
        size.width,
        top - 1 * scale,
      );
    canvas.drawPath(
      highlight,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.78)
        ..strokeWidth = 2 * scale
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _SnowBottomPainter oldDelegate) => false;
}
String _formatServerAddress(SumiServer server) {
  final host = server.host.contains(':') ? '[${server.host}]' : server.host;
  return '$host:${server.port}';
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes Б';
  const units = ['КБ', 'МБ', 'ГБ', 'ТБ'];
  var value = bytes.toDouble();
  var unit = -1;
  do {
    value /= 1024;
    unit++;
  } while (value >= 1024 && unit < units.length - 1);
  return '${value.toStringAsFixed(value >= 10 ? 0 : 1)} ${units[unit]}';
}

String _formatDate(DateTime date) {
  final local = date.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  final year = local.year.toString();
  return '$day.$month.$year';
}

String _formatDateTime(DateTime date) {
  final local = date.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '$day.$month $hour:$minute';
}
);

  @override
  void initState() {
    super.initState();
    _rebuildSpans();
  }

  @override
  void didUpdateWidget(covariant _AnnouncementText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text ||
        oldWidget.baseColor != widget.baseColor) {
      _rebuildSpans();
    }
  }

  void _rebuildSpans() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();

    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in _linkPattern.allMatches(widget.text)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: widget.text.substring(cursor, match.start)));
      }

      final raw = match.group(0)!;
      final link = raw.replaceFirst(_trailingPunctuation, '');
      if (link.isEmpty) {
        spans.add(TextSpan(text: raw));
        cursor = match.end;
        continue;
      }

      final recognizer = TapGestureRecognizer()
        ..onTap = () {
          final url = link.startsWith('@')
              ? 'https://t.me/\${link.substring(1)}'
              : link;
          unawaited(_openProviderLink(context, url, 'объявления'));
        };
      _recognizers.add(recognizer);
      spans.add(
        TextSpan(
          text: link,
          style: const TextStyle(
            color: SumiColors.primaryGlow,
            decoration: TextDecoration.underline,
            decorationColor: SumiColors.primaryGlow,
          ),
          recognizer: recognizer,
        ),
      );
      if (link.length < raw.length) {
        spans.add(TextSpan(text: raw.substring(link.length)));
      }
      cursor = match.end;
    }

    if (cursor < widget.text.length) {
      spans.add(TextSpan(text: widget.text.substring(cursor)));
    }
    _spans = spans;
  }

  @override
  void dispose() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(children: _spans),
      style: TextStyle(
        color: widget.baseColor,
        fontSize: 12,
        height: 1.4,
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        color: SumiColors.textMuted,
        fontSize: 10,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.1,
      ),
    );
  }
}

class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 38,
        height: 4,
        decoration: BoxDecoration(
          color: SumiColors.textMuted,
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onDismiss});

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 9, 6, 9),
      decoration: BoxDecoration(
        color: SumiColors.error.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: SumiColors.error.withValues(alpha: 0.24),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline_rounded,
            color: SumiColors.error,
            size: 18,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: SumiColors.textPrimary,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Закрыть',
            onPressed: onDismiss,
            icon: const Icon(Icons.close, size: 17),
          ),
        ],
      ),
    );
  }
}

class _InitializationFailure extends StatelessWidget {
  const _InitializationFailure({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SumiColors.background,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SumiLogo(),
                const SizedBox(height: 24),
                const Text(
                  'Не удалось запустить Sumi',
                  style: TextStyle(
                    color: SumiColors.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 10),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: SumiColors.textSecondary,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: onRetry,
                  style: FilledButton.styleFrom(
                    backgroundColor: SumiColors.primary,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Повторить'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CountryInfo {
  const _CountryInfo(this.code, this.name, this.shortName);

  final String code;
  final String name;
  final String shortName;
}

_CountryInfo _countryForServer(SumiServer server) {
  final candidate = '${server.name} ${server.host}'.toLowerCase();
  const countries = <String, _CountryInfo>{
    'fi': _CountryInfo('fi', 'Финляндия', 'Финляндия'),
    'se': _CountryInfo('se', 'Швеция', 'Швеция'),
    'nl': _CountryInfo('nl', 'Нидерланды', 'Нидерланды'),
    'de': _CountryInfo('de', 'Германия', 'Германия'),
    'pl': _CountryInfo('pl', 'Польша', 'Польша'),
    'fr': _CountryInfo('fr', 'Франция', 'Франция'),
    'gb': _CountryInfo('gb', 'Великобритания', 'Британия'),
    'uk': _CountryInfo('gb', 'Великобритания', 'Британия'),
    'us': _CountryInfo('us', 'США', 'США'),
    'ru': _CountryInfo('ru', 'Россия', 'Россия'),
    'tr': _CountryInfo('tr', 'Турция', 'Турция'),
    'ch': _CountryInfo('ch', 'Швейцария', 'Швейцария'),
    'at': _CountryInfo('at', 'Австрия', 'Австрия'),
    'cz': _CountryInfo('cz', 'Чехия', 'Чехия'),
    'ee': _CountryInfo('ee', 'Эстония', 'Эстония'),
    'lv': _CountryInfo('lv', 'Латвия', 'Латвия'),
    'lt': _CountryInfo('lt', 'Литва', 'Литва'),
    'es': _CountryInfo('es', 'Испания', 'Испания'),
    'it': _CountryInfo('it', 'Италия', 'Италия'),
  };

  const names = <String, String>{
    'финлянд': 'fi',
    'finland': 'fi',
    'швец': 'se',
    'sweden': 'se',
    'нидерланд': 'nl',
    'голланд': 'nl',
    'netherlands': 'nl',
    'holland': 'nl',
    'герман': 'de',
    'germany': 'de',
    'польш': 'pl',
    'poland': 'pl',
    'франц': 'fr',
    'france': 'fr',
    'британ': 'gb',
    'england': 'gb',
    'united kingdom': 'gb',
    'usa': 'us',
    'united states': 'us',
    'сша': 'us',
    'росси': 'ru',
    'russia': 'ru',
    'турци': 'tr',
    'turkey': 'tr',
    'швейцар': 'ch',
    'switzerland': 'ch',
    'австри': 'at',
    'austria': 'at',
    'чех': 'cz',
    'czech': 'cz',
    'эстон': 'ee',
    'estonia': 'ee',
    'латви': 'lv',
    'latvia': 'lv',
    'литв': 'lt',
    'lithuania': 'lt',
    'испани': 'es',
    'spain': 'es',
    'итали': 'it',
    'italy': 'it',
  };
  for (final entry in names.entries) {
    if (candidate.contains(entry.key)) return countries[entry.value]!;
  }
  for (final entry in countries.entries) {
    if (server.host.toLowerCase().endsWith('.${entry.key}')) {
      return entry.value;
    }
  }
  return _CountryInfo('xx', server.name, server.name);
}

class _CountryFlag extends StatelessWidget {
  const _CountryFlag({required this.country, required this.size});

  final _CountryInfo country;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _CountryFlagPainter(country.code),
      ),
    );
  }
}

class _CountryFlagPainter extends CustomPainter {
  const _CountryFlagPainter(this.code);

  final String code;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final circle = Path()..addOval(bounds);
    canvas.save();
    canvas.clipPath(circle);

    void rect(Color color, Rect rect) {
      canvas.drawRect(rect, Paint()..color = color);
    }

    switch (code) {
      case 'fi':
        rect(Colors.white, bounds);
        rect(
          const Color(0xFF1766A5),
          Rect.fromLTWH(size.width * 0.29, 0, size.width * 0.13, size.height),
        );
        rect(
          const Color(0xFF1766A5),
          Rect.fromLTWH(0, size.height * 0.42, size.width, size.height * 0.15),
        );
        break;
      case 'se':
        rect(const Color(0xFF006AA7), bounds);
        rect(
          const Color(0xFFFECC00),
          Rect.fromLTWH(size.width * 0.31, 0, size.width * 0.12, size.height),
        );
        rect(
          const Color(0xFFFECC00),
          Rect.fromLTWH(0, size.height * 0.43, size.width, size.height * 0.13),
        );
        break;
      case 'nl':
        rect(const Color(0xFFAE1C28), bounds);
        rect(
          Colors.white,
          Rect.fromLTWH(0, size.height / 3, size.width, size.height / 3),
        );
        rect(
          const Color(0xFF21468B),
          Rect.fromLTWH(0, size.height * 2 / 3, size.width, size.height / 3),
        );
        break;
      case 'de':
        rect(const Color(0xFF171717), bounds);
        rect(
          const Color(0xFFDD0000),
          Rect.fromLTWH(0, size.height / 3, size.width, size.height / 3),
        );
        rect(
          const Color(0xFFFFCE00),
          Rect.fromLTWH(0, size.height * 2 / 3, size.width, size.height / 3),
        );
        break;
      case 'pl':
        rect(Colors.white, bounds);
        rect(
          const Color(0xFFDC143C),
          Rect.fromLTWH(0, size.height / 2, size.width, size.height / 2),
        );
        break;
      case 'fr':
        rect(const Color(0xFFED2939), bounds);
        rect(
          Colors.white,
          Rect.fromLTWH(size.width / 3, 0, size.width / 3, size.height),
        );
        rect(
          const Color(0xFF002395),
          Rect.fromLTWH(0, 0, size.width / 3, size.height),
        );
        break;
      case 'gb':
        rect(const Color(0xFF012169), bounds);
        final white = Paint()
          ..color = Colors.white
          ..strokeWidth = size.width * 0.23
          ..strokeCap = StrokeCap.square;
        canvas.drawLine(
          Offset(size.width * 0.12, size.height * 0.12),
          Offset(size.width * 0.88, size.height * 0.88),
          white,
        );
        canvas.drawLine(
          Offset(size.width * 0.88, size.height * 0.12),
          Offset(size.width * 0.12, size.height * 0.88),
          white,
        );
        final red = Paint()
          ..color = const Color(0xFFC8102E)
          ..strokeWidth = size.width * 0.09
          ..strokeCap = StrokeCap.square;
        canvas.drawLine(
          Offset(size.width * 0.12, size.height * 0.12),
          Offset(size.width * 0.88, size.height * 0.88),
          red,
        );
        canvas.drawLine(
          Offset(size.width * 0.88, size.height * 0.12),
          Offset(size.width * 0.12, size.height * 0.88),
          red,
        );
        rect(
          Colors.white,
          Rect.fromLTWH(size.width * 0.42, 0, size.width * 0.16, size.height),
        );
        rect(
          Colors.white,
          Rect.fromLTWH(0, size.height * 0.42, size.width, size.height * 0.16),
        );
        rect(
          const Color(0xFFC8102E),
          Rect.fromLTWH(size.width * 0.455, 0, size.width * 0.09, size.height),
        );
        rect(
          const Color(0xFFC8102E),
          Rect.fromLTWH(0, size.height * 0.455, size.width, size.height * 0.09),
        );
        break;
      case 'us':
        rect(Colors.white, bounds);
        for (var i = 0; i < 7; i++) {
          rect(
            const Color(0xFFB22234),
            Rect.fromLTWH(
              0,
              size.height * i / 7,
              size.width,
              size.height / 13,
            ),
          );
        }
        rect(
          const Color(0xFF3C3B6E),
          Rect.fromLTWH(0, 0, size.width * 0.48, size.height * 0.55),
        );
        break;
      case 'ru':
        rect(Colors.white, bounds);
        rect(
          const Color(0xFF0039A6),
          Rect.fromLTWH(0, size.height / 3, size.width, size.height / 3),
        );
        rect(
          const Color(0xFFD52B1E),
          Rect.fromLTWH(0, size.height * 2 / 3, size.width, size.height / 3),
        );
        break;
      case 'tr':
        rect(const Color(0xFFE30A17), bounds);
        canvas.drawCircle(
          Offset(size.width * 0.44, size.height * 0.5),
          size.width * 0.25,
          Paint()..color = Colors.white,
        );
        canvas.drawCircle(
          Offset(size.width * 0.51, size.height * 0.5),
          size.width * 0.20,
          Paint()..color = const Color(0xFFE30A17),
        );
        canvas.drawCircle(
          Offset(size.width * 0.67, size.height * 0.5),
          size.width * 0.06,
          Paint()..color = Colors.white,
        );
        break;
      case 'ch':
        rect(const Color(0xFFD52B1E), bounds);
        rect(
          Colors.white,
          Rect.fromLTWH(size.width * 0.42, size.height * 0.22, size.width * 0.16, size.height * 0.56),
        );
        rect(
          Colors.white,
          Rect.fromLTWH(size.width * 0.22, size.height * 0.42, size.width * 0.56, size.height * 0.16),
        );
        break;
      case 'at':
        rect(const Color(0xFFED2939), bounds);
        rect(
          Colors.white,
          Rect.fromLTWH(0, size.height / 3, size.width, size.height / 3),
        );
        break;
      case 'cz':
        rect(Colors.white, bounds);
        rect(
          const Color(0xFFD7141A),
          Rect.fromLTWH(0, size.height / 2, size.width, size.height / 2),
        );
        final triangle = Path()
          ..moveTo(0, 0)
          ..lineTo(size.width * 0.58, size.height * 0.5)
          ..lineTo(0, size.height)
          ..close();
        canvas.drawPath(triangle, Paint()..color = const Color(0xFF11457E));
        break;
      case 'ee':
        rect(Colors.white, bounds);
        rect(
          const Color(0xFF4891D9),
          Rect.fromLTWH(0, 0, size.width, size.height / 3),
        );
        rect(
          Colors.black,
          Rect.fromLTWH(0, size.height / 3, size.width, size.height / 3),
        );
        break;
      case 'lv':
        rect(const Color(0xFF9E3039), bounds);
        rect(
          Colors.white,
          Rect.fromLTWH(0, size.height * 0.42, size.width, size.height * 0.16),
        );
        break;
      case 'lt':
        rect(const Color(0xFFC1272D), bounds);
        rect(
          Colors.white,
          Rect.fromLTWH(0, size.height / 3, size.width, size.height / 3),
        );
        rect(
          const Color(0xFFFFC72C),
          Rect.fromLTWH(0, 0, size.width, size.height / 3),
        );
        break;
      case 'es':
        rect(const Color(0xFFAA151B), bounds);
        rect(
          const Color(0xFFF1BF00),
          Rect.fromLTWH(0, size.height * 0.25, size.width, size.height * 0.5),
        );
        break;
      case 'it':
        rect(const Color(0xFFCE2B37), bounds);
        rect(
          Colors.white,
          Rect.fromLTWH(size.width / 3, 0, size.width / 3, size.height),
        );
        rect(
          const Color(0xFF009246),
          Rect.fromLTWH(0, 0, size.width / 3, size.height),
        );
        break;
      default:
        rect(const Color(0xFF393347), bounds);
        canvas.drawCircle(
          Offset(size.width / 2, size.height / 2),
          size.width * 0.27,
          Paint()
            ..color = SumiColors.textSecondary
            ..style = PaintingStyle.stroke
            ..strokeWidth = size.width * 0.055,
        );
        canvas.drawLine(
          Offset(size.width * 0.23, size.height / 2),
          Offset(size.width * 0.77, size.height / 2),
          Paint()
            ..color = SumiColors.textSecondary
            ..strokeWidth = size.width * 0.045,
        );
    }

    canvas.restore();
    canvas.drawCircle(
      Offset(size.width / 2, size.height / 2),
      size.width / 2 - 0.6,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.34)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(covariant _CountryFlagPainter oldDelegate) =>
      oldDelegate.code != code;
}

class _IceCardPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.height / 106;
    final path = Path()
      ..moveTo(12 * scale, 3 * scale)
      ..cubicTo(
        size.width * 0.16, 0,
        size.width * 0.18, 7 * scale,
        size.width * 0.29, 4 * scale,
      )
      ..cubicTo(
        size.width * 0.42, 0,
        size.width * 0.45, 8 * scale,
        size.width * 0.57, 4 * scale,
      )
      ..cubicTo(
        size.width * 0.72, 0,
        size.width * 0.77, 8 * scale,
        size.width - 12 * scale, 3 * scale,
      );
    canvas.drawPath(
      path,
      Paint()
        ..color = SumiColors.ice
        ..strokeWidth = 4 * scale
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );
    canvas.drawCircle(
      Offset(size.width * 0.20, 5 * scale),
      3 * scale,
      Paint()..color = Colors.white.withValues(alpha: 0.75),
    );
    canvas.drawCircle(
      Offset(size.width * 0.74, 4 * scale),
      2.3 * scale,
      Paint()..color = SumiColors.iceGlow,
    );
  }

  @override
  bool shouldRepaint(covariant _IceCardPainter oldDelegate) => false;
}

class _PowerIcePainter extends CustomPainter {
  const _PowerIcePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 230;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 2 * scale;
    final ringRect = Rect.fromCircle(center: center, radius: radius - scale);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2 * scale,
    );
    canvas.drawArc(
      ringRect,
      math.pi * 1.08,
      math.pi * 0.84,
      false,
      Paint()
        ..color = SumiColors.ice
        ..strokeWidth = 7 * scale
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );
    for (final point in [
      Offset(size.width * 0.18, size.height * 0.24),
      Offset(size.width * 0.82, size.height * 0.23),
      Offset(size.width * 0.76, size.height * 0.29),
    ]) {
      canvas.drawCircle(
        point,
        4.2 * scale,
        Paint()..color = Colors.white.withValues(alpha: 0.86),
      );
    }
    final flakePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.8)
      ..strokeWidth = 1.3 * scale
      ..strokeCap = StrokeCap.round;
    final flake = Offset(size.width * 0.78, size.height * 0.28);
    canvas.drawLine(
      flake.translate(-4 * scale, 0),
      flake.translate(4 * scale, 0),
      flakePaint,
    );
    canvas.drawLine(
      flake.translate(0, -4 * scale),
      flake.translate(0, 4 * scale),
      flakePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _PowerIcePainter oldDelegate) => false;
}

class _WinterBackgroundPainter extends CustomPainter {
  const _WinterBackgroundPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 576;
    final shurikenCenters = [
      Offset(size.width * 0.21, size.height * 0.34),
      Offset(size.width * 0.91, size.height * 0.50),
      Offset(size.width * 0.07, size.height * 0.57),
      Offset(size.width * 0.78, size.height * 0.68),
      Offset(size.width * 0.22, size.height * 0.79),
    ];
    for (var i = 0; i < shurikenCenters.length; i++) {
      _drawShuriken(
        canvas,
        shurikenCenters[i],
        size.width * (i == 1 ? 0.09 : 0.075),
        i.isEven ? 0.56 : -0.38,
      );
    }

    final snowflakes = [
      Offset(size.width * 0.11, size.height * 0.31),
      Offset(size.width * 0.67, size.height * 0.30),
      Offset(size.width * 0.94, size.height * 0.41),
      Offset(size.width * 0.12, size.height * 0.65),
      Offset(size.width * 0.86, size.height * 0.74),
      Offset(size.width * 0.53, size.height * 0.76),
      Offset(size.width * 0.36, size.height * 0.44),
    ];
    for (var index = 0; index < snowflakes.length; index++) {
      _drawSnowflake(
        canvas,
        snowflakes[index],
        (index.isEven ? 7 : 4.5) * scale,
        Colors.white.withValues(alpha: index.isEven ? 0.22 : 0.13),
      );
    }

    final dots = [
      Offset(size.width * 0.09, size.height * 0.40),
      Offset(size.width * 0.84, size.height * 0.31),
      Offset(size.width * 0.50, size.height * 0.25),
      Offset(size.width * 0.21, size.height * 0.72),
      Offset(size.width * 0.91, size.height * 0.60),
    ];
    for (final point in dots) {
      canvas.drawCircle(
        point,
        1.5 * scale,
        Paint()..color = Colors.white.withValues(alpha: 0.24),
      );
    }
  }

  void _drawShuriken(Canvas canvas, Offset center, double radius, double angle) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    final path = Path()
      ..moveTo(0, -radius)
      ..lineTo(radius * 0.32, -radius * 0.28)
      ..lineTo(radius, -radius * 0.12)
      ..lineTo(radius * 0.34, radius * 0.30)
      ..lineTo(0, radius)
      ..lineTo(-radius * 0.34, radius * 0.30)
      ..lineTo(-radius, radius * 0.12)
      ..lineTo(-radius * 0.32, -radius * 0.28)
      ..close();
    canvas.drawPath(
      path,
      Paint()..color = const Color(0xFF242033).withValues(alpha: 0.52),
    );
    canvas.drawCircle(
      Offset.zero,
      radius * 0.16,
      Paint()..color = SumiColors.background,
    );
    canvas.restore();
  }

  void _drawSnowflake(
    Canvas canvas,
    Offset center,
    double radius,
    Color color,
  ) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.45 * (radius / 7)
      ..strokeCap = StrokeCap.round;
    for (var index = 0; index < 3; index++) {
      final angle = math.pi * index / 3;
      final delta = Offset(math.cos(angle), math.sin(angle)) * radius;
      canvas.drawLine(center - delta, center + delta, paint);
      final endA = center + delta;
      final branchA = delta * -0.22;
      final normal = Offset(-delta.dy, delta.dx) * 0.18;
      canvas.drawLine(endA, endA + branchA + normal, paint);
      canvas.drawLine(endA, endA + branchA - normal, paint);
      final endB = center - delta;
      canvas.drawLine(endB, endB - branchA + normal, paint);
      canvas.drawLine(endB, endB - branchA - normal, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WinterBackgroundPainter oldDelegate) => false;
}

class _SnowBottomPainter extends CustomPainter {
  const _SnowBottomPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 576;
    final top = size.height - 36 * scale;
    final path = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, top + 8 * scale)
      ..cubicTo(
        size.width * 0.12,
        top - 8 * scale,
        size.width * 0.20,
        top + 15 * scale,
        size.width * 0.34,
        top + 4 * scale,
      )
      ..cubicTo(
        size.width * 0.50,
        top - 7 * scale,
        size.width * 0.65,
        top + 13 * scale,
        size.width * 0.77,
        top + 1 * scale,
      )
      ..cubicTo(
        size.width * 0.88,
        top - 7 * scale,
        size.width * 0.93,
        top + 8 * scale,
        size.width,
        top - 1 * scale,
      )
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFCAC5F4),
            Color(0xFFF3F0FF),
            Color(0xFFB3A7E5),
          ],
        ).createShader(
          Rect.fromLTWH(0, top - 10 * scale, size.width, 46 * scale),
        ),
    );
    final highlight = Path()
      ..moveTo(0, top + 8 * scale)
      ..cubicTo(
        size.width * 0.12,
        top - 8 * scale,
        size.width * 0.20,
        top + 15 * scale,
        size.width * 0.34,
        top + 4 * scale,
      )
      ..cubicTo(
        size.width * 0.50,
        top - 7 * scale,
        size.width * 0.65,
        top + 13 * scale,
        size.width * 0.77,
        top + 1 * scale,
      )
      ..cubicTo(
        size.width * 0.88,
        top - 7 * scale,
        size.width * 0.93,
        top + 8 * scale,
        size.width,
        top - 1 * scale,
      );
    canvas.drawPath(
      highlight,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.78)
        ..strokeWidth = 2 * scale
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _SnowBottomPainter oldDelegate) => false;
}
String _formatServerAddress(SumiServer server) {
  final host = server.host.contains(':') ? '[${server.host}]' : server.host;
  return '$host:${server.port}';
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes Б';
  const units = ['КБ', 'МБ', 'ГБ', 'ТБ'];
  var value = bytes.toDouble();
  var unit = -1;
  do {
    value /= 1024;
    unit++;
  } while (value >= 1024 && unit < units.length - 1);
  return '${value.toStringAsFixed(value >= 10 ? 0 : 1)} ${units[unit]}';
}

String _formatDate(DateTime date) {
  final local = date.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  final year = local.year.toString();
  return '$day.$month.$year';
}

String _formatDateTime(DateTime date) {
  final local = date.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '$day.$month $hour:$minute';
}
