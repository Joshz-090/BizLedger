import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/integrations/data/integration_repository.dart';
import 'package:bizledger/features/integrations/domain/integration_model.dart';
import 'package:bizledger/features/integrations/presentation/integration_controller.dart';

class SmartIntegrationsScreen extends ConsumerWidget {
  const SmartIntegrationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final biz = ref.watch(activeBusinessProvider);
    if (biz == null) {
      return const Scaffold(
        body: EmptyStateView(
          icon: Icons.storefront_outlined,
          title: 'No business selected',
          subtitle: 'Select a business to manage integrations.',
        ),
      );
    }

    final canManage = biz.hasPermission('integrations:manage');

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Smart Integrations'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Providers & CSV'),
              Tab(text: 'Sync Logs'),
            ],
          ),
        ),
        floatingActionButton: canManage
            ? FloatingActionButton.extended(
                heroTag: 'csv_import_fab',
                onPressed: () => _showCsvImportDialog(context, ref, biz.id),
                icon: const Icon(Icons.upload_file_outlined),
                label: const Text('Import CSV'),
              )
            : null,
        body: const TabBarView(
          children: [_ProvidersTab(), _SyncLogsTab()],
        ),
      ),
    );
  }

  Future<void> _showCsvImportDialog(
    BuildContext context,
    WidgetRef ref,
    String businessId,
  ) async {
    final csvCtrl = TextEditingController(
      text: 'type,amount,reference,description\ncredit,1500.00,FT1001,Customer transfer\n',
    );
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import Bank / Mobile Money CSV'),
        content: TextField(
          controller: csvCtrl,
          maxLines: 6,
          decoration: const InputDecoration(
            labelText: 'CSV Rows (routed to SMS Review Queue)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () async {
              try {
                final count = await ref
                    .read(integrationRepositoryProvider)
                    .importCsvTransactions(
                      businessId,
                      csvCtrl.text.trim(),
                      providerHint: 'CBE',
                    );
                ref.invalidate(smsCandidatesProvider);
                ref.invalidate(integrationSyncLogsProvider);
                if (ctx.mounted) Navigator.pop(ctx);
                if (context.mounted) {
                  showAppSnackBar(
                    context,
                    'Queued $count row(s) for review in SMS Intelligence.',
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  showAppSnackBar(context, e.toString(), isError: true);
                }
              }
            },
            child: const Text('Queue Rows'),
          ),
        ],
      ),
    );
  }
}

class _ProvidersTab extends ConsumerWidget {
  const _ProvidersTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final biz = ref.watch(activeBusinessProvider)!;
    final catalogAsync = ref.watch(integrationProvidersCatalogProvider);
    final configuredAsync = ref.watch(businessIntegrationsProvider);
    final canManage = biz.hasPermission('integrations:manage');
    final theme = Theme.of(context);

    return catalogAsync.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorStateView(message: e.toString()),
      data: (providers) {
        final configuredMap = {
          for (final c in configuredAsync.valueOrNull ?? const <BusinessIntegrationModel>[])
            c.providerCode: c,
        };
        return RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(integrationProvidersCatalogProvider);
            ref.invalidate(businessIntegrationsProvider);
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
            children: [
              for (final p in providers) ...[
                Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                p.name,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Chip(
                              label: Text(
                                (configuredMap[p.code]?.status ?? 'inactive')
                                    .toUpperCase(),
                                style: const TextStyle(fontSize: 10),
                              ),
                              backgroundColor:
                                  configuredMap[p.code]?.status == 'active'
                                      ? AppTheme.successGreen.withValues(
                                          alpha: 0.14,
                                        )
                                      : null,
                              visualDensity: VisualDensity.compact,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${p.category.toUpperCase()} • ${p.isLiveSupported ? 'Live + Sandbox' : 'Sandbox / Manual Ready'}',
                          style: theme.textTheme.labelSmall,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          p.limitationsNote,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 38),
                              ),
                              onPressed: () async {
                                final (ok, msg) = await ref
                                    .read(integrationRepositoryProvider)
                                    .testIntegration(biz.id, p.code);
                                if (context.mounted) {
                                  showAppSnackBar(
                                    context,
                                    msg,
                                    isError: !ok,
                                  );
                                }
                              },
                              child: const Text('Test'),
                            ),
                            if (canManage) ...[
                              const SizedBox(width: 8),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 38),
                                ),
                                onPressed: () => _showConfigureDialog(
                                  context,
                                  ref,
                                  biz.id,
                                  p,
                                ),
                                child: const Text('Configure'),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _showConfigureDialog(
    BuildContext context,
    WidgetRef ref,
    String businessId,
    IntegrationProviderModel provider,
  ) async {
    final keyNameCtrl = TextEditingController(
      text: provider.code == 'telebirr'
          ? 'merchant_app_id'
          : (provider.code == 'cbe' ? 'account_alias' : 'public_key'),
    );
    final keyValCtrl = TextEditingController();
    final whCtrl = TextEditingController();
    var env = 'sandbox';

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text('Configure ${provider.name}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: env,
                  decoration: const InputDecoration(labelText: 'Environment'),
                  items: const [
                    DropdownMenuItem(value: 'sandbox', child: Text('Sandbox')),
                    DropdownMenuItem(
                      value: 'production',
                      child: Text('Production'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => env = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: keyNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Config Key Name',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: keyValCtrl,
                  decoration: const InputDecoration(labelText: 'Config Value'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: whCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Webhook Secret (optional)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () async {
                try {
                  await ref
                      .read(integrationRepositoryProvider)
                      .configureIntegration(businessId, provider.code, {
                        'environment': env,
                        'status': 'active',
                        'config': {
                          if (keyNameCtrl.text.trim().isNotEmpty &&
                              keyValCtrl.text.trim().isNotEmpty)
                            keyNameCtrl.text.trim(): keyValCtrl.text.trim(),
                        },
                        if (whCtrl.text.trim().isNotEmpty)
                          'webhook_secret': whCtrl.text.trim(),
                      });
                  ref.invalidate(businessIntegrationsProvider);
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  if (context.mounted) {
                    showAppSnackBar(context, e.toString(), isError: true);
                  }
                }
              },
              child: const Text('Save Encrypted'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SyncLogsTab extends ConsumerWidget {
  const _SyncLogsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(integrationSyncLogsProvider);
    return async.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorStateView(message: e.toString()),
      data: (logs) {
        if (logs.isEmpty) {
          return const EmptyStateView(
            icon: Icons.sync_outlined,
            title: 'No integration logs yet',
            subtitle: 'CSV imports, exports, and verified webhooks appear here.',
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: logs.length,
          itemBuilder: (_, idx) {
            final l = logs[idx];
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: Icon(
                  l.status == 'success'
                      ? Icons.check_circle_outline
                      : Icons.warning_amber_rounded,
                ),
                title: Text('${l.direction.toUpperCase()} • ${l.message}'),
                subtitle: Text(
                  'Processed: ${l.recordsProcessed} • Failed: ${l.recordsFailed} • ${Formatters.dateTime(l.createdAt)}',
                ),
              ),
            );
          },
        );
      },
    );
  }
}
