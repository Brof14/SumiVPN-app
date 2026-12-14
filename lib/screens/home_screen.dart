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
            body: Center(
              child: CircularProgressIndicator(color: SumiColors.purpleLight),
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
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 28),
              child: Column(
                children: [
                  _Header(
                    onSettings: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => SettingsScreen(controller: controller),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 34),
                  _ServerSelector(
                    server: server,
                    count: controller.servers.length,
                    onTap: _openServerPicker,
                  ),
                  const SizedBox(height: 52),
                  _PowerButton(
                    connected: controller.connected,
                    busy: controller.busy || controller.transitioning,
                    onTap: controller.toggleConnection,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    _connectionLabel(controller),
                    style: const TextStyle(
                      color: SumiColors.textSecondary,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _formatDuration(controller.connectionDuration),
                    style: const TextStyle(
                      color: SumiColors.textPrimary,
                      fontSize: 48,
                      height: 1.05,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.5,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 32),
                  if (controller.lastError != null)
                    _ErrorBanner(
                      message: controller.lastError!,
                      onDismiss: controller.clearError,
                    ),
                  if (controller.lastError != null)
                    const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: controller.busy ? null : _openImportSheet,
                      icon: const Icon(Icons.vpn_key_outlined, size: 19),
                      label: const Text('Вставить ключ'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: SumiColors.textPrimary,
                        side: const BorderSide(color: SumiColors.divider),
                        minimumSize: const Size.fromHeight(54),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (controller.coreVersion.isNotEmpty)
                    Text(
                      'sing-box \${controller.coreVersion}',
                      style: const TextStyle(
                        color: SumiColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  String _connectionLabel(SumiController state) {
    if (state.transitioning || state.busy) return 'Подключение';
    if (state.connected) return 'Подключено';
    return state.selectedServer == null ? 'Добавьте ключ для начала' : 'Отключено';
  }

  String _formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    if (hours > 0) {
      return '\${hours.toString().padLeft(2, '0')}:\${minutes.toString().padLeft(2, '0')}:\${seconds.toString().padLeft(2, '0')}';
    }
    return '\${minutes.toString().padLeft(2, '0')}:\${seconds.toString().padLeft(2, '0')}';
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
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            22,
            20,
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
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              const Text(
                'Вставьте VLESS-ссылку или HTTPS-ссылку подписки.',
                style: TextStyle(color: SumiColors.textSecondary, height: 1.4),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: input,
                minLines: 3,
                maxLines: 7,
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.multiline,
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
                    icon: const Icon(Icons.content_paste, size: 18),
                    label: const Text('Вставить'),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () async {
                      final value = input.text;
                      Navigator.of(sheetContext).pop();
                      try {
                        final count = await controller.importText(value);
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              count == 0
                                  ? 'Эти серверы уже добавлены.'
                                  : 'Добавлено серверов: $count',
                            ),
                          ),
                        );
                      } catch (error) {
                        messenger.showSnackBar(
                          SnackBar(content: Text(error.toString())),
                        );
                      }
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: SumiColors.purple,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('Добавить'),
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
      backgroundColor: SumiColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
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
              const SizedBox(height: 16),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Выбор сервера',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: controller.servers.length,
                  separatorBuilder: (_, __) =>
                      const Divider(color: SumiColors.divider, height: 1),
                  itemBuilder: (context, index) {
                    final server = controller.servers[index];
                    final selected = server.id == controller.selectedServer?.id;
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      leading: Container(
                        width: 38,
                        height: 38,
                        decoration: const BoxDecoration(
                          color: SumiColors.surfaceRaised,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.public,
                          color: SumiColors.purpleLight,
                          size: 19,
                        ),
                      ),
                      title: Text(
                        server.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '\${server.host}:\${server.port}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: SumiColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      trailing: selected
                          ? const Icon(Icons.check_circle, color: SumiColors.purpleLight)
                          : const Icon(Icons.circle_outlined, color: SumiColors.textSecondary),
                      onTap: () async {
                        Navigator.of(sheetContext).pop();
                        if (!selected) {
                          if (controller.connected) {
                            final change = await showDialog<bool>(
                                  context: context,
                                  builder: (dialogContext) => AlertDialog(
                                    title: const Text('Сменить сервер?'),
                                    content: const Text(
                                      'Текущее VPN-подключение будет остановлено.',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(dialogContext, false),
                                        child: const Text('Отмена'),
                                      ),
                                      FilledButton(
                                        onPressed: () => Navigator.pop(dialogContext, true),
                                        child: const Text('Продолжить'),
                                      ),
                                    ],
                                  ),
                                ) ??
                                false;
                            if (!change) return;
                          }
                          await controller.selectServer(server.id);
                          messenger.showSnackBar(
                            SnackBar(content: Text('Выбран сервер: \${server.name}')),
                          );
                        }
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    _openImportSheet();
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Добавить сервер'),
                ),
              ),
            ],
          ),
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
      height: 58,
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
                size: 25,
              ),
            ),
          ),
        ],
      ),
    );
  }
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
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          constraints: const BoxConstraints(minHeight: 82),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: SumiColors.divider.withValues(alpha: 0.6)),
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: const BoxDecoration(
                  color: SumiColors.surfaceRaised,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  server == null ? Icons.add_link : Icons.public,
                  color: SumiColors.purpleLight,
                  size: 23,
                ),
              ),
              const SizedBox(width: 14),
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
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: SumiColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      server == null
                          ? 'Добавьте VLESS-ключ'
                          : count == 1
                              ? '1 сервер'
                              : 'Серверов: $count',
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
                color: SumiColors.textPrimary,
                size: 25,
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
      scale: connected ? 1 : 0.98,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      child: Container(
        width: 218,
        height: 218,
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: SumiColors.purpleLight.withValues(alpha: 0.7),
            width: 2,
          ),
          boxShadow: [
            BoxShadow(
              color: SumiColors.purple.withValues(alpha: connected ? 0.55 : 0.28),
              blurRadius: connected ? 54 : 34,
              spreadRadius: connected ? 8 : 2,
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
                    Color(0xFF8F48FF),
                    Color(0xFF6500F5),
                    Color(0xFF4700B9),
                  ],
                ),
              ),
              child: Center(
                child: busy
                    ? const SizedBox(
                        width: 46,
                        height: 46,
                        child: CircularProgressIndicator(
                          strokeWidth: 3,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(
                        Icons.power_settings_new_rounded,
                        size: 62,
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

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onDismiss});

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 11, 6, 11),
      decoration: BoxDecoration(
        color: SumiColors.error.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: SumiColors.error.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline, color: SumiColors.error, size: 18),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: SumiColors.textPrimary, fontSize: 12),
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
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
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
