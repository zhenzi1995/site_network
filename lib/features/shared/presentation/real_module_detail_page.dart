import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/presentation/app_notice.dart';
import '../domain/real_module_models.dart';
import '../domain/real_module_repository.dart';

class RealModuleDetailPage extends StatefulWidget {
  const RealModuleDetailPage({
    required this.module,
    required this.id,
    super.key,
  });

  final RealModuleConfig module;
  final int id;

  @override
  State<RealModuleDetailPage> createState() => _RealModuleDetailPageState();
}

class _RealModuleDetailPageState extends State<RealModuleDetailPage> {
  final _formKey = GlobalKey<FormState>();
  final Map<String, TextEditingController> _editors =
      <String, TextEditingController>{};
  bool _loading = true;
  bool _saving = false;
  String? _error;
  Map<String, dynamic>? _row;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final editor in _editors.values) {
      editor.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Card(
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(_error!),
        ),
      );
    }
    if (_row == null) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text('记录不存在'),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '${widget.module.title}详情 #${widget.id}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView(
                  children: widget.module.fields.where((field) => field.key != 'id').map((field) {
                    final editor = _editors[field.key]!;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: TextFormField(
                        controller: editor,
                        maxLines: field.type == RealFieldType.multiline ? 4 : 1,
                        readOnly: field.readonly,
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
                          if (field.required && (value == null || value.trim().isEmpty)) {
                            return '请输入${field.label}';
                          }
                          return null;
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  FilledButton(
                    onPressed: _saving
                        ? null
                        : () async {
                            if (!mounted) {
                              return;
                            }
                            final messenger = ScaffoldMessenger.of(context);
                      if (!_formKey.currentState!.validate()) {
                        return;
                      }
                      final payload = <String, dynamic>{};
                      for (final field in widget.module.fields) {
                        if (field.key == 'id' || field.readonly) {
                          continue;
                        }
                        final value = _editors[field.key]!.text.trim();
                        payload[field.key] = field.type == RealFieldType.number
                            ? int.tryParse(value) ?? 0
                            : value;
                      }
                            final repository = context.read<RealModuleRepository>();
                            setState(() {
                              _saving = true;
                            });
                            try {
                              await repository.update(
                                widget.module.id,
                                widget.id,
                                payload,
                              );
                              if (!mounted) {
                                return;
                              }
                              AppNotice.showAuto(messenger.context, '已保存');
                            } on ApiException catch (e) {
                              if (!mounted) {
                                return;
                              }
                              AppNotice.error(messenger.context, e.message);
                            } catch (e) {
                              if (!mounted) {
                                return;
                              }
                              AppNotice.error(
                                messenger.context,
                                ApiException.messageOf(e),
                              );
                            } finally {
                              if (mounted) {
                                setState(() {
                                  _saving = false;
                                });
                              }
                            }
                          },
                    child: Text(_saving ? '保存中...' : '保存'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _load() async {
    final repository = context.read<RealModuleRepository>();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final row = await repository.getById(widget.module.id, widget.id);
      _row = row;
      if (row != null) {
        for (final field in widget.module.fields) {
          if (field.key == 'id') {
            continue;
          }
          _editors[field.key] = TextEditingController(
            text: row[field.key]?.toString() ?? '',
          );
        }
      }
    } catch (error) {
      _error = ApiException.messageOf(error);
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }
}
