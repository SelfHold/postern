import 'package:flutter/material.dart';

import '../../core/i18n.dart';
import '../../core/settings.dart';
import '../common/hm.dart';

/// App settings of this device (UI language).
Future<void> showSettings(BuildContext context) => showHmModal<void>(
  context,
  title: tr('Settings', 'Настройки'),
  body: (_) => const _Settings(),
  actions: (ctx) => [HmButton(tr('Close', 'Закрыть'), variant: HmVariant.primary, onPressed: () => Navigator.pop(ctx))],
);

class _Settings extends StatelessWidget {
  const _Settings();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: lang,
    builder: (context, l, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        HmFormField(
          label: tr('Language', 'Язык'),
          child: Align(
            alignment: Alignment.centerLeft,
            child: HmSegmented<Lang>(options: const {Lang.en: 'English', Lang.ru: 'Русский'}, value: l, onChanged: AppSettings.setLanguage),
          ),
        ),
      ],
    ),
  );
}
