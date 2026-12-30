import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:llama_flutter_android/llama_flutter_android.dart';
import 'package:path_provider/path_provider.dart';

import '../../l10n/l10n.dart';
import '../shell/page_frame.dart';

/// Downloads a public GGUF model once, verifies it, then runs inference on-device.
class LocalAiPage extends StatefulWidget {
  const LocalAiPage({super.key});

  @override
  State<LocalAiPage> createState() => _LocalAiPageState();
}

class _LocalAiPageState extends State<LocalAiPage> {
  static const _url =
      'https://huggingface.co/Qwen/Qwen3-0.6B-GGUF/resolve/main/Qwen3-0.6B-Q8_0.gguf';
  static const _fileName = 'Qwen3-0.6B-Q8_0.gguf';
  static const _sha256 =
      '9465e63a22add5354d9bb4b99e90117043c7124007664907259bd16d043bb031';
  static const _minimumBytes = 500 * 1024 * 1024;
  static const _estimatedBytes = 639 * 1024 * 1024;

  final _input = TextEditingController();
  final List<_Message> _messages = [];
  File? _model;
  HttpClient? _http;
  LlamaController? _llama;
  StreamSubscription<String>? _tokens;
  bool _checking = true, _downloaded = false, _downloading = false;
  bool _loading = false, _loaded = false, _generating = false, _canceled = false;
  int _received = 0, _total = _estimatedBytes;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_prepare());
  }

  @override
  void dispose() {
    _http?.close(force: true);
    _input.dispose();
    unawaited(_tokens?.cancel());
    final llama = _llama;
    if (llama != null) unawaited(llama.dispose());
    super.dispose();
  }

  Future<void> _prepare() async {
    try {
      final dir = await getApplicationSupportDirectory();
      final folder = Directory('${dir.path}${Platform.pathSeparator}local_ai');
      await folder.create(recursive: true);
      final model = File('${folder.path}${Platform.pathSeparator}$_fileName');
      var exists = await model.exists();
      if (exists && await model.length() < _minimumBytes) {
        await model.delete();
        exists = false;
      }
      if (!mounted) return;
      setState(() {
        _model = model;
        _downloaded = exists;
        _checking = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _checking = false;
        _error = context.l10n.localAiLoadFailed(e.toString());
      });
    }
  }

  Future<void> _download() async {
    final model = _model;
    if (model == null || _downloading) return;
    final partial = File('${model.path}.part');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 45);
    _http = client;
    _canceled = false;
    setState(() {
      _downloading = true;
      _received = 0;
      _total = _estimatedBytes;
      _error = null;
    });

    IOSink? sink;
    var succeeded = false;
    try {
      if (await partial.exists()) await partial.delete();
      final req = await client.getUrl(Uri.parse(_url));
      req.headers.set(HttpHeaders.userAgentHeader, 'NOVA-Android');
      req.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      final response = await req.close();
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      final total = response.contentLength > 0 ? response.contentLength : _estimatedBytes;
      if (mounted) setState(() => _total = total);
      sink = partial.openWrite();
      var count = 0;
      var lastUpdate = 0;
      await for (final chunk in response) {
        if (_canceled) throw const HttpException('Download canceled');
        sink.add(chunk);
        count += chunk.length;
        if (count - lastUpdate >= 1024 * 1024 || count == total) {
          lastUpdate = count;
          if (mounted) setState(() => _received = count);
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;
      if (total > 0 && count != total) {
        throw HttpException('Incomplete model file: $count / $total bytes');
      }
      if (count < _minimumBytes) throw const FormatException('Model file is too small');
      final digest = await sha256.bind(partial.openRead()).first;
      if (digest.toString() != _sha256) {
        throw const FormatException('Model checksum does not match');
      }
      if (await model.exists()) await model.delete();
      await partial.rename(model.path);
      succeeded = true;
      if (mounted) {
        setState(() {
          _downloaded = true;
          _received = count;
        });
      }
    } catch (e) {
      if (sink != null) {
        await sink.close();
        sink = null;
      }
      if (await partial.exists()) await partial.delete();
      if (mounted) {
        setState(() {
          _error = _canceled
              ? context.l10n.localAiDownloadCanceled
              : context.l10n.localAiDownloadFailed(e.toString());
        });
      }
    } finally {
      if (sink != null) await sink.close();
      client.close(force: !succeeded);
      if (identical(_http, client)) _http = null;
      if (mounted) setState(() => _downloading = false);
    }
  }

  void _cancelDownload() {
    _canceled = true;
    _http?.close(force: true);
  }

  bool _unsupported(Object e) {
    final message = e.toString().toLowerCase();
    return message.contains('not supported') || message.contains('unsatisfiedlinkerror');
  }

  Future<void> _load() async {
    final file = _model;
    if (file == null || !_downloaded || _loading || _loaded) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final llama = LlamaController();
    _llama = llama;
    try {
      // The bundled runner is CPU-optimized for ARM64. Keep context modest for mobile RAM.
      await llama.loadModel(
        modelPath: file.path,
        threads: Platform.numberOfProcessors.clamp(2, 4).toInt(),
        contextSize: 2048,
        gpuLayers: 0,
      );
      if (!mounted) {
        await llama.dispose();
        return;
      }
      setState(() {
        _loaded = true;
        _loading = false;
        _messages.clear();
      });
    } catch (e) {
      try {
        await llama.dispose();
      } catch (_) {}
      if (identical(_llama, llama)) _llama = null;
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _unsupported(e)
            ? context.l10n.localAiUnsupported
            : context.l10n.localAiLoadFailed(e.toString());
      });
    }
  }

  Future<void> _unload() async {
    final llama = _llama;
    if (llama == null || _generating) return;
    setState(() => _loading = true);
    try {
      await llama.dispose();
      if (identical(_llama, llama)) _llama = null;
      if (!mounted) return;
      setState(() {
        _loaded = false;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = context.l10n.localAiLoadFailed(e.toString());
      });
    }
  }

  Future<void> _send() async {
    final llama = _llama;
    final text = _input.text.trim();
    if (llama == null || !_loaded || _generating || text.isEmpty) return;
    _input.clear();
    final history = [..._messages, _Message(text, true)];
    setState(() {
      _messages.add(_Message(text, true));
      _messages.add(const _Message('', false));
      _generating = true;
      _error = null;
    });
    final recent = history.length > 12 ? history.sublist(history.length - 12) : history;
    final request = <ChatMessage>[
      ChatMessage(
        role: 'system',
        content: 'Bạn là NOVA, trợ lý AI chạy trực tiếp trên điện thoại. '
            'Ưu tiên tiếng Việt khi người dùng viết tiếng Việt. '
            'Trả lời rõ ràng, không bịa thông tin; nếu không chắc, hãy nói rõ.',
      ),
      for (final m in recent)
        ChatMessage(role: m.isUser ? 'user' : 'assistant', content: m.text),
    ];
    try {
      _tokens = llama.generateChat(
        messages: request,
        maxTokens: 256,
        temperature: 0.65,
        topP: 0.9,
        repeatPenalty: 1.12,
      ).listen(
        (token) {
          if (!mounted || _messages.isEmpty) return;
          final last = _messages.last;
          setState(() => _messages[_messages.length - 1] =
              _Message(last.text + token, false));
        },
        onError: (Object e) {
          if (!mounted) return;
          setState(() {
            _generating = false;
            _messages[_messages.length - 1] = _Message(
              _unsupported(e)
                  ? context.l10n.localAiUnsupported
                  : context.l10n.localAiGenerationFailed(e.toString()),
              false,
            );
          });
        },
        onDone: () {
          if (mounted) setState(() => _generating = false);
        },
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _generating = false;
        _messages[_messages.length - 1] = _Message(
          _unsupported(e)
              ? context.l10n.localAiUnsupported
              : context.l10n.localAiGenerationFailed(e.toString()),
          false,
        );
      });
    }
  }

  Future<void> _stop() async {
    try {
      await _llama?.stop();
    } catch (e) {
      if (mounted) setState(() => _error = context.l10n.localAiGenerationFailed(e.toString()));
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<void> _deleteModel() async {
    if (_model == null || _loading || _downloading || _generating) return;
    final l10n = context.l10n;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.localAiDeleteTitle),
        content: Text(l10n.localAiDeleteBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.commonCancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.localAiDelete)),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    if (_loaded) {
      await _unload();
      if (_loaded || !mounted) return;
    }
    try {
      if (await _model!.exists()) await _model!.delete();
      if (mounted) {
        setState(() {
          _downloaded = false;
          _messages.clear();
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = context.l10n.localAiDownloadFailed(e.toString()));
    }
  }

  Future<void> _clear() async {
    if (_generating || _messages.isEmpty) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.l10n.localAiConfirmClearTitle),
        content: Text(context.l10n.localAiConfirmClearBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.l10n.commonCancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(context.l10n.localAiClearChat)),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    try {
      await _llama?.clearContext();
    } catch (_) {}
    if (mounted) setState(() => _messages.clear());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isAndroid = theme.platform == TargetPlatform.android;
    final progress = _total > 0 ? (_received / _total).clamp(0.0, 1.0).toDouble() : null;
    return AppPage.list(
      title: l10n.localAiTitle,
      subtitle: Text(l10n.localAiSubtitle),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(Icons.smart_toy_outlined, color: scheme.primary, size: 28),
                  const SizedBox(width: 12),
                  Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.localAiModelName, style: theme.textTheme.titleMedium),
                      Text(l10n.localAiModelDetails, style: theme.textTheme.bodySmall),
                    ],
                  )),
                ]),
                const SizedBox(height: 14),
                Text(l10n.localAiOfflineNote),
                const SizedBox(height: 8),
                Text(l10n.localAiDeviceNote, style: theme.textTheme.bodySmall),
                const SizedBox(height: 8),
                Text(l10n.localAiStorageNote, style: theme.textTheme.bodySmall),
                if (_checking) ...[
                  const SizedBox(height: 14),
                  const LinearProgressIndicator(),
                  Text(l10n.localAiChecking),
                ] else if (!Platform.isAndroid) ...[
                  const SizedBox(height: 14),
                  Text(l10n.localAiUnsupported, style: TextStyle(color: scheme.error)),
                ] else if (_downloading) ...[
                  const SizedBox(height: 14),
                  LinearProgressIndicator(value: progress),
                  const SizedBox(height: 8),
                  Text(l10n.localAiDownloadProgress(
                    (progress == null ? 0 : progress * 100).toStringAsFixed(0),
                  )),
                  Text('${(_received / (1024 * 1024)).toStringAsFixed(0)} / '
                      '${(_total / (1024 * 1024)).toStringAsFixed(0)} MB',
                      style: theme.textTheme.bodySmall),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(onPressed: _cancelDownload, child: Text(l10n.commonCancel)),
                  ),
                ] else if (_loading) ...[
                  const SizedBox(height: 14),
                  const LinearProgressIndicator(),
                  Text(l10n.localAiLoading),
                ] else if (_loaded) ...[
                  const SizedBox(height: 14),
                  Row(children: [
                    Icon(Icons.check_circle, color: scheme.primary, size: 18),
                    const SizedBox(width: 8),
                    Expanded(child: Text(l10n.localAiReady)),
                  ]),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(onPressed: _unload, child: Text(l10n.commonStop)),
                  ),
                ] else if (_downloaded) ...[
                  const SizedBox(height: 14),
                  Text(l10n.localAiDownloaded),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _load,
                      icon: const Icon(Icons.memory_outlined),
                      label: Text(l10n.localAiLoad),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: _deleteModel,
                      icon: const Icon(Icons.delete_outline, size: 18),
                      label: Text(l10n.localAiDelete),
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 14),
                  Text(l10n.localAiNoModel),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _download,
                      icon: const Icon(Icons.download_rounded),
                      label: Text(l10n.localAiDownload),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (_error != null) Text(_error!, style: TextStyle(color: scheme.error)),
        if (_loaded) ...[
          Row(children: [
            Expanded(child: Text(l10n.localAiTitle, style: theme.textTheme.titleMedium)),
            TextButton.icon(
              onPressed: _messages.isEmpty || _generating ? null : _clear,
              icon: const Icon(Icons.delete_sweep_outlined, size: 18),
              label: Text(l10n.localAiClearChat),
            ),
          ]),
          if (_messages.isEmpty)
            _Bubble(l10n.localAiWelcome, false)
          else
            for (final m in _messages) _Bubble(m.text, m.isUser),
          if (_generating && _messages.last.text.isEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 12, bottom: 8),
              child: Text(l10n.localAiThinking, style: theme.textTheme.bodySmall),
            ),
          Card(child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(child: TextField(
                controller: _input,
                enabled: !_generating,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => unawaited(_send()),
                decoration: InputDecoration(
                  hintText: l10n.localAiInputHint,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                ),
              )),
              IconButton.filled(
                tooltip: _generating ? l10n.localAiStop : l10n.localAiSend,
                onPressed: _generating ? _stop : _send,
                icon: Icon(_generating ? Icons.stop_rounded : Icons.send_rounded),
              ),
            ]),
          )),
        ],
      ],
    );
  }
}

class _Message {
  const _Message(this.text, this.isUser);
  final String text;
  final bool isUser;
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.text, this.isUser);
  final String text;
  final bool isUser;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Align(
      alignment: isUser ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.86),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: isUser ? scheme.primaryContainer : theme.cardColor,
          borderRadius: BorderRadius.circular(18),
          border: isUser ? null : Border.all(color: scheme.outlineVariant),
        ),
        child: SelectableText(
          text,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: isUser ? scheme.onPrimaryContainer : scheme.onSurface,
          ),
        ),
      ),
    );
  }
}
