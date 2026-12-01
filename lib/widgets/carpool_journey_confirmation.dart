import 'package:flutter/material.dart';

Future<bool> confirmCarpoolJourneyChange(
  BuildContext context, {
  required bool starting,
}) async {
  final action = starting ? 'Start' : 'Complete';
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('$action trip?'),
          content: Text(
            starting
                ? 'Passengers can no longer join or leave once the trip starts.'
                : 'Mark this journey and its confirmed passenger bookings as completed? Payment status will not change.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text('$action Trip'),
            ),
          ],
        ),
      ) ??
      false;
}
