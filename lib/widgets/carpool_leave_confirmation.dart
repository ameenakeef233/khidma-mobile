import 'package:flutter/material.dart';

Future<bool> confirmCarpoolLeave(
  BuildContext context, {
  required bool late,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(late ? 'Late Cancellation' : 'Leave this carpool?'),
      content: Text(
        late
            ? 'Your carpool ride is departing soon. Cancelling now may inconvenience your driver and other passengers. Are you sure you want to leave?'
            : 'Your seat will be released. It can be booked by another student while joining remains open.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(late ? 'Keep Booking' : 'Keep seat'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          style: FilledButton.styleFrom(backgroundColor: Colors.red),
          child: Text(late ? 'Leave Carpool' : 'Leave ride'),
        ),
      ],
    ),
  );
  return confirmed == true;
}
