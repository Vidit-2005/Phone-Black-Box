import 'package:flutter/material.dart';

const incidentClasses = {
  'crash': 'Crash',
  'near_miss': 'Near miss',
  'normal_driving': 'Normal driving',
  'braking': 'Braking',
  'hard_braking': 'Hard braking',
  'turn': 'Turn',
  'sharp_turn': 'Sharp turn',
  'bump': 'Bump',
  'pothole': 'Pothole',
};

Future<String?> askIncidentVote(BuildContext context) {
  String? choice;
  return showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        scrollable: true,
        title: const Text('What actually happened?'),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Alert canceled. No contacts were notified. Choose the closest match or skip if none fits. Your vote stays private.',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final item in incidentClasses.entries)
                  ChoiceChip(
                    label: Text(item.value),
                    selected: choice == item.key,
                    onSelected: (_) => update(() => choice = item.key),
                  ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Skip'),
          ),
          FilledButton(
            onPressed: choice == null
                ? null
                : () => Navigator.pop(context, choice),
            child: const Text('Submit vote'),
          ),
        ],
      ),
    ),
  );
}
