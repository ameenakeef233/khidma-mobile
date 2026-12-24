import 'package:flutter/material.dart';

import '../services/fare_service.dart';
import 'khidma_design.dart';

class TransportFareEstimate extends StatefulWidget {
  const TransportFareEstimate({super.key, this.collapsible = false});
  final bool collapsible;
  @override
  State<TransportFareEstimate> createState() => _TransportFareEstimateState();
}

class _TransportFareEstimateState extends State<TransportFareEstimate> {
  double distance = 3;
  bool _restored = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_restored) return;
    _restored = true;
    final saved = PageStorage.maybeOf(context)
        ?.readState(context, identifier: 'khidma.transport.fare.distance');
    if (saved is double && saved.isFinite && saved >= 1 && saved <= 20) {
      distance = saved;
    }
  }

  void _changeDistance(double value) {
    setState(() => distance = value);
    PageStorage.maybeOf(
      context,
    )?.writeState(context, value, identifier: 'khidma.transport.fare.distance');
  }

  @override
  Widget build(BuildContext context) {
    if (widget.collapsible) {
      return Material(
        color: context.khidma.card,
        shape: RoundedRectangleBorder(
          borderRadius: KhidmaLayout.cardRadius,
          side: BorderSide(color: context.khidma.softGreen),
        ),
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          key: const PageStorageKey('transport-fare-tool'),
          shape: const Border(),
          collapsedShape: const Border(),
          tilePadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          leading: Icon(Icons.calculate_outlined, color: context.khidma.accent),
          title: const Text(
            'Fare estimate',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            'Plan your private ride budget',
            style: TextStyle(fontSize: 12, color: context.khidma.mutedInk),
          ),
          children: [_content(context, heading: false)],
        ),
      );
    }
    return _content(context);
  }

  Widget _content(BuildContext context, {bool heading = true}) => Container(
    padding: KhidmaLayout.cardPadding,
    decoration: BoxDecoration(
      color: context.khidma.card,
      borderRadius: KhidmaLayout.cardRadius,
      border: heading ? Border.all(color: context.khidma.softGreen) : null,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (heading)
          const Text('Plan your ride budget', style: KhidmaLayout.sectionTitle),
        const SizedBox(height: 8),
        Text(
          'Estimate a private ride by distance.',
          style: TextStyle(
            fontSize: 13,
            height: 1.5,
            color: context.khidma.mutedInk,
          ),
        ),
        const SizedBox(height: 20),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 16,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${distance.toStringAsFixed(1)} km',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: context.khidma.ink,
              ),
            ),
            Text(
              'RM ${FareService.estimate(distance).toStringAsFixed(2)}',
              key: const ValueKey('transport-fare-estimate'),
              style: TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w700,
                color: context.khidma.ink,
              ),
            ),
          ],
        ),
        Slider(
          value: distance,
          min: 1,
          max: 20,
          divisions: 38,
          label: '${distance.toStringAsFixed(1)} km',
          semanticFormatterCallback: (value) =>
              '${value.toStringAsFixed(1)} kilometres',
          onChanged: _changeDistance,
        ),
        Text(
          'Estimate only. Choose your locations to see the trip fare and final payment total.',
          style: TextStyle(
            fontSize: 12,
            height: 1.5,
            color: context.khidma.mutedInk,
          ),
        ),
      ],
    ),
  );
}
