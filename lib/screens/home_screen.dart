import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/sumi_server.dart';
import '../services/sumi_controller.dart';
import '../theme/sumi_colors.dart';
import '../widgets/sumi_logo.dart';
import 'settings_screen.dart';

class SumiHomeScreen extends StatefulWidget {
  const SumiHomeScreen({super.key, required this.controller});

  final SumiController controller;

  @override
  State<SumiHomeScreen> createState() => _SumiHomeScreenState();
}

class _SumiHomeScreenState extends State<SumiHomeScreen> {
  SumiController get controller => widget.controller;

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
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(22, 12, 22, 28),
                  child: Column(
                    children: [
                      _Header(
                        onSettings: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  SettingsScreen(controller: controller),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 28),
                      _ServerSelector(
                        server: server,
                        count: controller.servers.length,
                        onTap: _openServerPicker,
                      ),
                      const SizedBox(height: 36),
                      _PowerButton(
                        connected: controller.connected,
                        busy: controller.busy || controller.transitioning,
                        onTap: controller.toggleConnection,
                      ),
                      const SizedBox(height: 22),
                      _ConnectionStatus(controller: controller),
                      const SizedBox(height: 8),
                      if (controller.connected) ...[
                        Text(
                          _formatDuration(controller.connectionDuration),
                          style: const TextStyle(
                            color: SumiColors.textPrimary,
                            fontSize: 40,
                            height: 1.1,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -1.2,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Время подключения',
                          style: TextStyle(
                            color: SumiColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 22),
                        _TrafficSummary(
                          uploadBps: controller.trafficStats.uplinkBps,
                          downloadBps: controller.trafficStats.downlinkBps,
                        ),
                      ] else ...[
                        Text(
                          controller.connecting
                              ? 'Устанавливаем защищённое соединение'
                              : controller.disconnecting
                                  ? 'Завершаем соединение'
                                  : server == null
                                      ? 'Добавьте ключ, чтобы начать'
                                      : 'Нажмите кнопку, чтобы включить VPN',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: SumiColors.textSecondary,
                            fontSize: 13,
                            height: 1.5,
                          ),
                        ),
                      ],
                      if (controller.lastError != null) ...[
                        const SizedBox(height: 22),
                        _ErrorBanner(
                          message: controller.lastError!,
                          onDismiss: controller.clearError,
                        ),
                      ],
                      const SizedBox(height: 28),
                      _ImportButton(
                        enabled: !controller.busy && !controller.transitioning,
                        onPressed: _openImportSheet,
                      ),
                    ],
                  ),
                ),
              ),
            ),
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
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: SumiColors.divider,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              const Text(
                'Добавить ключ',
                style: TextStyle(
                  color: SumiColors.textPrimary,
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Вставьте VLESS-ссылку или HTTPS-ссылку подписки.',
                style: TextStyle(
                  color: SumiColors.textSecondary,
                  height: 1.45,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: input,
                minLines: 3,
                maxLines: 7,
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.multiline,
                style: const TextStyle(
                  color: SumiColors.textPrimary,
                  fontSize: 13,
                ),
                decoration: const InputDecoration(
                  hintText: 'vless://… или UUID@server:port…',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: () async {
                      final data = await Clipboard.getData('text/plain');
                      if (data?.text != null) input.text = data!.text!;
                    },
                    icon: const Icon(Icons.content_paste_rounded, size: 18),
                    label: const Text('Вставить'),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () async {
                      final value = input.text;
                      if (value.trim().isEmpty) return;
                      Navigator.of(sheetContext).pop();
                      try {
                        final count = await controller.importText(value);
                        if (!mounted) return;
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              count == 0
                                  ? 'Эти серверы уже добавлены.'
                                  : 'Добавлено серверов: $count',
                            ),
                          ),
                        );
                      } catch (_) {
                        // The home screen displays the controller's error banner.
                      }
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: SumiColors.primary,
                      foregroundColor: const Color(0xFF031522),
                      minimumSize: const Size(104, 46),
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
    if (controller.servers.isEmpty) {
      await _openImportSheet();
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: SumiColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final servers = controller.servers;
            return Padding(
              padding: EdgeInsets.fromLTRB(
                18,
                18,
                18,
                MediaQuery.of(sheetContext).viewInsets.bottom + 16,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: SumiColors.divider,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Серверы',
                      style: TextStyle(
                        color: SumiColors.textPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      servers.isEmpty
                          ? 'Сохранённых серверов пока нет.'
                          : 'Выберите сервер для подключения.',
                      style: const TextStyle(
                        color: SumiColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (servers.isNotEmpty)
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: servers.length,
                        separatorBuilder: (_, __) => const Divider(
                          color: SumiColors.divider,
                          height: 1,
                        ),
                        itemBuilder: (context, index) {
                          final server = servers[index];
                          final selected =
                              server.id == controller.selectedServer?.id;

                          return ListTile(
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 2),
                            leading: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: SumiColors.surfaceRaised,
                                borderRadius: BorderRadius.circular(13),
                              ),
                              child: Icon(
                                Icons.public_rounded,
                                color: selected
                                    ? SumiColors.accent
                                    : SumiColors.primary,
                                size: 20,
                              ),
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
                              _formatServerAddress(server),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: SumiColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  selected
                                      ? Icons.check_circle_rounded
                                      : Icons.circle_outlined,
                                  color: selected
                                      ? SumiColors.accent
                                      : SumiColors.textSecondary,
                                  size: 19,
                                ),
                                PopupMenuButton<String>(
                                  enabled: !controller.busy && !controller.transitioning,
                                  tooltip: 'Действия с сервером',
                                  icon: const Icon(
                                    Icons.more_horiz_rounded,
                                    color: SumiColors.textSecondary,
                                  ),
                                  color: SumiColors.surfaceRaised,
                                  onSelected: (action) async {
                                    if (action != 'remove') return;
                                    final confirmed = await showDialog<bool>(
                                          context: context,
                                          builder: (dialogContext) =>
                                              AlertDialog(
                                            backgroundColor:
                                                SumiColors.surfaceRaised,
                                            title: const Text('Удалить сервер?'),
                                            content: Text(
                                              selected
                                                  ? 'Текущий сервер будет удалён, VPN-подключение остановится.'
                                                  : 'Сервер «${server.name}» будет удалён с устройства.',
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed: () => Navigator.pop(
                                                  dialogContext,
                                                  false,
                                                ),
                                                child: const Text('Отмена'),
                                              ),
                                              FilledButton(
                                                onPressed: () => Navigator.pop(
                                                  dialogContext,
                                                  true,
                                                ),
                                                style: FilledButton.styleFrom(
                                                  backgroundColor:
                                                      SumiColors.error,
                                                  foregroundColor: Colors.white,
                                                ),
                                                child: const Text('Удалить'),
                                              ),
                                            ],
                                          ),
                                        ) ??
                                        false;
                                    if (!confirmed) return;

                                    final removed = await controller
                                        .removeServer(server.id);
                                    if (!sheetContext.mounted) return;
                                    setSheetState(() {});
                                    if (removed && mounted) {
                                      messenger.showSnackBar(
                                        const SnackBar(
                                          content: Text('Сервер удалён.'),
                                        ),
                                      );
                                    }
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem<String>(
                                      value: 'remove',
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.delete_outline_rounded,
                                            color: SumiColors.error,
                                            size: 18,
                                          ),
                                          SizedBox(width: 10),
                                          Text('Удалить'),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            onTap: controller.busy || controller.transitioning
                                ? null
                                : () async {
                                    if (selected) {
                                      Navigator.of(sheetContext).pop();
                                      return;
                                    }

                                    if (controller.connected) {
                                      final confirmed =
                                          await showDialog<bool>(
                                                context: context,
                                                builder: (dialogContext) =>
                                                    AlertDialog(
                                                  backgroundColor:
                                                      SumiColors.surfaceRaised,
                                                  title: const Text(
                                                    'Сменить сервер?',
                                                  ),
                                                  content: const Text(
                                                    'Текущее VPN-подключение будет остановлено.',
                                                  ),
                                                  actions: [
                                                    TextButton(
                                                      onPressed: () =>
                                                          Navigator.pop(
                                                        dialogContext,
                                                        false,
                                                      ),
                                                      child:
                                                          const Text('Отмена'),
                                                    ),
                                                    FilledButton(
                                                      onPressed: () =>
                                                          Navigator.pop(
                                                        dialogContext,
                                                        true,
                                                      ),
                                                      child: const Text(
                                                        'Продолжить',
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ) ??
                                              false;
                                      if (!confirmed) return;
                                    }

                                    final changed = await controller
                                        .selectServer(server.id);
                                    if (!sheetContext.mounted) return;
                                    if (changed) {
                                      Navigator.of(sheetContext).pop();
                                      messenger.showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Выбран сервер: ${server.name}',
                                          ),
                                        ),
                                      );
                                    }
                                  },
                          );
                        },
                      ),
                    )
                  else
                    const SizedBox(height: 12),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: controller.busy || controller.transitioning
                          ? null
                          : () {
                              Navigator.of(sheetContext).pop();
                              _openImportSheet();
                            },
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Добавить сервер'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: SumiColors.primary,
                        side: const BorderSide(color: SumiColors.divider),
                        minimumSize: const Size.fromHeight(48),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onSettings});

  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 54,
      child: Stack(
        alignment: Alignment.center,
        children: [
          const Center(child: SumiLogo()),
          Align(
            alignment: Alignment.centerRight,
            child: IconButton(
              tooltip: 'Настройки',
              onPressed: onSettings,
              icon: const Icon(
                Icons.settings_outlined,
                color: SumiColors.textPrimary,
                size: 23,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _formatServerAddress(SumiServer server) {
  final host = server.host.contains(':') ? '[${server.host}]' : server.host;
  return '$host:${server.port}';
}

String _serverCountLabel(int count) {
  final lastTwo = count % 100;
  final lastDigit = count % 10;
  final noun = lastTwo >= 11 && lastTwo <= 14
      ? 'серверов'
      : lastDigit == 1
          ? 'сервер'
          : lastDigit >= 2 && lastDigit <= 4
              ? 'сервера'
              : 'серверов';
  return '$count $noun';
}

class _ServerSelector extends StatelessWidget {
  const _ServerSelector({
    required this.server,
    required this.count,
    required this.onTap,
  });

  final SumiServer? server;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: SumiColors.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          constraints: const BoxConstraints(minHeight: 82),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: SumiColors.divider),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: SumiColors.surfaceRaised,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  server == null
                      ? Icons.add_link_rounded
                      : Icons.public_rounded,
                  color: SumiColors.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      server?.name ?? 'Выбрать сервер',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: SumiColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      server == null
                          ? 'Добавьте VLESS-ключ'
                          : '${_formatServerAddress(server!)} · ${_serverCountLabel(count)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: SumiColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.chevron_right_rounded,
                color: SumiColors.textSecondary,
                size: 23,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PowerButton extends StatelessWidget {
  const _PowerButton({
    required this.connected,
    required this.busy,
    required this.onTap,
  });

  final bool connected;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: connected ? 1 : 0.985,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      child: Container(
        width: 204,
        height: 204,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: connected
                ? SumiColors.accent.withValues(alpha: 0.72)
                : SumiColors.primary.withValues(alpha: 0.62),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: (connected ? SumiColors.accent : SumiColors.primary)
                  .withValues(alpha: connected ? 0.24 : 0.14),
              blurRadius: connected ? 48 : 36,
              spreadRadius: connected ? 5 : 1,
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            onTap: busy ? null : onTap,
            customBorder: const CircleBorder(),
            child: Ink(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF08C8F2),
                    Color(0xFF087FCB),
                    Color(0xFF27DDA8),
                  ],
                  stops: [0, 0.54, 1],
                ),
              ),
              child: Center(
                child: busy
                    ? const SizedBox(
                        width: 42,
                        height: 42,
                        child: CircularProgressIndicator(
                          strokeWidth: 3,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(
                        Icons.power_settings_new_rounded,
                        size: 58,
                        color: Colors.white,
                      ),
              ),
            ),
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
    final color = controller.connected
        ? SumiColors.accent
        : controller.transitioning
            ? SumiColors.primary
            : SumiColors.textSecondary;
    final label = controller.connecting
        ? 'Подключение'
        : controller.disconnecting
            ? 'Отключение'
            : controller.connected
                ? 'Подключено'
                : 'Отключено';

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.45),
                blurRadius: 8,
              ),
            ],
          ),
        ),
        const SizedBox(width: 9),
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _TrafficSummary extends StatelessWidget {
  const _TrafficSummary({
    required this.uploadBps,
    required this.downloadBps,
  });

  final int uploadBps;
  final int downloadBps;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        color: SumiColors.surface,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: SumiColors.divider),
      ),
      child: Row(
        children: [
          Expanded(
            child: _TrafficValue(
              icon: Icons.arrow_upward_rounded,
              label: 'Отправлено',
              value: _formatRate(uploadBps),
              color: SumiColors.primary,
            ),
          ),
          Container(
            width: 1,
            height: 34,
            color: SumiColors.divider,
          ),
          Expanded(
            child: _TrafficValue(
              icon: Icons.arrow_downward_rounded,
              label: 'Получено',
              value: _formatRate(downloadBps),
              color: SumiColors.accent,
            ),
          ),
        ],
      ),
    );
  }

  String _formatRate(int bitsPerSecond) {
    final bytesPerSecond = bitsPerSecond / 8;
    if (bytesPerSecond < 1024) {
      return '${bytesPerSecond.toStringAsFixed(0)} B/s';
    }
    if (bytesPerSecond < 1024 * 1024) {
      return '${(bytesPerSecond / 1024).toStringAsFixed(1)} KB/s';
    }
    return '${(bytesPerSecond / (1024 * 1024)).toStringAsFixed(1)} MB/s';
  }
}

class _TrafficValue extends StatelessWidget {
  const _TrafficValue({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 17, color: color),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: SumiColors.textSecondary,
                fontSize: 10,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: const TextStyle(
                color: SumiColors.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 12,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ImportButton extends StatelessWidget {
  const _ImportButton({
    required this.enabled,
    required this.onPressed,
  });

  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: 54,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(17),
        gradient: const LinearGradient(
          colors: [SumiColors.primary, SumiColors.accent],
        ),
        boxShadow: [
          BoxShadow(
            color: SumiColors.primary.withValues(alpha: 0.14),
            blurRadius: 22,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: FilledButton.icon(
        onPressed: enabled ? onPressed : null,
        icon: const Icon(Icons.add_link_rounded, size: 19),
        label: const Text(
          'Добавить ключ',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        style: FilledButton.styleFrom(
          backgroundColor: Colors.transparent,
          foregroundColor: const Color(0xFF031522),
          disabledBackgroundColor: SumiColors.surfaceRaised,
          disabledForegroundColor: SumiColors.textSecondary,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(17),
          ),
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
      padding: const EdgeInsets.fromLTRB(13, 11, 6, 11),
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
                    foregroundColor: const Color(0xFF031522),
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
