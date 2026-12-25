import 'package:flutter/material.dart';

Future<String?> askMatchTitle(BuildContext context, String current, {int maxLength = 120}) =>
    showDialog<String>(context: context, builder: (_) => _RenameMatchDialog(current: current, maxLength: maxLength));

class _RenameMatchDialog extends StatefulWidget {
  final String current;
  final int maxLength;
  const _RenameMatchDialog({required this.current, required this.maxLength});
  @override
  State<_RenameMatchDialog> createState() => _RenameMatchDialogState();
}

class _RenameMatchDialogState extends State<_RenameMatchDialog> {
  late final TextEditingController _title = TextEditingController(text: widget.current);
  @override
  void dispose() { _title.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final value = _title.text.trim();
    return AlertDialog(
      title: const Text('Maç adını değiştir'),
      content: TextField(controller: _title, autofocus: true, maxLength: widget.maxLength,
        decoration: const InputDecoration(labelText: 'Yeni maç adı'),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) { if (value.isNotEmpty && value.length <= widget.maxLength) Navigator.pop(context, value); }),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
        FilledButton(onPressed: value.isEmpty || value.length > widget.maxLength ? null : () => Navigator.pop(context, value), child: const Text('Kaydet')),
      ],
    );
  }
}
