import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/ai/presentation/ai_controller.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';

class AISettingsScreen extends ConsumerWidget {
  const AISettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final biz = ref.watch(activeBusinessProvider);
    final usageAsync = ref.watch(aiUsageProvider);
    final theme = Theme.of(context);

    if (biz == null) {
      return const Scaffold(
        body: EmptyStateView(
          icon: Icons.storefront_outlined,
          title: 'No business selected',
          subtitle: 'Select a business to view AI usage.',
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('AI Usage & Safety')),
      body: usageAsync.when(
        loading: () => const LoadingView(message: 'Loading AI quota...'),
        error: (e, _) => ErrorStateView(
          message: e.toString(),
          onRetry: () => ref.invalidate(aiUsageProvider),
        ),
        data: (usage) {
          if (usage == null) return const LoadingView();
          final ratio = usage.dailyTokenLimit > 0
              ? (usage.tokensUsedToday / usage.dailyTokenLimit).clamp(0.0, 1.0)
              : 0.0;
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(aiUsageProvider),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: ListTile(
                    leading: Icon(
                      usage.isConfigured
                          ? Icons.check_circle_outline
                          : Icons.warning_amber_rounded,
                      color: usage.isConfigured
                          ? AppTheme.successGreen
                          : AppTheme.warningAmber,
                    ),
                    title: Text(
                      'Provider: ${usage.provider.toUpperCase()}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      'Model: ${usage.model} • ${usage.isConfigured ? 'Configured on backend' : 'API key missing on backend'}',
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Daily Business Token Budget',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 10),
                        LinearProgressIndicator(value: ratio, minHeight: 8),
                        const SizedBox(height: 8),
                        Text(
                          '${usage.tokensUsedToday} / ${usage.dailyTokenLimit} tokens used today (${usage.requestsToday} request(s))',
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Rate limit: ${usage.rateLimitPerMinute} requests/min • All-time tokens: ${usage.totalTokensAllTime}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Security & Read-Only Guarantees',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        SizedBox(height: 8),
                        Text('• All AI provider keys remain exclusively on the backend server.'),
                        SizedBox(height: 4),
                        Text('• Phase 5 AI tools are 100% read-only and enforce your RBAC permissions.'),
                        SizedBox(height: 4),
                        Text('• Conversations are private to your user account and active business.'),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
