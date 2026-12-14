import 'package:flutter/material.dart';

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
  late final TextEditingController _accountIdController;

  @override
  void initState() {
    super.initState();
    _accountIdController = TextEditingController(
      text: widget.controller.accountId,
    );
  }

  @override
  void dispose() {
    _accountIdController.dispose();
    super.dispose();
  }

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
                    onChanged: (value) {
                      if (value != null) controller.setDns(value);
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
              const _SectionTitle('Аккаунт'),
              TextField(
                controller: _accountIdController,
                autocorrect: false,
                enableSuggestions: false,
                maxLength: 128,
                decoration: const InputDecoration(
                  labelText: 'ID аккаунта',
                  hintText: 'UUID или ID от провайдера',
                  counterText: '',
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'ID хранится только на устройстве. В этой версии он не отправляется провайдеру и не подтверждает подписку.',
                style: TextStyle(
                  color: SumiColors.textSecondary,
                  fontSize: 12,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: () async {
                    try {
                      await controller.saveAccountId(_accountIdController.text);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('ID сохранён на устройстве.')),
                      );
                    } catch (error) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(error.toString())),
                      );
                    }
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: SumiColors.purple,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Сохранить'),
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
                      'Sumi VPN',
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
                          : 'Ядро sing-box \${controller.coreVersion}',
                      style: const TextStyle(
                        color: SumiColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Работа VPN зависит от корректности ключа, сервера и сети.',
                      style: TextStyle(
                        color: SumiColors.textSecondary,
                        fontSize: 12,
                        height: 1.4,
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
