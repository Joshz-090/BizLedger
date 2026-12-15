import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/widgets/biz_markdown.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/ai/data/ai_repository.dart';
import 'package:bizledger/features/ai/domain/ai_model.dart';
import 'package:bizledger/features/ai/presentation/ai_controller.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';

class AIChatScreen extends ConsumerStatefulWidget {
  const AIChatScreen({
    super.key,
    required this.conversationId,
    this.initialPrompt,
  });

  final String conversationId;
  final String? initialPrompt;

  @override
  ConsumerState<AIChatScreen> createState() => _AIChatScreenState();
}

class _AIChatScreenState extends ConsumerState<AIChatScreen> {
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  bool _sending = false;
  String? _failedPrompt;
  String? _errorText;
  bool _initialSent = false;

  @override
  void initState() {
    super.initState();
    final seed = widget.initialPrompt?.trim();
    if (seed != null && seed.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_initialSent && mounted) {
          _initialSent = true;
          _submitPrompt(seed);
        }
      });
    }
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitPrompt(String promptText) async {
    final text = promptText.trim();
    final biz = ref.read(activeBusinessProvider);
    if (text.isEmpty || biz == null || _sending) return;

    setState(() {
      _sending = true;
      _errorText = null;
      _failedPrompt = null;
    });

    try {
      await ref
          .read(aiRepositoryProvider)
          .sendMessage(biz.id, widget.conversationId, text);
      _inputCtrl.clear();
      ref.invalidate(aiMessagesProvider(widget.conversationId));
      ref.invalidate(aiConversationsProvider);
      ref.invalidate(aiUsageProvider);
      if (mounted) {
        ref.invalidate(aiProposalsProvider);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollCtrl.hasClients) {
          _scrollCtrl.animateTo(
            _scrollCtrl.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          );
        }
      });
    } catch (e) {
      // Preserve prompt on failure so user never loses work and can retry safely
      if (_inputCtrl.text.trim().isEmpty) {
        _inputCtrl.text = text;
      }
      setState(() {
        _failedPrompt = text;
        _errorText = e.toString();
      });
      ref.invalidate(aiMessagesProvider(widget.conversationId));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final biz = ref.watch(activeBusinessProvider);
    final messagesAsync = ref.watch(aiMessagesProvider(widget.conversationId));
    final suggestions = ref.watch(aiSuggestionsProvider).valueOrNull ?? const [];
    final theme = Theme.of(context);

    if (biz == null) {
      return const Scaffold(
        body: EmptyStateView(
          icon: Icons.storefront_outlined,
          title: 'No active business',
          subtitle: 'Select a business to chat.',
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('BizLedger AI', style: TextStyle(fontSize: 16)),
            Text(
              '${biz.name} • ${biz.defaultCurrency}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: messagesAsync.when(
              loading: () => const LoadingView(message: 'Loading conversation...'),
              error: (e, _) => ErrorStateView(
                message: e.toString(),
                onRetry: () =>
                    ref.invalidate(aiMessagesProvider(widget.conversationId)),
              ),
              data: (messages) {
                if (messages.isEmpty && !_sending) {
                  return ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      const SizedBox(height: 16),
                      const Icon(Icons.auto_awesome_outlined, size: 42),
                      const SizedBox(height: 12),
                      Text(
                        'Ask anything about ${biz.name}',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Answers are retrieved directly from verified sales, inventory, finance, and analytics records.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 18),
                      if (suggestions.isNotEmpty)
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            for (final s in suggestions.take(6))
                              ActionChip(
                                label: Text(s.prompt),
                                onPressed: () => _submitPrompt(s.prompt),
                              ),
                          ],
                        ),
                    ],
                  );
                }

                return ListView.builder(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.all(14),
                  itemCount: messages.length + (_sending ? 1 : 0),
                  itemBuilder: (_, idx) {
                    if (idx == messages.length && _sending) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            SizedBox(width: 10),
                            Text('Analyzing business data...'),
                          ],
                        ),
                      );
                    }
                    return _MessageBubble(message: messages[idx]);
                  },
                );
              },
            ),
          ),
          if (_errorText != null)
            Container(
              width: double.infinity,
              color: AppTheme.errorRed.withValues(alpha: 0.12),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  const Icon(Icons.error_outline, color: AppTheme.errorRed, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _errorText!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppTheme.errorRed,
                      ),
                    ),
                  ),
                  if (_failedPrompt != null)
                    TextButton(
                      onPressed: _sending ? null : () => _submitPrompt(_failedPrompt!),
                      child: const Text('Retry'),
                    ),
                ],
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inputCtrl,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (val) => _submitPrompt(val),
                      decoration: const InputDecoration(
                        hintText: 'Ask about profit, cash flow, sales, stock...',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 46),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: _sending ? null : () => _submitPrompt(_inputCtrl.text),
                    child: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});

  final AIMessageModel message;

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == 'user';
    final theme = Theme.of(context);
    final bg = isUser
        ? theme.colorScheme.primary
        : theme.colorScheme.surfaceContainerHighest;
    final fg = isUser ? Colors.white : theme.colorScheme.onSurface;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.86,
        ),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isUser)
              Text(message.content, style: TextStyle(color: fg))
            else
              BizMarkdownText(data: message.content, textColor: fg),
            if (!isUser &&
                (message.structuredData?['proposals'] as List?)?.isNotEmpty ==
                    true) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 36),
                ),
                onPressed: () => context.push('/ai/proposals'),
                icon: const Icon(Icons.approval_outlined, size: 16),
                label: const Text('Review Action Proposal'),
              ),
            ],
            if (!isUser) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (message.referencedTools.isNotEmpty)
                    Flexible(
                      child: Text(
                        'Tools: ${message.referencedTools.join(', ')}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: message.content));
                      showAppSnackBar(context, 'Copied response');
                    },
                    child: Icon(
                      Icons.copy_rounded,
                      size: 15,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
