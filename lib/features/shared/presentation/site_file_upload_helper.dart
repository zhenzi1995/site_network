import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/api/server_api.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/presentation/app_dialogs.dart';
import '../../../core/presentation/app_notice.dart';

class SiteUploadOption {
  const SiteUploadOption({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;
}

class SiteFileUploadHelper {
  const SiteFileUploadHelper._();

  static Future<String?> pickAndUploadFileDirect({
    required BuildContext context,
    required ServerApi api,
    required String path,
    FileType fileType = FileType.any,
    List<String>? allowedExtensions,
  }) async {
    String requestPath = path.trim().replaceFirst(RegExp(r'^/+'), '');
    if (requestPath.isEmpty) {
      requestPath = 'images';
    }
    final FilePickerResult? pickResult = await FilePicker.pickFiles(
      type: fileType,
      allowedExtensions: allowedExtensions,
      allowMultiple: false,
      withData: true,
    );
    if (pickResult == null || pickResult.files.isEmpty) {
      return null;
    }
    final file = pickResult.files.first;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      if (context.mounted) {
        AppNotice.showAuto(context, '未读取到文件内容');
      }
      return null;
    }
    try {
      final raw = await api.content.createSiteFile(
        upload: MultipartFile.fromBytes(
          Uint8List.fromList(bytes),
          filename: file.name,
        ),
        path: requestPath,
      );
      final String uploadedPath = _extractUploadedPath(
        raw: raw,
        requestPath: requestPath,
        fileName: file.name,
      );
      if (context.mounted) {
        AppNotice.successRoot('上传成功');
      }
      return uploadedPath;
    } on ApiException catch (error) {
      if (context.mounted) {
        AppNotice.error(context, error.message);
      }
      return null;
    }
  }

  static Future<String?> pickAndUploadFile({
    required BuildContext context,
    required ServerApi api,
    String initialPath = '/',
    FileType fileType = FileType.any,
    List<String>? allowedExtensions,
    String dialogTitle = '上传文件',
    String uploadButtonLabel = '上传文件',
    String selectorHintText = '上传目录（/ 或 /images）',
    List<SiteUploadOption>? selectorOptions,
    String? initialSelectedSelectorValue,
  }) async {
    final String? result = await showAppDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => _SiteUploadPathDialog(
        api: api,
        title: dialogTitle,
        fileType: fileType,
        allowedExtensions: allowedExtensions,
        uploadButtonLabel: uploadButtonLabel,
        initialPath: initialPath,
        selectorHintText: selectorHintText,
        selectorOptions: selectorOptions,
        initialSelectedSelectorValue: initialSelectedSelectorValue,
      ),
    );
    if (result == null || result.trim().isEmpty) {
      return null;
    }
    return result.trim();
  }

  static Future<String?> pickAndUploadImage({
    required BuildContext context,
    required ServerApi api,
    String initialPath = '/',
    String selectorHintText = '上传目录（/ 或 /images）',
    List<SiteUploadOption>? selectorOptions,
    String? initialSelectedSelectorValue,
  }) async {
    return pickAndUploadFile(
      context: context,
      api: api,
      initialPath: initialPath,
      fileType: FileType.image,
      dialogTitle: '上传图片',
      uploadButtonLabel: '上传图片',
      selectorHintText: selectorHintText,
      selectorOptions: selectorOptions,
      initialSelectedSelectorValue: initialSelectedSelectorValue,
    );
  }

  /// 与文件库一致的「上传文件」弹窗：下拉选目录 + 上传，确定后返回图片路径（模板缩略图等）。
  static Future<String?> pickAndUploadImagePathDialog({
    required BuildContext context,
    required ServerApi api,
    List<SiteUploadOption>? selectorOptions,
    String initialFreeTextPath = '/',
    String? initialSelectedSelectorValue,
  }) {
    return pickAndUploadFile(
      context: context,
      api: api,
      initialPath: initialFreeTextPath,
      fileType: FileType.image,
      dialogTitle: '上传文件',
      uploadButtonLabel: '上传文件',
      selectorHintText: '选择目录',
      selectorOptions: selectorOptions,
      initialSelectedSelectorValue: initialSelectedSelectorValue,
    );
  }

  static Future<String?> pickAndUploadImageDirect({
    required BuildContext context,
    required ServerApi api,
    required String path,
  }) {
    return pickAndUploadFileDirect(
      context: context,
      api: api,
      path: path,
      fileType: FileType.image,
    );
  }

  static String _extractUploadedPath({
    required dynamic raw,
    required String requestPath,
    required String fileName,
  }) {
    String? tryGetPath(dynamic value) {
      if (value is String && value.trim().isNotEmpty) {
        return value.trim();
      }
      if (value is Map<String, dynamic>) {
        for (final key in <String>[
          'link',
          'path',
          'url',
          'file_path',
          'filepath'
        ]) {
          final dynamic v = value[key];
          if (v is String && v.trim().isNotEmpty) {
            return v.trim();
          }
        }
        final dynamic data = value['data'];
        if (data is Map<String, dynamic>) {
          final nested = tryGetPath(data);
          if (nested != null) {
            return nested;
          }
        }
      }
      return null;
    }

    final extracted = tryGetPath(raw);
    if (extracted != null) {
      return extracted;
    }
    final dir = requestPath.endsWith('/') ? requestPath : '$requestPath/';
    return '$dir$fileName';
  }
}

class _SiteUploadPathDialog extends StatefulWidget {
  const _SiteUploadPathDialog({
    required this.api,
    required this.title,
    required this.fileType,
    this.allowedExtensions,
    required this.uploadButtonLabel,
    required this.initialPath,
    required this.selectorHintText,
    this.selectorOptions,
    this.initialSelectedSelectorValue,
  });

  final ServerApi api;
  final String title;
  final FileType fileType;
  final List<String>? allowedExtensions;
  final String uploadButtonLabel;
  final String initialPath;
  final String selectorHintText;
  final List<SiteUploadOption>? selectorOptions;
  final String? initialSelectedSelectorValue;

  @override
  State<_SiteUploadPathDialog> createState() => _SiteUploadPathDialogState();
}

class _SiteUploadPathDialogState extends State<_SiteUploadPathDialog> {
  late final TextEditingController _controller;
  late final bool _useSelector;
  String? _selectedValue;
  late final List<SiteUploadOption> _options;
  String? _uploadedResult;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _options = widget.selectorOptions ?? const <SiteUploadOption>[];
    _useSelector = _options.isNotEmpty;
    if (_useSelector) {
      final String? preset = widget.initialSelectedSelectorValue?.trim();
      if (preset != null &&
          preset.isNotEmpty &&
          _options.any((SiteUploadOption o) => o.value == preset)) {
        _selectedValue = preset;
      } else {
        _selectedValue = null;
      }
    } else {
      _selectedValue = widget.initialPath.trim();
    }
    _controller = TextEditingController(text: widget.initialPath);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _performUpload() async {
    final String dir = _recoverUtf8Mojibake(
      _useSelector ? (_selectedValue ?? '').trim() : _controller.text.trim(),
    );
    final String requestPath = dir.replaceFirst(RegExp(r'^/+'), '');
    if (requestPath.isEmpty) {
      AppNotice.showAuto(context, '请填写上传目录');
      return;
    }
    setState(() => _uploading = true);
    try {
      final FilePickerResult? pickResult = await FilePicker.pickFiles(
        type: widget.fileType,
        allowedExtensions: widget.allowedExtensions,
        allowMultiple: false,
        withData: true,
      );
      if (pickResult == null || pickResult.files.isEmpty) {
        return;
      }
      final file = pickResult.files.first;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        if (mounted) {
          AppNotice.showAuto(context, '未读取到文件内容');
        }
        return;
      }
      final raw = await widget.api.content.createSiteFile(
        upload: MultipartFile.fromBytes(
          Uint8List.fromList(bytes),
          filename: file.name,
        ),
        path: requestPath,
      );
      if (!mounted) {
        return;
      }
      final uploaded = SiteFileUploadHelper._extractUploadedPath(
        raw: raw,
        requestPath: requestPath,
        fileName: file.name,
      );
      setState(() {
        _uploadedResult = uploaded;
        if (!_useSelector) {
          _controller.text = uploaded;
        }
      });
    } on ApiException catch (error) {
      if (mounted) {
        AppNotice.error(context, error.message);
      }
    } finally {
      if (mounted) {
        setState(() => _uploading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isImage = widget.fileType == FileType.image;
    final bool canUpload = !_uploading &&
        (_useSelector
            ? (_selectedValue != null && _selectedValue!.trim().isNotEmpty)
            : _controller.text.trim().isNotEmpty);
    final bool canConfirm = !_uploading &&
        (_useSelector
            ? (_uploadedResult != null && _uploadedResult!.trim().isNotEmpty)
            : (_uploadedResult?.trim().isNotEmpty == true ||
                _controller.text.trim().isNotEmpty));
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 320,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Expanded(
              child: SizedBox(
                height: AppConstants.monoLineFieldHeight,
                child: _useSelector
                    ? DropdownButtonFormField<String>(
                        initialValue: _selectedValue,
                        isExpanded: true,
                        decoration: InputDecoration(
                          hintText: widget.selectorHintText,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          constraints: const BoxConstraints.tightFor(
                            height: AppConstants.monoLineFieldHeight,
                          ),
                        ),
                        items: _options
                            .map(
                              (SiteUploadOption e) => DropdownMenuItem<String>(
                                value: e.value,
                                child: Text(
                                  e.label,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: _uploading
                            ? null
                            : (String? value) {
                                setState(() {
                                  _selectedValue = value == null
                                      ? null
                                      : _recoverUtf8Mojibake(value);
                                  // 切换分类/目录后，已上传结果作废，必须重新上传。
                                  _uploadedResult = null;
                                });
                              },
                      )
                    : TextField(
                        controller: _controller,
                        textAlignVertical: TextAlignVertical.center,
                        decoration: InputDecoration(
                          hintText: widget.selectorHintText,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          constraints: const BoxConstraints.tightFor(
                            height: AppConstants.monoLineFieldHeight,
                          ),
                        ),
                        maxLines: 1,
                      ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: AppConstants.monoLineFieldHeight,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.primary,
                  minimumSize: const Size(0, AppConstants.monoLineFieldHeight),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                  alignment: Alignment.center,
                ),
                onPressed: canUpload ? _performUpload : null,
                icon: _uploading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        isImage
                            ? Icons.image_outlined
                            : Icons.upload_file_outlined,
                        size: 18,
                      ),
                label: Text(widget.uploadButtonLabel),
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _uploading ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: !canConfirm
              ? null
              : () {
                  final String trimmed = (_uploadedResult ??
                          (_useSelector
                              ? (_selectedValue ?? '')
                              : _controller.text.trim()))
                      .trim();
                  final bool showUploaded = _uploadedResult != null &&
                      _uploadedResult!.trim().isNotEmpty;
                  Navigator.of(context).pop(trimmed);
                  if (showUploaded) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      AppNotice.successRoot('上传成功');
                    });
                  }
                },
          child: const Text('确定'),
        ),
      ],
    );
  }

  String _recoverUtf8Mojibake(String raw) {
    final String value = raw.trim();
    if (value.isEmpty) {
      return value;
    }
    try {
      final String repaired = utf8.decode(latin1.encode(value));
      final bool originalLooksMojibake = value.contains('Ã') ||
          value.contains('å') ||
          value.contains('æ') ||
          value.contains('ç') ||
          value.contains('é') ||
          value.contains('¤') ||
          value.contains('¦') ||
          value.contains('¸') ||
          value.contains('�');
      final bool repairedHasCjk = RegExp(r'[\u4e00-\u9fff]').hasMatch(repaired);
      if (originalLooksMojibake && repairedHasCjk) {
        return repaired;
      }
    } catch (_) {
      // ignore
    }
    return value;
  }
}
