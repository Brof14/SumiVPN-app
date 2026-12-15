import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_version.dart';
import '../models/sumi_server.dart';
import '../services/sumi_controller.dart';
import '../theme/sumi_colors.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.controller});

  final SumiController controller;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;

    return Scaffold(
      backgroundColor: SumiColors.background,
      appBar: AppBar(
        backgroundColor: SumiColors.background,
        foregroundColor: SumiColors.textPrimary,
        title: const Text('Настройки'),
      ),
      body: AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              const _SectionTitle('DNS'),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 5, 16, 5),
                decoration: BoxDecoration(
                  color: SumiColors.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: SumiColors.divider),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<SumiDns>(
                    isExpanded: true,
                    value: controller.dns,
                    dropdownColor: SumiColors.surfaceRaised,
                    icon: const Icon(Icons.expand_more),
                    items: SumiDns.values
                        .map(
                          (dns) => DropdownMenuItem<SumiDns>(
                            value: dns,
                            child: Text(dns.label),
                          ),
                        )
                        .toList(),
                    onChanged: controller.busy || controller.transitioning
                        ? null
                        : (value) async {
                            if (value == null) return;
                            final saved = await controller.setDns(value);
                            if (!saved && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Не удалось сохранить DNS. Попробуйте ещё раз.',
                                  ),
                                ),
                              );
                            }
                          },
                  ),
                ),
              ),
              const SizedBox(height: 9),
              const Text(
                'Новый DNS будет использоваться при следующем подключении.',
                style: TextStyle(
                  color: SumiColors.textSecondary,
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 30),
              const _SectionTitle('Профиль'),
              TextFormField(
                key: ValueKey(controller.profileUuid),
                initialValue: controller.profileUuid,
                readOnly: true,
                maxLength: 128,
                decoration: InputDecoration(
                  labelText: 'UUID профиля',
                  hintText: 'Появится после добавления ключа',
                  counterText: '',
                  suffixIcon: controller.profileUuid.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Скопировать UUID',
                          icon: const Icon(Icons.copy_rounded),
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(text: controller.profileUuid),
                            );
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('UUID скопирован.')),
                            );
                          },
                        ),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'UUID берётся из выбранного VLESS-ключа. Это идентификатор профиля, а не аккаунт SumiVPN.',
                style: TextStyle(
                  color: SumiColors.textSecondary,
                  fontSize: 12,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 30),
              const _SectionTitle('О приложении'),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: SumiColors.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: SumiColors.divider),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'SumiVPN · $appVersion',
                      style: TextStyle(
                        color: SumiColors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      controller.coreVersion.isEmpty
                          ? 'Ядро sing-box'
                          : 'Ядро sing-box ${controller.coreVersion}',
                      style: const TextStyle(
                        color: SumiColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Ключи хранятся на устройстве. Подключение работает через sing-box.',
                      style: TextStyle(
                        color: SumiColors.textSecondary,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      '© 2026 Brof14. SumiVPN распространяется по GNU GPL-3.0. '
                      'Приложение разрешено копировать, изменять и распространять '
                      'на условиях лицензии. Гарантии не предоставляются.',
                      style: TextStyle(
                        color: SumiColors.textSecondary,
                        fontSize: 11,
                        height: 1.45,
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(
                            const ClipboardData(
                              text: 'https://www.gnu.org/licenses/gpl-3.0.html',
                            ),
                          );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Ссылка на GPL-3.0 скопирована.'),
                            ),
                          );
                        },
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: const Text('Ссылка на GPL-3.0'),
                        style: TextButton.styleFrom(
                          foregroundColor: SumiColors.primary,
                          padding: EdgeInsets.zero,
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
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        title,
        style: const TextStyle(
          color: SumiColors.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
