import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/nova_local_ai_state.dart';
import '../shell/nova_mascot_motion.dart';

/// The primary NOVA chat surface on Android. It uses the supplied rabbit GIF
/// and the same shared Composer that powers the rest of the application.
class NovaLocalChatPanel extends ConsumerWidget {
  const NovaLocalChatPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(novaLocalAiProvider);
    final controller = ref.read(novaLocalAiProvider.notifier);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (state.messages.isEmpty) ...[
                const SizedBox(height: 8),
                Center(
                  child: NovaMascotMotion(
                    height: 156,
                    mood: state.isGenerating ? NovaMascotMood.thinking : NovaMascotMood.greeting,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Xin chào, mình là NOVA',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  'Trợ lý AI riêng, xử lý câu hỏi ngay trên điện thoại.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
                ),
                const SizedBox(height: 18),
              ] else ...[
                Row(
                  children: [
                    const NovaMascotMotion(height: 44, mood: NovaMascotMood.idle),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text('Cuộc trò chuyện với NOVA', style: theme.textTheme.titleMedium),
                    ),
                    TextButton(
                      onPressed: state.isGenerating ? null : controller.resetConversation,
                      child: const Text('Cuộc trò chuyện mới'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              _ModelStatusCard(state: state, onLoad: controller.loadModel),
              if (state.messages.isNotEmpty) ...[
                const SizedBox(height: 16),
                for (final message in state.messages)
                  _MessageBubble(
                    text: message.text,
                    fromUser: message.role == NovaLocalMessageRole.user,
                  ),
                if (state.isGenerating && state.messages.last.text.isEmpty)
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: EdgeInsets.only(left: 12, top: 6, bottom: 12),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ModelStatusCard extends StatelessWidget {
  const _ModelStatusCard({required this.state, required this.onLoad});

  final NovaLocalAiState state;
  final VoidCallback onLoad;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ready = state.isReady;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.55)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.memory_rounded, color: colors.primary),
                const SizedBox(width: 9),
                Expanded(child: Text('NOVA AI trên thiết bị', style: theme.textTheme.titleSmall)),
                _StatusPill(
                  label: ready ? 'Đã sẵn sàng' : state.isLoading ? 'Đang tải' : 'Chưa tải',
                  ready: ready,
                ),
              ],
            ),
            const SizedBox(height: 9),
            Text('Qwen3.5 0.8B · Q4_K_M', style: theme.textTheme.bodyMedium),
            const SizedBox(height: 4),
            Text(
              'Tải lần đầu khoảng 533 MB. Sau khi tải xong, NOVA có thể trả lời ngoại tuyến. '
              'Đây là mô hình gọn để chạy trên điện thoại; tốc độ và chất lượng phụ thuộc cấu hình máy.',
              style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant, height: 1.4),
            ),
            if (state.isLoading) ...[
              const SizedBox(height: 13),
              LinearProgressIndicator(value: state.downloadProgress),
              const SizedBox(height: 6),
              Text(
                state.downloadProgress == null
                    ? 'Đang chuẩn bị tải mô hình…'
                    : 'Đang tải mô hình… ' + (state.downloadProgress! * 100).round().toString() + '%',
                style: theme.textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant),
              ),
            ] else if (!ready) ...[
              const SizedBox(height: 13),
              FilledButton.icon(
                onPressed: onLoad,
                icon: const Icon(Icons.download_rounded),
                label: const Text('Tải và bật NOVA AI · 533 MB'),
              ),
            ] else ...[
              const SizedBox(height: 10),
              Text(
                'Mô hình đã sẵn sàng. Bạn có thể trò chuyện ngoại tuyến.',
                style: theme.textTheme.bodySmall?.copyWith(color: colors.primary),
              ),
            ],
            if (state.error != null) ...[
              const SizedBox(height: 10),
              Text(
                state.error!,
                style: theme.textTheme.bodySmall?.copyWith(color: colors.error, height: 1.35),
              ),
              if (!state.isLoading && !ready)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: onLoad,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Thử tải lại'),
                  ),
                ),
            ],
            const SizedBox(height: 8),
            Text(
              'Tin nhắn được xử lý trên máy. Internet chỉ cần cho lần tải mô hình đầu tiên.',
              style: theme.textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.text, required this.fromUser});

  final String text;
  final bool fromUser;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final background = fromUser ? colors.primaryContainer : colors.surfaceContainerHigh;
    final foreground = fromUser ? colors.onPrimaryContainer : colors.onSurface;
    return Align(
      alignment: fromUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.86),
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(18),
        ),
        child: SelectableText(
          text.isEmpty ? '…' : text,
          style: TextStyle(color: foreground, height: 1.4),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.ready});

  final String label;
  final bool ready;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = ready ? colors.primary : colors.onSurfaceVariant;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Text(label, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color)),
      ),
    );
  }
}
