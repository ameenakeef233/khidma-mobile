import 'package:flutter/material.dart';

import 'khidma_design.dart';

class DestinationRemarkField extends StatelessWidget {
  const DestinationRemarkField({
    super.key,
    required this.controller,
    this.enabled = true,
  });
  final TextEditingController controller;
  final bool enabled;
  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    enabled: enabled,
    minLines: 1,
    maxLines: 3,
    maxLength: 300,
    textCapitalization: TextCapitalization.sentences,
    decoration: const InputDecoration(
      labelText: 'Destination remark (optional)',
      hintText: 'e.g. Block B, level 2, near the lift',
      prefixIcon: Icon(Icons.notes_rounded),
      counterText: '',
    ),
  );
}

class DestinationRemark extends StatelessWidget {
  const DestinationRemark({super.key, this.remark});
  final String? remark;
  @override
  Widget build(BuildContext context) => remark?.trim().isNotEmpty != true
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.notes_rounded, size: 18, color: context.khidma.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  remark!.trim(),
                  style: TextStyle(color: context.khidma.ink, height: 1.4),
                ),
              ),
            ],
          ),
        );
}
