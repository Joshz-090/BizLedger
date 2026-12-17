import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/l10n/locale_controller.dart';
import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/ai/data/ai_repository.dart';
import 'package:bizledger/features/ai/domain/ai_model.dart';
import 'package:bizledger/features/ai/presentation/ai_controller.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';

class AIAssistantHomeScreen extends ConsumerWidget {
  const AIAssistantHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final biz = ref.watch(activeBusinessProvider);
    if (biz == null) {
      return const Scaffold(
        body: EmptyStateView(
          icon: Icons.storefront_outlined,
          title: 'No business selected',
          subtitle: 'Select a business to use the AI Business Assistant.',
        ),
      );
    }

    final convsAsync = ref.watch(aiConversationsProvider);
    final sugAsync = ref.watch(aiSuggestionsProvider);
    final insightsAsync = ref.watch(aiInsightsProvider);
    final canUse = biz.hasPermission('ai:use');
    final theme = Theme.of(context);
    final s = ref.watch(appStringsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.tr('AI Business Assistant')),
        actions: [
          IconButton(
            tooltip: s.tr('Action Proposals'),
            onPressed: () => context.push('/ai/proposals'),
            icon: const Icon(Icons.approval_outlined),
          ),
          IconButton(
            tooltip: s.tr('AI Usage & Settings'),
            onPressed: () => context.push('/ai/settings'),
            icon: const Icon(Icons.tune_rounded),
          ),
        ],
      ),
      floatingActionButton: canUse
          ? FloatingActionButton.extended(
              heroTag: 'ai_new_chat_fab',
              onPressed: () => _startNewConversation(context, ref, biz.id),
              icon: const Icon(Icons.auto_awesome_rounded),
              label: Text(s.tr('New Chat')),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(aiConversationsProvider);
          ref.invalidate(aiSuggestionsProvider);
          ref.invalidate(aiInsightsProvider);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
          children: [
            Card(
              color: theme.colorScheme.primaryContainer.withValues(alpha: 0.45),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: theme.colorScheme.primary,
                  child: const Icon(
                    Icons.psychology_alt_outlined,
                    color: Colors.white,
                  ),
                ),
                title: Text(
                  'Context: ${biz.name}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '${biz.defaultCurrency} • Role: ${biz.roleCode} • Read-only grounded analysis',
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.approval_outlined),
                title: Text(s.tr('AI Action Proposals')),
                subtitle: const Text(
                  'Review, approve, or reject proposed stock adjustments, expenses & purchases.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/ai/proposals'),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Suggested Questions',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            sugAsync.when(
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text('Could not load suggestions: $e'),
              data: (suggestions) {
                if (suggestions.isEmpty) {
                  return const Text(
                    'No AI prompts available for your current permissions.',
                  );
                }
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in suggestions)
                      ActionChip(
                        avatar: const Icon(Icons.chat_bubble_outline, size: 16),
                        label: Text(s.title),
                        onPressed: canUse
                            ? () => _startNewConversation(
                                context,
                                ref,
                                biz.id,
                                initialPrompt: s.prompt,
                              )
                            : null,
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 20),
            Text(
              'Business Insights & Recommendations',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            insightsAsync.when(
              loading: () => const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Analyzing business signals...'),
                ),
              ),
              error: (e, _) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text('Insights unavailable: $e'),
                ),
              ),
              data: (res) {
                final items = res?.insights ?? const [];
                if (items.isEmpty) {
                  return const Card(
                    child: ListTile(
                      leading: Icon(
                        Icons.verified_outlined,
                        color: AppTheme.successGreen,
                      ),
                      title: Text('Operations look healthy'),
                      subtitle: Text(
                        'No overdue debts, expense spikes, or low-stock warnings detected.',
                      ),
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final item in items) _InsightCard(item: item),
                  ],
                );
              },
            ),
            const SizedBox(height: 20),
            Text(
              'Conversation History',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            convsAsync.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorStateView(
                message: e.toString(),
                onRetry: () => ref.invalidate(aiConversationsProvider),
              ),
              data: (convs) {
                if (convs.isEmpty) {
                  return const Card(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text(
                        'No conversations yet. Tap "New Chat" or pick a suggested question above.',
                      ),
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final c in convs)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: const Icon(Icons.forum_outlined),
                          title: Text(
                            c.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            'Updated ${Formatters.dateTime(c.lastMessageAt)}',
                          ),
                          trailing: PopupMenuButton<String>(
                            onSelected: (action) async {
                              if (action == 'rename') {
                                await _renameConversation(
                                  context,
                                  ref,
                                  biz.id,
                                  c,
                                );
                              } else if (action == 'delete') {
                                await ref
                                    .read(aiRepositoryProvider)
                                    .deleteConversation(biz.id, c.id);
                                ref.invalidate(aiConversationsProvider);
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'rename',
                                child: Text('Rename'),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Delete'),
                              ),
                            ],
                          ),
                          onTap: () => context.push('/ai/chat/${c.id}'),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _startNewConversation(
    BuildContext context,
    WidgetRef ref,
    String businessId, {
    String? initialPrompt,
  }) async {
    try {
      final conv = await ref
          .read(aiRepositoryProvider)
          .createConversation(businessId);
      ref.invalidate(aiConversationsProvider);
      if (!context.mounted) return;
      final q = initialPrompt != null
          ? '?prompt=${Uri.encodeQueryComponent(initialPrompt)}'
          : '';
      context.push('/ai/chat/${conv.id}$q');
    } catch (e) {
      if (context.mounted) {
        showAppSnackBar(context, e.toString(), isError: true);
      }
    }
  }

  Future<void> _renameConversation(
    BuildContext context,
    WidgetRef ref,
    String businessId,
    AIConversationModel conv,
  ) async {
    final ctrl = TextEditingController(text: conv.title);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Conversation'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(labelText: 'Title'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () async {
              final text = ctrl.text.trim();
              if (text.isEmpty) return;
              await ref
                  .read(aiRepositoryProvider)
                  .renameConversation(businessId, conv.id, text);
              ref.invalidate(aiConversationsProvider);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

class _InsightCard extends StatelessWidget {
  const _InsightCard({required this.item});

  final AIBusinessInsightModel item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = switch (item.severity) {
      'critical' => AppTheme.errorRed,
      'warning' => AppTheme.warningAmber,
      _ => theme.colorScheme.primary,
    };

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.lightbulb_outline_rounded, size: 18, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item.title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Chip(
                  label: Text(
                    item.category.toUpperCase(),
                    style: const TextStyle(fontSize: 10),
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              item.finding,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              'Data: ${item.supportingData}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 4),
            Text(
              'Why it matters: ${item.whyItMatters}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Suggested step: ${item.nextStep}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: accent,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (item.limitation != null) ...[
              const SizedBox(height: 4),
              Text(
                'Note: ${item.limitation}',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontStyle: FontStyle.italic,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
