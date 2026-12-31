import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:llamadart/llamadart.dart';

final novaLocalAiProvider = NotifierProvider<NovaLocalAiController, NovaLocalAiState>(
  NovaLocalAiController.new,
);

enum NovaLocalMessageRole { user, assistant }

class NovaLocalAiMessage {
  const NovaLocalAiMessage({required this.role, required this.text});

  final NovaLocalMessageRole role;
  final String text;

  NovaLocalAiMessage copyWith({String? text}) => NovaLocalAiMessage(
    role: role,
    text: text ?? this.text,
  );
}

class NovaLocalAiState {
  const NovaLocalAiState({
    this.isReady = false,
    this.isLoading = false,
    this.isGenerating = false,
    this.downloadProgress,
    this.error,
    this.messages = const [],
  });

  final bool isReady;
  final bool isLoading;
  final bool isGenerating;
  final double? downloadProgress;
  final String? error;
  final List<NovaLocalAiMessage> messages;

  NovaLocalAiState copyWith({
    bool? isReady,
    bool? isLoading,
    bool? isGenerating,
    double? downloadProgress,
    bool clearProgress = false,
    String? error,
    bool clearError = false,
    List<NovaLocalAiMessage>? messages,
  }) => NovaLocalAiState(
    isReady: isReady ?? this.isReady,
    isLoading: isLoading ?? this.isLoading,
    isGenerating: isGenerating ?? this.isGenerating,
    downloadProgress: clearProgress ? null : downloadProgress ?? this.downloadProgress,
    error: clearError ? null : error ?? this.error,
    messages: messages ?? this.messages,
  );
}

/// The primary NOVA model runs on Android itself. Only the first model download
/// requires the network; conversation inference stays on the device.
class NovaLocalAiController extends Notifier<NovaLocalAiState> {
  static const modelUri =
      'hf://unsloth/Qwen3.5-0.8B-GGUF/Qwen3.5-0.8B-Q4_K_M.gguf';

  LlamaEngine? _engine;
  ChatSession? _session;
  StreamSubscription<dynamic>? _activeSubscription;
  Completer<bool>? _activeCompletion;
  int _generation = 0;

  @override
  NovaLocalAiState build() {
    ref.onDispose(() {
      _generation++;
      final subscription = _activeSubscription;
      _activeSubscription = null;
      if (subscription != null) unawaited(subscription.cancel());
      final completion = _activeCompletion;
      _activeCompletion = null;
      if (completion != null && !completion.isCompleted) completion.complete(false);
      final engine = _engine;
      _engine = null;
      _session = null;
      if (engine != null) unawaited(engine.dispose());
    });
    return const NovaLocalAiState();
  }

  Future<void> loadModel() async {
    if (state.isReady || state.isLoading) return;
    state = state.copyWith(
      isLoading: true,
      clearError: true,
      clearProgress: true,
    );

    LlamaEngine? candidate;
    try {
      final loadedEngine = await LlamaEngine.load(
        LlamaModel(ModelSource.parse(modelUri)),
        params: const ModelParams(
          contextSize: 2048,
          gpuLayers: 0,
          numberOfThreads: 4,
        ),
        onProgress: (progress) {
          if (!ref.mounted) return;
          state = state.copyWith(downloadProgress: progress.fraction);
        },
      );
      candidate = loadedEngine;
      if (!ref.mounted) {
        await loadedEngine.dispose();
        candidate = null;
        return;
      }

      // Build the session before transferring ownership to the provider so a
      // constructor failure cannot leave a native engine allocated.
      final loadedSession = ChatSession(
        loadedEngine,
        maxContextTokens: 2048,
        systemPrompt:
            'Bạn là NOVA, trợ lý AI riêng chạy trực tiếp trên điện thoại. '
            'Luôn trả lời bằng tiếng Việt tự nhiên, rõ ràng, có cấu trúc và phù hợp với câu hỏi. '
            'Giải thích từng bước khi cần. Không bịa nguồn, số liệu hoặc khả năng truy cập Internet. '
            'Bạn không tự có quyền đọc dữ liệu, mở ứng dụng hay điều khiển hệ thống điện thoại; '
            'chỉ nói đã thực hiện hành động khi công cụ tương ứng thực sự xác nhận. '
            'Khi không chắc chắn, hãy nói rõ giới hạn và đề nghị cách kiểm chứng an toàn.',
      );
      _engine = loadedEngine;
      _session = loadedSession;
      candidate = null;
      state = state.copyWith(
        isReady: true,
        isLoading: false,
        downloadProgress: 1,
        clearError: true,
      );
    } catch (error) {
      final failedEngine = candidate;
      candidate = null;
      if (failedEngine != null && !identical(failedEngine, _engine)) {
        await failedEngine.dispose();
      }
      if (!ref.mounted) return;
      state = state.copyWith(
        isReady: false,
        isLoading: false,
        clearProgress: true,
        error: 'Chưa thể tải hoặc khởi chạy mô hình AI. Kiểm tra Internet, dung lượng trống và bộ nhớ điện thoại rồi thử lại. Chi tiết: $error',
      );
    }
  }

  Future<bool> send(String prompt) async {
    final text = prompt.trim();
    final session = _session;
    if (text.isEmpty || !state.isReady || session == null || state.isGenerating) return false;

    final turn = ++_generation;
    state = state.copyWith(
      isGenerating: true,
      clearError: true,
      messages: [
        ...state.messages,
        NovaLocalAiMessage(role: NovaLocalMessageRole.user, text: text),
        const NovaLocalAiMessage(role: NovaLocalMessageRole.assistant, text: ''),
      ],
    );

    final completion = Completer<bool>();
    _activeCompletion = completion;
    try {
      _activeSubscription = session.create(
        [LlamaTextContent(text)],
        // Qwen3.5 0.8B is a compact phone model. Keep replies bounded and
        // disable reasoning traces so the main chat returns useful answers
        // without spending the whole token budget on internal thinking.
        params: const GenerationParams(
          maxTokens: 512,
          temp: 1.0,
          topK: 20,
          topP: 1.0,
          presencePenalty: 2.0,
          penalty: 1.0,
        ),
        enableThinking: false,
      ).listen(
        (chunk) {
          if (!ref.mounted || turn != _generation) return;
          final messages = [...state.messages];
          if (messages.isEmpty || messages.last.role != NovaLocalMessageRole.assistant) return;
          messages[messages.length - 1] = messages.last.copyWith(
            text: messages.last.text + chunk.text,
          );
          state = state.copyWith(messages: messages);
        },
        onError: (Object error, StackTrace stackTrace) {
          if (turn == _generation && ref.mounted) {
            final messages = [...state.messages];
            if (messages.isNotEmpty && messages.last.role == NovaLocalMessageRole.assistant) {
              messages[messages.length - 1] = messages.last.copyWith(
                text: messages.last.text.isEmpty
                    ? 'NOVA chưa thể tạo phản hồi. Bạn hãy thử lại.'
                    : messages.last.text,
              );
            }
            _generation++;
            state = state.copyWith(
              isGenerating: false,
              messages: messages,
              error: 'Lượt trả lời gặp lỗi. Bạn có thể gửi lại câu hỏi. Chi tiết: $error',
            );
          }
          if (!completion.isCompleted) completion.complete(false);
        },
        onDone: () {
          if (turn == _generation && ref.mounted) {
            final messages = [...state.messages];
            if (messages.isNotEmpty &&
                messages.last.role == NovaLocalMessageRole.assistant &&
                messages.last.text.trim().isEmpty) {
              messages[messages.length - 1] = messages.last.copyWith(
                text: 'Mô hình chưa tạo được nội dung trả lời. Hãy thử hỏi lại.',
              );
            }
            state = state.copyWith(isGenerating: false, messages: messages);
          }
          if (!completion.isCompleted) completion.complete(turn == _generation);
        },
        cancelOnError: true,
      );
    } catch (error) {
      if (turn == _generation && ref.mounted) {
        state = state.copyWith(
          isGenerating: false,
          error: 'Không thể bắt đầu lượt trả lời. Chi tiết: $error',
        );
      }
      if (!completion.isCompleted) completion.complete(false);
    }

    final ok = await completion.future;
    if (identical(_activeCompletion, completion)) _activeCompletion = null;
    _activeSubscription = null;
    return ok;
  }

  Future<void> cancel() async {
    if (!state.isGenerating) return;
    _generation++;
    final subscription = _activeSubscription;
    _activeSubscription = null;
    if (subscription != null) await subscription.cancel();

    final messages = [...state.messages];
    if (messages.isNotEmpty &&
        messages.last.role == NovaLocalMessageRole.assistant &&
        messages.last.text.trim().isEmpty) {
      messages[messages.length - 1] = messages.last.copyWith(text: 'Đã dừng lượt trả lời.');
    }
    state = state.copyWith(isGenerating: false, messages: messages);
    final completion = _activeCompletion;
    _activeCompletion = null;
    if (completion != null && !completion.isCompleted) completion.complete(false);
  }

  Future<void> resetConversation() async {
    if (state.isGenerating) await cancel();
    _session?.reset();
    state = state.copyWith(messages: const [], clearError: true);
  }
}
