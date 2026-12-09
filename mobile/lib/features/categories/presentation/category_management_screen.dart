import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/core/utils/validators.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/categories/domain/category_model.dart';
import 'package:bizledger/features/categories/presentation/category_controller.dart';

/// Screen 12: Create, edit, list, and archive product categories.
class CategoryManagementScreen extends ConsumerStatefulWidget {
  const CategoryManagementScreen({super.key});

  @override
  ConsumerState<CategoryManagementScreen> createState() =>
      _CategoryManagementScreenState();
}

class _CategoryManagementScreenState
    extends ConsumerState<CategoryManagementScreen> {
  bool _showArchived = false;

  Future<void> _openCategoryDialog({CategoryModel? existing}) async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(existing == null ? 'New Category' : 'Edit Category'),
              content: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Category Name *',
                      ),
                      validator: (v) =>
                          Validators.requiredText(v, label: 'Category name'),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: descCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Description (optional)',
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: saving
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) return;
                          setDialogState(() => saving = true);
                          try {
                            final actions = ref.read(categoryActionsProvider);
                            if (existing == null) {
                              await actions.create(
                                name: nameCtrl.text,
                                description: descCtrl.text,
                              );
                            } else {
                              await actions.update(
                                existing.id,
                                name: nameCtrl.text,
                                description: descCtrl.text,
                              );
                            }
                            if (dialogContext.mounted) {
                              Navigator.pop(dialogContext);
                            }
                            if (mounted) {
                              showAppSnackBar(
                                this.context,
                                existing == null
                                    ? 'Category created'
                                    : 'Category updated',
                              );
                            }
                          } catch (exc) {
                            setDialogState(() => saving = false);
                            if (mounted) {
                              showAppSnackBar(
                                this.context,
                                exc.toString(),
                                isError: true,
                              );
                            }
                          }
                        },
                  child: Text(saving ? 'Saving...' : 'Save'),
                ),
              ],
            );
          },
        );
      },
    );

    nameCtrl.dispose();
    descCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeBiz = ref.watch(activeBusinessProvider);
    final canWrite = activeBiz?.hasPermission('category:write') ?? false;
    final categoriesAsync = ref.watch(categoriesProvider(_showArchived));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Categories'),
        actions: [
          FilterChip(
            label: const Text('Archived'),
            selected: _showArchived,
            onSelected: (v) => setState(() => _showArchived = v),
          ),
          const SizedBox(width: 12),
        ],
      ),
      floatingActionButton: canWrite
          ? FloatingActionButton.extended(
              onPressed: () => _openCategoryDialog(),
              icon: const Icon(Icons.add),
              label: const Text('New Category'),
            )
          : null,
      body: categoriesAsync.when(
        loading: () => const LoadingView(message: 'Loading categories...'),
        error: (err, _) => ErrorStateView(
          message: err.toString(),
          onRetry: () => ref.invalidate(categoriesProvider(_showArchived)),
        ),
        data: (categories) {
          if (categories.isEmpty) {
            return EmptyStateView(
              icon: Icons.category_outlined,
              title: _showArchived
                  ? 'No categories found'
                  : 'No active categories yet',
              subtitle:
                  'Group your products into categories like Grains, Beverages, or Electronics.',
              actionLabel: canWrite ? 'Create Category' : null,
              onAction: canWrite ? () => _openCategoryDialog() : null,
            );
          }

          return RefreshIndicator(
            onRefresh: () async =>
                ref.invalidate(categoriesProvider(_showArchived)),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              itemCount: categories.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final cat = categories[index];
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      child: Icon(
                        cat.isArchived
                            ? Icons.archive_outlined
                            : Icons.label_outline,
                      ),
                    ),
                    title: Text(
                      cat.name,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        decoration: cat.isArchived
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                    subtitle: cat.description != null
                        ? Text(cat.description!)
                        : Text(cat.isArchived ? 'Archived' : 'Active category'),
                    trailing: canWrite
                        ? PopupMenuButton<String>(
                            onSelected: (value) async {
                              try {
                                if (value == 'edit') {
                                  await _openCategoryDialog(existing: cat);
                                } else if (value == 'archive') {
                                  await ref
                                      .read(categoryActionsProvider)
                                      .setArchived(cat.id, archived: true);
                                  if (context.mounted) {
                                    showAppSnackBar(
                                      context,
                                      'Category archived',
                                    );
                                  }
                                } else if (value == 'restore') {
                                  await ref
                                      .read(categoryActionsProvider)
                                      .setArchived(cat.id, archived: false);
                                  if (context.mounted) {
                                    showAppSnackBar(
                                      context,
                                      'Category restored',
                                    );
                                  }
                                }
                              } catch (exc) {
                                if (context.mounted) {
                                  showAppSnackBar(
                                    context,
                                    exc.toString(),
                                    isError: true,
                                  );
                                }
                              }
                            },
                            itemBuilder: (_) => [
                              const PopupMenuItem(
                                value: 'edit',
                                child: Text('Edit'),
                              ),
                              if (!cat.isArchived)
                                const PopupMenuItem(
                                  value: 'archive',
                                  child: Text('Archive'),
                                )
                              else
                                const PopupMenuItem(
                                  value: 'restore',
                                  child: Text('Restore'),
                                ),
                            ],
                          )
                        : null,
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
