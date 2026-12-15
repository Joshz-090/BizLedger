import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/ai/data/ai_repository.dart';
import 'package:bizledger/features/ai/domain/ai_model.dart';
import 'package:bizledger/features/ai/presentation/ai_controller.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/inventory/presentation/inventory_controller.dart';
import 'package:bizledger/features/notifications/presentation/notification_controller.dart';
import 'package:bizledger/features/products/presentation/product_controller.dart';
import 'package:bizledger/features/purchases/presentation/purchase_controller.dart';

class AIProposalsScreen extends ConsumerWidget {
  const AIProposalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final biz = ref.watch(activeBusinessProvider);
    if (biz == null) {
      return const Scaffold(
        body: EmptyStateView(
          icon: Icons.storefront_outlined,
          title: 'No business selected',
          subtitle: 'Select a business to review AI action proposals.',
        ),
      );
    }

    final statusFilter = ref.watch(aiProposalFilterProvider);
    final proposalsAsync = ref.watch(aiProposalsProvider);
    final canApprove = biz.hasPermission('ai:approve');

    return Scaffold(
      appBar: AppBar(title: const Text('AI Action Proposals')),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                for (final entry in <(String?, String)>[
                  (null, 'All'),
                  ('pending', 'Pending'),
                  ('executed', 'Executed'),
                  ('rejected', 'Rejected'),
                  ('failed', 'Failed'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(entry.$2),
                      selected: statusFilter == entry.$1,
                      onSelected: (_) => ref
                          .read(aiProposalFilterProvider.notifier)
                          .state = entry.$1,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: proposalsAsync.when(
              loading: () => const LoadingView(message: 'Loading AI proposals...'),
              error: (err, _) => ErrorStateView(
                message: err.toString(),
                onRetry: () => ref.invalidate(aiProposalsProvider),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.approval_outlined,
                    title: 'No AI action proposals',
                    subtitle:
                        'Ask the AI assistant to propose a restock adjustment, purchase draft, or expense draft to review it here.',
                  );
                }
                return RefreshIndicator(
                  onRefresh: () async => ref.invalidate(aiProposalsProvider),
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, idx) => _ProposalCard(
                      proposal: items[idx],
                      businessId: biz.id,
                      canApprove: canApprove,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ProposalCard extends ConsumerStatefulWidget {
  const _ProposalCard({
    required this.proposal,
    required this.businessId,
    required this.canApprove,
  });

  final AIActionProposalModel proposal;
  final String businessId;
  final bool canApprove;

  @override
  ConsumerState<_ProposalCard> createState() => _ProposalCardState();
}

class _ProposalCardState extends ConsumerState<_ProposalCard> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.proposal;
    final theme = Theme.of(context);
    final statusColor = _statusColor(p.status);
    final impact = p.preview['impact']?.toString();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    p.title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    p.status.toUpperCase(),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(p.rationale),
            if (impact != null) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.5,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Impact Preview: $impact\nRisk: ${p.riskLevel.toUpperCase()} • Created ${Formatters.dateTime(p.createdAt)}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
            if (p.resultSummary != null) ...[
              const SizedBox(height: 8),
              Text(
                p.resultSummary!,
                style: TextStyle(
                  fontSize: 12,
                  color: p.status == 'failed'
                      ? AppTheme.errorRed
                      : AppTheme.successGreen,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (p.rejectionReason != null) ...[
              const SizedBox(height: 8),
              Text(
                'Rejection reason: ${p.rejectionReason}',
                style: TextStyle(fontSize: 12, color: AppTheme.errorRed),
              ),
            ],
            if (p.status == 'pending' && widget.canApprove) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 42),
                      ),
                      onPressed: _busy ? null : _reject,
                      child: const Text('Reject'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 42),
                      ),
                      onPressed: _busy ? null : _approve,
                      child: Text(_busy ? 'Running...' : 'Approve & Execute'),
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

  Future<void> _approve() async {
    setState(() => _busy = true);
    try {
      final res = await ref
          .read(aiRepositoryProvider)
          .approveProposal(widget.businessId, widget.proposal.id);
      ref.invalidate(aiProposalsProvider);
      ref.invalidate(productsProvider);
      ref.invalidate(inventorySummaryProvider);
      ref.invalidate(purchasesProvider);
      ref.invalidate(notificationsListProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.status == 'executed'
                ? (res.resultSummary ?? 'AI proposal executed.')
                : 'Execution ${res.status}: ${res.resultSummary ?? ''}',
          ),
        ),
      );
    } catch (exc) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$exc')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reject() async {
    setState(() => _busy = true);
    try {
      await ref
          .read(aiRepositoryProvider)
          .rejectProposal(widget.businessId, widget.proposal.id);
      ref.invalidate(aiProposalsProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('AI proposal rejected.')),
      );
    } catch (exc) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$exc')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Color _statusColor(String status) {
    return switch (status) {
      'pending' => AppTheme.warningAmber,
      'executed' => AppTheme.successGreen,
      'rejected' || 'failed' => AppTheme.errorRed,
      _ => AppTheme.primaryEmerald,
    };
  }
}
