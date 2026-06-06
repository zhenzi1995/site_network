import 'package:flutter/material.dart';

class GeneratorTaskPage extends StatefulWidget {
  const GeneratorTaskPage({
    required this.title,
    required this.description,
    super.key,
  });

  final String title;
  final String description;

  @override
  State<GeneratorTaskPage> createState() => _GeneratorTaskPageState();
}

class _GeneratorTaskPageState extends State<GeneratorTaskPage> {
  final TextEditingController _inputController = TextEditingController();
  bool _running = false;
  String _result = '尚未执行任务';

  @override
  void dispose() {
    _inputController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(widget.description),
            const SizedBox(height: 12),
            TextField(
              controller: _inputController,
              maxLines: 8,
              decoration: const InputDecoration(
                hintText: '任务参数（JSON 或纯文本）',
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _running
                  ? null
                  : () async {
                      setState(() {
                        _running = true;
                        _result = '任务执行中...';
                      });
                      await Future<void>.delayed(const Duration(milliseconds: 900));
                      setState(() {
                        _running = false;
                        _result =
                            '任务已创建，参数长度: ${_inputController.text.trim().length}，创建时间: ${DateTime.now()}';
                      });
                    },
              child: Text(_running ? '执行中...' : '执行任务'),
            ),
            const SizedBox(height: 12),
            Text(_result),
          ],
        ),
      ),
    );
  }
}
