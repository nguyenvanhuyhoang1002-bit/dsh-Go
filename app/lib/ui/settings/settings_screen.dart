import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/app_info.dart';
import '../remote/nova_agent_connect_page.dart';
import '../shell/brand_mark.dart';
import '../update/update_tiles.dart';
import 'about_page.dart';
import '../shell/page_frame.dart';
import '../theme/app_icons.dart';
import 'language_tile.dart';
import 'settings_widgets.dart';

/// NOVA keeps phone settings intentionally small. Agent pairing is the only
/// connection workflow; network and credential setup pages are not in the UI.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key, this.initialSection});

  /// Legacy plugin-route hint. NOVA intentionally keeps one safe settings
  /// surface and does not reopen credential, network or provider forms.
  final String? initialSection;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppPage.list(
    title: 'Cài đặt',
    subtitle: const Text('Thiết lập cơ bản của NOVA.'),
    children: [
      SettingsSection(
        title: 'Trợ lý',
        children: [
          SettingsTile(
            key: const ValueKey('nova-settings-agent-connection'),
            icon: AppIcons.qrCode,
            tinted: false,
            title: 'Kết nối AI Agent',
            subtitle: 'Quét mã QR để kết nối với Agent trên máy tính.',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const NovaAgentConnectPage()),
            ),
          ),
        ],
      ),
      SettingsSection(
        title: 'Ngôn ngữ',
        children: const [LanguageSettingsTile(tint: 0)],
      ),
      SettingsSection(
        title: 'Ứng dụng',
        children: [
          SettingsTile(
            icon: AppIcons.info,
            tinted: false,
            title: 'Phiên bản',
            value: Text(AppInfo.displayVersion),
            chevron: false,
          ),
          const AppUpdateTiles(tint: 0),
          SettingsTile(
            icon: AppIcons.info,
            tinted: false,
            title: 'Thông tin NOVA',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const AboutPage()),
            ),
          ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 28, 16, 24),
        child: Center(child: BrandMark(size: 28)),
      ),
    ],
  );
}
