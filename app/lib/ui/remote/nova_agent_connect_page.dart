import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/agent_backend_state.dart';
import '../../state/computers_state.dart';
import '../../state/hosts_state.dart';
import '../remote/agents_page.dart';
import '../remote/host_key_dialog.dart' show activateHost;
import '../remote/pairing_page.dart';
import '../settings/settings_widgets.dart';
import '../shell/brand_mark.dart';
import '../shell/page_frame.dart';
import '../theme/app_icons.dart';
import '../theme/theme.dart';

/// NOVA's only connection surface: pair a computer by QR, then choose an
/// Agent already available on that computer. No IP, SSH, password or API-key
/// form is exposed from the phone.
class NovaAgentConnectPage extends ConsumerStatefulWidget {
  const NovaAgentConnectPage({super.key});

  @override
  ConsumerState<NovaAgentConnectPage> createState() => _NovaAgentConnectPageState();
}

class _NovaAgentConnectPageState extends ConsumerState<NovaAgentConnectPage> {
  bool _scanning = false;
  bool _switching = false;

  Future<void> _scanQr() async {
    if (_scanning) return;
    setState(() => _scanning = true);
    try {
      await Navigator.of(context).push<void>(RemotePairingPage.route(computers: true));
      if (!mounted) return;
      final active = ref.read(activeHostProvider);
      if (active.kind == HostKind.computer) {
        unawaited(ref.read(agentBackendsScanProvider.notifier).rescan());
      }
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _selectComputer(String id) async {
    if (_switching) return;
    setState(() => _switching = true);
    try {
      final ok = await activateHost(context, ref, HostRef.computer(id));
      if (!mounted || !ok) return;
      unawaited(ref.read(agentBackendsScanProvider.notifier).rescan());
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  void _openAgents() {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AgentsPage(novaMode: true)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final computers = ref.watch(computersProvider.select((s) => s.computers));
    final active = ref.watch(activeHostProvider);
    final agentConnection = ref.watch(agentBackendsConnectionProvider);
    final activeComputer = active.kind == HostKind.computer
        ? computers.where((computer) => computer.id == active.id).firstOrNull
        : null;
    final canOpenAgents = activeComputer != null && agentConnection != null;

    return AppPage.list(
      title: 'Kết nối AI Agent',
      subtitle: const Text('Kết nối NOVA với Agent trên máy tính bằng mã QR.'),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHigh,
              shape: const RoundedRectangleBorder(borderRadius: AppShape.radiusLg),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
              child: Column(
                children: [
                  const BrandMark(size: 92, tile: true),
                  const SizedBox(height: 16),
                  Text('NOVA', style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 6),
                  Text(
                    'Chỉ cần quét mã QR ghép nối. Không cần nhập địa chỉ IP, mật khẩu hay thông tin máy chủ.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colors.textTertiary,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const ValueKey('nova-connect-agent-qr'),
                      onPressed: _scanning ? null : _scanQr,
                      icon: _scanning
                          ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(AppIcons.qrCode),
                      label: Text(_scanning ? 'Đang mở máy quét…' : 'Quét mã QR để kết nối AI Agent'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (computers.isNotEmpty)
          SettingsSection(
            title: 'Máy tính đã ghép nối',
            footer: const Text('Chọn máy tính để dùng các AI Agent đang có sẵn trên đó.'),
            children: [
              for (final computer in computers)
                SettingsTile(
                  key: ValueKey('nova-agent-computer-${computer.id}'),
                  icon: AppIcons.computer,
                  tinted: false,
                  title: computer.name,
                  subtitle: activeComputer?.id == computer.id
                      ? (agentConnection == null ? 'Đang kết nối…' : 'Đã kết nối')
                      : 'Chạm để kết nối',
                  trailing: activeComputer?.id == computer.id && agentConnection != null
                      ? Icon(AppIcons.selected, color: Theme.of(context).colorScheme.primary, size: 20)
                      : null,
                  onTap: activeComputer?.id == computer.id || _switching
                      ? null
                      : () => unawaited(_selectComputer(computer.id)),
                ),
            ],
          )
        else
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 12, 24, 28),
            child: Text(
              'Chưa có AI Agent nào được kết nối. Hãy mở DSH Go trên máy tính và quét mã QR ghép nối tại đây.',
              textAlign: TextAlign.center,
            ),
          ),
        if (canOpenAgents)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const ValueKey('nova-open-agents'),
                onPressed: _openAgents,
                icon: const Icon(AppIcons.engine),
                label: const Text('Mở danh sách AI Agent'),
              ),
            ),
          ),
        const SizedBox(height: 12),
      ],
    );
  }
}
