import 'package:flutter/material.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';

class StarRatingInput extends StatelessWidget {
  final double value;
  final ValueChanged<double> onChanged;
  final double itemSize;

  const StarRatingInput({
    super.key,
    required this.value,
    required this.onChanged,
    this.itemSize = 28,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        RatingBar.builder(
          initialRating: value,
          minRating: .5,
          maxRating: 5,
          direction: Axis.horizontal,
          allowHalfRating: true,
          itemCount: 5,
          itemSize: itemSize,
          unratedColor: Theme.of(context).colorScheme.outlineVariant,
          itemPadding: const EdgeInsets.only(right: 2),
          itemBuilder: (context, _) => const Icon(Icons.star_rounded, color: Color(0xFFFFB300)),
          onRatingUpdate: onChanged,
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primaryContainer.withOpacity(.60),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            value.toStringAsFixed(1),
            style: const TextStyle(fontWeight: FontWeight.w900),
          ),
        ),
      ],
    );
  }
}
