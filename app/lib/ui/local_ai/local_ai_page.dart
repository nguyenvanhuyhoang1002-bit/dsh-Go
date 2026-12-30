import 'dart:async';

import 'package:flutter/material.dart';
import 'package:llamadart/llamadart.dart';

import '../shell/page_frame.dart';

/// A small, self-contained on-device NOVA chat.
///
/// The GGUF is downloaded once into llamadart's native model cache. Inference
/// then runs locally through llama.cpp; no provider key, SSH host or inference
/// server is involved.
class LocalAiPage extends StatefulWidget {
  const LocalAiPage({super.key});

  @override
  State<LocalAiPage> createState() => _LocalAiPageState();
}

class _LocalAiPageState extends State<LocalAiPage> {
  static const _modelUri =
      'hf://unsloth/Qwen3.5-0.8B-GGUF/Qwen3.5-0.8B-Q4_K_M.gguf';
  static const _modelName = 'Qwen3.5 0.8B · Q4_K_M';
  static const _downloadSize = 'khoảng 533 MB';

  final _prompt = TextEditingController();
  final _messages = <_LocalMessage>[];

  LlamaEngine? _engine;
  ChatSession? _session;
  bool _loading = false;
  bool _generating = false;
  double? _downloadProgress;
  String? _error;
  String _loadingLabel = 'Đang chuẩn bị mô hình…';

  bool get _ready => _engine?.isReady == true && _session != null;

  Future<void> _loadModel() async {
    if (_loading || _ready) return;
    setState(() {
      _loading = true;
      _error = null;
      _downloadProgress = null;
      _loadingLabel = 'Đang kiểm tra mô hình đã tải…';
    });

    LlamaEngine? candidate;
    try {
      candidate = await LlamaEngine.load(
        LlamaModel(ModelSource.parse(_modelUri)),
        // CPU mode is the compatibility-first default for Android phones.
        // A short context also keeps memory use lower on devices with less RAM.
        params: const ModelParams(
          contextSize: 2048,
          gpuLayers: 0,
          numberOfThreads: 4,
        ),
        onProgress: (progress) {
          if (!mounted) return;
          setState(() {
            _downloadProgress = progress.fraction;
            _loadingLabel = progress.totalBytes == 0
                ? 'Mô hình đã có trên thiết bị'
                : 'Đang tải mô hình về điện thoại…';
          });
        },
      );
      if (!mounted) {
        await candidate.dispose();
        return;
      }
      _engine = candidate;
      _session = ChatSession(
        candidate,
        maxContextTokens: 2048,
        systemPrompt:
            'Bạn là NOVA, trợ lý AI chạy trực tiếp trên điện thoại. '
            'Trả lời bằng tiếng Việt rõ ràng, chính xác, thân thiện và dễ hiểu. '
            'Không tự nhận có thể truy cập Internet hoặc điều khiển điện thoại '
            'khi chưa được cấp công cụ tương ứng. Khi không chắc chắn, hãy nói rõ.',
      );
      setState(() {
        _loading = false;
        _downloadProgress = 1;
        _loadingLabel = 'AI đã sẵn sàng trên thiết bị';
      });
    } catch (error) {
      if (candidate != null && !identical(candidate, _engine)) {
        await candidate.dispose();
      }
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Không thể tải hoặc khởi chạy mô hình: $error';
      });
    }
  }

  Future<void> _send() async {
    final text = _prompt.text.trim();
    final session = _session;
    if (text.isEmpty || session == null || _generating) return;

    _prompt.clear();
    setState(() {
      _error = null;
      _generating = true;
      _messages.add(_LocalMessage(text: text, fromUser: true));
      _messages.add(_LocalMessage(text: '', fromUser: false));
    });
    final answerIndex = _messages.length - 1;

    try {
      await for (final chunk in session.create([LlamaTextContent(text)])) {
        if (!mounted) return;
        setState(() => _messages[answerIndex].text += chunk.text);
      }
      if (mounted && _messages[answerIndex].text.isEmpty) {
        setState(() => _messages[answerIndex].text = 'Mô hình chưa tạo được câu trả lời. Hãy thử hỏi lại.');
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _messages.removeAt(answerIndex);
          _error = 'Lượt trả lời gặp lỗi: $error';
        });
      }
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  @override
  void dispose() {
    _prompt.dispose();
    final engine = _engine;
    if (engine != null) unawaited(engine.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return AppPage.list(
      title: 'AI trên thiết bị',
      subtitle: const Text('NOVA chạy mô hình ngay trên điện thoại, không cần SSH hay API key.'),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.55)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.smart_toy_outlined, color: scheme.primary, size: 24),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text('Mô hình AI cục bộ', style: theme.textTheme.titleMedium),
                      ),
                      if (_ready)
                        const _StateChip(label: 'Đã sẵn sàng', good: true)
                      else if (_loading)
                        const _StateChip(label: 'Đang tải', good: false)
                      else
                        const _StateChip(label: 'Chưa cài', good: false),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(_modelName, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 4),
                  Text(
                    'Dung lượng tải lần đầu: $_downloadSize. Sau khi tải xong, NOVA có thể trò chuyện ngoại tuyến.',
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.45),
                  ),
                  if (_loading) ...[
                    const SizedBox(height: 14),
                    LinearProgressIndicator(value: _downloadProgress),
                    const SizedBox(height: 7),
                    Text(
                      _downloadProgress == null
                          ? _loadingLabel
                          : _loadingLabel + ' ' + (100 * _downloadProgress!).round().toString() + '%',
                      style: theme.textTheme.bodySmall,
                    ),
                  ] else ...[
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _ready ? null : _loadModel,
                        icon: Icon(_ready ? Icons.check_circle_outline : Icons.download),
                        label: Text(_ready ? 'Mô hình đã được nạp' : 'Tải và bật AI trên điện thoại'),
                      ),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: theme.textTheme.bodySmall?.copyWith(color: scheme.error)),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(onPressed: _loadModel, child: const Text('Thử lại')),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Text(
                    'Lưu ý: mô hình cần thêm RAM để hoạt động. Tốc độ và khả năng chạy phụ thuộc cấu hình điện thoại; nếu máy thiếu bộ nhớ, hãy đóng ứng dụng khác rồi thử lại.',
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.4),
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(
            children: [
              Expanded(child: Text('Trò chuyện với NOVA', style: theme.textTheme.titleMedium)),
              if (_messages.isNotEmpty)
                TextButton(
                  onPressed: _generating
                      ? null
                      : () => setState(() {
                          _messages.clear();
                          _session?.reset();
                        }),
                  child: const Text('Xóa đoạn chat'),
                ),
            ],
          ),
        ),
        if (_messages.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Text(
              _ready
                  ? 'Mô hình đã sẵn sàng. Hãy gửi câu hỏi đầu tiên.'
                  : 'Tải mô hình ở phía trên để bắt đầu. Bạn chỉ cần tải một lần trên thiết bị này.',
              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                for (final message in _messages) _MessageBubble(message: message),
                if (_generating && _messages.last.text.isEmpty)
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                    ),
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _prompt,
                  minLines: 1,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) {
                    if (_ready) _send();
                  },
                  enabled: _ready && !_generating,
                  decoration: InputDecoration(
                    hintText: _ready ? 'Nhập câu hỏi cho NOVA…' : 'Tải mô hình để bắt đầu trò chuyện',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                tooltip: 'Gửi',
                onPressed: _ready && !_generating ? _send : null,
                icon: const Icon(Icons.arrow_upward_rounded),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LocalMessage {
  _LocalMessage({required this.text, required this.fromUser});

  String text;
  final bool fromUser;
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});

  final _LocalMessage message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final background = message.fromUser ? scheme.primaryContainer : scheme.surfaceContainerHigh;
    final foreground = message.fromUser ? scheme.onPrimaryContainer : scheme.onSurface;
    return Align(
      alignment: message.fromUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.84),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(18),
        ),
        child: SelectableText(
          message.text.isEmpty && !message.fromUser ? '…' : message.text,
          style: TextStyle(color: foreground, height: 1.4),
        ),
      ),
    );
  }
}

class _StateChip extends StatelessWidget {
  const _StateChip({required this.label, required this.good});

  final String label;
  final bool good;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = good ? scheme.primary : scheme.onSurfaceVariant;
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
