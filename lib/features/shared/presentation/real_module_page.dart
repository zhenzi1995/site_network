import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/presentation/app_dialogs.dart';
import '../../../core/presentation/app_notice.dart';
import '../domain/real_module_models.dart';
import '../domain/real_module_repository.dart';
import 'real_module_controller.dart';

class RealModulePage extends StatelessWidget {
  const RealModulePage({
    required this.module,
    this.detailPathBuilder,
    super.key,
  });

  final RealModuleConfig module;
  final String Function(int id)? detailPathBuilder;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<RealModuleController>(
      create: (context) => RealModuleController(
        module: module,
        repository: context.read<RealModuleRepository>(),
      )..init(),
      child: _RealModuleView(
        module: module,
        detailPathBuilder: detailPathBuilder,
      ),
    );
  }
}

class _RealModuleView extends StatefulWidget {
  const _RealModuleView({
    required this.module,
    this.detailPathBuilder,
  });

  final RealModuleConfig module;
  final String Function(int id)? detailPathBuilder;

  @override
  State<_RealModuleView> createState() => _RealModuleViewState();
}

class _RealModuleViewState extends State<_RealModuleView> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<RealModuleController>(
      builder: (context, controller, _) {
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  widget.module.title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: SizedBox(
                        height: AppConstants.workbenchFilledButtonHeight,
                        child: TextField(
                          controller: _searchController,
                          textAlignVertical: TextAlignVertical.center,
                          decoration: const InputDecoration(
                            hintText: '输入关键词搜索',
                            isDense: true,
                            constraints: BoxConstraints.tightFor(
                              height: AppConstants.workbenchFilledButtonHeight,
                            ),
                          ),
                          onSubmitted: (value) =>
                              controller.fetch(keyword: value),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(
                            0, AppConstants.workbenchFilledButtonHeight),
                        maximumSize: Size(
                          double.infinity,
                          AppConstants.workbenchFilledButtonHeight,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 0,
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: controller.loading
                          ? null
                          : () => controller.fetch(
                                keyword: _searchController.text,
                              ),
                      child: const Text('查询'),
                    ),
                    const SizedBox(width: 8),
                    if (widget.module.enableCreate)
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(
                            0,
                            AppConstants.workbenchFilledButtonHeight,
                          ),
                          maximumSize: Size(
                            double.infinity,
                            AppConstants.workbenchFilledButtonHeight,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 0,
                          ),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: controller.loading
                            ? null
                            : () => _openEditor(context),
                        child: const Text('新增'),
                      ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: '刷新',
                      onPressed:
                          controller.loading ? null : () => controller.fetch(),
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
                if (controller.error != null) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(
                    controller.error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ],
                const SizedBox(height: 12),
                Expanded(
                  child: controller.loading
                      ? const Center(child: CircularProgressIndicator())
                      : ListView.separated(
                          itemCount: controller.rows.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final row = controller.rows[index];
                            final id = (row['id'] as int?) ?? 0;
                            return ListTile(
                              title: Text(_buildTitle(row)),
                              subtitle: Text(_buildSubtitle(row)),
                              trailing: Wrap(
                                spacing: 8,
                                children: <Widget>[
                                  if (widget.detailPathBuilder != null)
                                    TextButton(
                                      onPressed: () => context
                                          .go(widget.detailPathBuilder!(id)),
                                      child: const Text('详情'),
                                    ),
                                  TextButton(
                                    onPressed: () =>
                                        _openEditor(context, row: row),
                                    child: const Text('编辑'),
                                  ),
                                  if (widget.module.enableDelete)
                                    TextButton(
                                      onPressed: () async {
                                        final ok = await controller.delete(id);
                                        if (!context.mounted) {
                                          return;
                                        }
                                        if (!ok) {
                                          AppNotice.error(
                                            context,
                                            controller.error ?? '删除失败',
                                          );
                                        } else {
                                          AppNotice.success(context, '删除成功');
                                        }
                                      },
                                      child: const Text('删除'),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _buildTitle(Map<String, dynamic> row) {
    for (final field in widget.module.fields) {
      if (field.key == 'id') {
        continue;
      }
      final value = row[field.key]?.toString() ?? '';
      if (value.isNotEmpty) {
        return value;
      }
    }
    return '未命名记录';
  }

  String _buildSubtitle(Map<String, dynamic> row) {
    final parts = <String>[];
    for (final field in widget.module.fields.take(4)) {
      final value = row[field.key];
      if (value == null) {
        continue;
      }
      parts.add('${field.label}: $value');
    }
    return parts.join(' | ');
  }

  Future<void> _openEditor(
    BuildContext context, {
    Map<String, dynamic>? row,
  }) async {
    final controller = context.read<RealModuleController>();
    final formKey = GlobalKey<FormState>();
    final editors = <String, TextEditingController>{};

    for (final field in widget.module.fields) {
      if (field.key == 'id' || field.readonly) {
        continue;
      }
      editors[field.key] = TextEditingController(
        text: row?[field.key]?.toString() ?? '',
      );
    }

    await showAppDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(row == null
              ? '新增${widget.module.title}'
              : '编辑${widget.module.title}'),
          content: SizedBox(
            width: 520,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: widget.module.fields
                      .where((field) => field.key != 'id' && !field.readonly)
                      .map((field) {
                    final editor = editors[field.key]!;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: TextFormField(
                        controller: editor,
                        maxLines: field.type == RealFieldType.multiline ? 4 : 1,
                        decoration: InputDecoration(
                          hintText: field.label,
                          isDense: true,
                          constraints: field.type == RealFieldType.multiline
                              ? null
                              : const BoxConstraints.tightFor(
                                  height: AppConstants.monoLineFieldHeight,
                                ),
                        ),
                        validator: (value) {
                          if (field.required &&
                              (value == null || value.trim().isEmpty)) {
                            return '请输入${field.label}';
                          }
                          return null;
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () async {
                if (!formKey.currentState!.validate()) {
                  return;
                }
                final payload = <String, dynamic>{};
                for (final field in widget.module.fields) {
                  if (field.key == 'id' || field.readonly) {
                    continue;
                  }
                  final text = editors[field.key]!.text.trim();
                  if (field.type == RealFieldType.number) {
                    payload[field.key] = int.tryParse(text) ?? 0;
                  } else {
                    payload[field.key] = text;
                  }
                }
                final bool ok;
                if (row == null) {
                  ok = await controller.create(payload);
                } else {
                  final id = (row['id'] as int?) ?? 0;
                  ok = await controller.update(id, payload);
                }
                if (!dialogContext.mounted) {
                  return;
                }
                if (!ok) {
                  AppNotice.error(dialogContext, controller.error ?? '保存失败');
                  return;
                }
                Navigator.of(dialogContext).pop();
                AppNotice.success(context, row == null ? '新增成功' : '编辑成功');
              },
              child: const Text('保存'),
            ),
          ],
        );
      },
    );

    for (final entry in editors.entries) {
      entry.value.dispose();
    }
  }
}
