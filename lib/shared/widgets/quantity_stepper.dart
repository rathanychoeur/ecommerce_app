import 'package:flutter/material.dart';

class QuantityStepper extends StatelessWidget {
  const QuantityStepper({
    super.key,
    required this.quantity,
    required this.onChanged,
    this.max = 999,
    this.min = 1,
    this.compact = false,
  });

  final int quantity;
  final int min;
  final int max;
  final bool compact;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final iconSize = compact ? 16.0 : 20.0;
    final btnSize = compact ? 28.0 : 34.0;
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: btnSize,
            height: btnSize,
            child: IconButton(
              padding: EdgeInsets.zero,
              iconSize: iconSize,
              onPressed: quantity > min ? () => onChanged(quantity - 1) : null,
              icon: const Icon(Icons.remove),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12),
            child: Text(
              '$quantity',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          SizedBox(
            width: btnSize,
            height: btnSize,
            child: IconButton(
              padding: EdgeInsets.zero,
              iconSize: iconSize,
              onPressed: quantity < max ? () => onChanged(quantity + 1) : null,
              icon: const Icon(Icons.add),
            ),
          ),
        ],
      ),
    );
  }
}
