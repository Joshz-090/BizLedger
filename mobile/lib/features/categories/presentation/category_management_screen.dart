import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/core/utils/validators.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/categories/domain/category_model.dart';
import 'package:bizledger/features/categories/presentation/category_controller.dart';

/// Screen 12: Create, edit, search, nest, and archive product categories.
class CategoryManagementScreen extends ConsumerStatefulWidget {
  const CategoryManagementScreen({super.key});

  @override
  ConsumerState<CategoryManagementScreen> createState() =>
      _CategoryManagementScreenState();
}

class _CategoryManagementScreenState
    extends ConsumerState<CategoryManagementScreen> {
  bool _showArchived = false;
  final _searchCtrl = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _searchCtrl.text = ref.read(categorySearchProvider);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String val) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) {
        ref.read(categorySearchProvider.notifier).state = val;
      }
    });
  }

  Future<void> _openCategoryDialog({
    CategoryModel? existing,
    required List<CategoryModel> allActive,
  }) async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    String? parentId = existing?.parentCategoryId;
    bool saving = false;

    final eligibleParents = allActive
        .where((c) => !c.isArchived && c.id != existing?.id)
        .toList(growable: false);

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
                    DropdownButtonFormField<String?>(
                      initialValue: eligibleParents.any((c) => c.id == parentId)
                          ? parentId
                          : null,
                      decoration: const InputDecoration(
                        labelText: 'Parent Category (optional)',
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('None (Top-level)'),
                        ),
                        for (final p in eligibleParents)
                          DropdownMenuItem<String?>(
                            value: p.id,
                            child: Text(p.name),
                          ),
                      ],
                      onChanged: (v) => setDialogState(() => parentId = v),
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
                                parentCategoryId: parentId,
                              );
                            } else {
                              await actions.update(
                                existing.id,
                                name: nameCtrl.text,
                                description: descCtrl.text,
                                parentCategoryId: parentId,
                                includeParent: true,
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
    final activeForParents =
        ref.watch(categoriesProvider(false)).valueOrNull ?? const [];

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
              onPressed: () =>
                  _openCategoryDialog(allActive: activeForParents),
              icon: const Icon(Icons.add),
              label: const Text('New Category'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _searchCtrl,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: 'Search categories...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchCtrl.clear();
                          ref.read(categorySearchProvider.notifier).state = '';
                          setState(() {});
                        },
                      )
                    : null,
              ),
            ),
          ),
          Expanded(
            child: categoriesAsync.when(
              loading: () =>
                  const LoadingView(message: 'Loading categories...'),
              error: (err, _) => ErrorStateView(
                message: err.toString(),
                onRetry: () =>
                    ref.invalidate(categoriesProvider(_showArchived)),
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
                    onAction: canWrite
                        ? () => _openCategoryDialog(allActive: activeForParents)
                        : null,
                  );
                }

                final nameById = {
                  for (final c in activeForParents) c.id: c.name,
                };

                return RefreshIndicator(
                  onRefresh: () async =>
                      ref.invalidate(categoriesProvider(_showArchived)),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    itemCount: categories.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final cat = categories[index];
                      final parentName = cat.parentCategoryId != null
                          ? nameById[cat.parentCategoryId]
                          : null;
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
                          subtitle: Text(
                            [
                              if (parentName != null) 'Parent: $parentName',
                              if (cat.description != null) cat.description!,
                              if (parentName == null && cat.description == null)
                                (cat.isArchived
                                    ? 'Archived'
                                    : 'Active category'),
                            ].join(' • '),
                          ),
                          trailing: canWrite
                              ? PopupMenuButton<String>(
                                  onSelected: (value) async {
                                    try {
                                      if (value == 'edit') {
                                        await _openCategoryDialog(
                                          existing: cat,
                                          allActive: activeForParents,
                                        );
                                      } else if (value == 'archive') {
                                        await ref
                                            .read(categoryActionsProvider)
                                            .setArchived(
                                              cat.id,
                                              archived: true,
                                            );
                                        if (context.mounted) {
                                          showAppSnackBar(
                                            context,
                                            'Category archived',
                                          );
                                        }
                                      } else if (value == 'restore') {
                                        await ref
                                            .read(categoryActionsProvider)
                                            .setArchived(
                                              cat.id,
                                              archived: false,
                                            );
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
          ),
        ],
      ),
    );
  }
}
