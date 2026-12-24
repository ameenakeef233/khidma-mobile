import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/delivery_request.dart';
import '../services/delivery_service.dart';
import '../services/delivery_fare_service.dart';
import 'adaptive_amount_row.dart';
import 'khidma_design.dart';
import 'app_overlay.dart';

class DeliveryFlowPanel extends StatefulWidget {
  const DeliveryFlowPanel({
    super.key,
    required this.request,
    required this.isDriver,
    this.embedded = false,
  });

  final DeliveryRequest request;
  final bool isDriver;
  final bool embedded;

  @override
  State<DeliveryFlowPanel> createState() => _DeliveryFlowPanelState();
}

class _DeliveryFlowPanelState extends State<DeliveryFlowPanel> {
  final _service = DeliveryService();
  final _costCtrl = TextEditingController();
  File? _receipt;
  bool _busy = false;

  DeliveryRequest get r => widget.request;
  bool get _buys => DeliveryService.requiresPurchase(r.category);

  @override
  void initState() {
    super.initState();
    _costCtrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _costCtrl.dispose();
    super.dispose();
  }

  void _toast(String m) {
    if (!mounted) return;
    AppOverlay.error('Delivery update failed', m);
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await AppOverlay.run('Updating delivery...', action);
      if (mounted) {
        await AppOverlay.success(
          'Updated successfully',
          'Delivery information has been updated.',
        );
      }
    } on DeliveryException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Something went wrong.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pick(ImageSource source) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final x = await ImagePicker().pickImage(source: source, imageQuality: 70);
      if (x != null && mounted) setState(() => _receipt = File(x.path));
    } catch (_) {
      _toast('Unable to open the image picker.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _chooseSource() {
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take photo'),
              onTap: () {
                Navigator.pop(context);
                _pick(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () {
                Navigator.pop(context);
                _pick(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submitPurchase() async {
    final cost = double.tryParse(_costCtrl.text.trim());
    if (cost == null || !cost.isFinite || cost <= 0) {
      AppOverlay.warning('Invalid item price', 'Enter the actual item price.');
      return;
    }
    if (_receipt == null) {
      AppOverlay.warning('Receipt required', 'A receipt photo is required.');
      return;
    }
    await _run(() async {
      final url = await _service.uploadReceipt(_receipt!);
      await _service.submitPurchase(r.id, itemCost: cost, receiptUrl: url);
    });
  }

  Widget _box({required Widget child, Color? color}) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 12),
    padding: widget.embedded && color == null
        ? EdgeInsets.zero
        : const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: color ?? context.khidma.card,
      borderRadius: BorderRadius.circular(20),
      boxShadow: widget.embedded ? null : KhidmaLayout.cardShadow,
    ),
    child: child,
  );

  Widget _title(String t, [String? sub]) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        t,
        style: TextStyle(
          fontWeight: FontWeight.w900,
          fontSize: 16,
          color: context.khidma.ink,
        ),
      ),
      if (sub != null) ...[
        const SizedBox(height: 2),
        Text(
          sub,
          style: TextStyle(fontSize: 12.5, color: context.khidma.mutedInk),
        ),
      ],
    ],
  );

  Widget _row(String l, String v, {bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: AdaptiveAmountRow(
      label: l,
      amount: v,
      labelStyle: TextStyle(color: context.khidma.mutedInk),
      amountStyle: TextStyle(
        fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
        fontSize: bold ? 17 : 14,
      ),
    ),
  );

  Widget _receiptImage() => r.receiptUrl == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 10),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.network(
              r.receiptUrl!,
              height: 160,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) =>
                  const Text('Receipt image unavailable.'),
            ),
          ),
        );

  Widget _bigButton(
    String label,
    IconData icon,
    VoidCallback onTap, {
    Color? color,
  }) {
    return FilledButton.icon(
      onPressed: _busy ? null : onTap,
      icon: _busy
          ? SizedBox(
              height: 18,
              width: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: context.khidma.card,
              ),
            )
          : Icon(icon),
      label: Text(label),
      style: FilledButton.styleFrom(
        backgroundColor: color ?? context.khidma.actionSurface,
        minimumSize: const Size.fromHeight(50),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    );
  }

  Widget _summary() {
    if (widget.embedded) return const SizedBox.shrink();
    final cost = r.itemCost;
    return _box(
      child: Column(
        children: [
          if (r.itemBudget != null)
            _row('Item budget (max)', 'RM ${r.itemBudget!.toStringAsFixed(2)}'),
          if (cost != null)
            _row('Actual item cost', 'RM ${cost.toStringAsFixed(2)}'),
          _row(
            'Delivery fee',
            'RM ${DeliveryFareService.deliveryFee(r.distanceKm).toStringAsFixed(2)}',
          ),
          if (DeliveryFareService.assistanceFee(r.category) > 0)
            _row(
              'Shopping assistance',
              'RM ${DeliveryFareService.assistanceFee(r.category).toStringAsFixed(2)}',
            ),
          _row('Service fee', 'RM ${r.fare.toStringAsFixed(2)}'),
          const Divider(height: 18),
          _row(
            'Total to pay',
            'RM ${(r.fare + (cost ?? 0)).toStringAsFixed(2)}',
            bold: true,
          ),
          _receiptImage(),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = r.status;
    final children = <Widget>[];

    if (widget.isDriver) {
      if (s == 'accepted' && _buys) {
        final cost = double.tryParse(_costCtrl.text.trim());
        final over =
            r.itemBudget != null && cost != null && cost > r.itemBudget!;
        children.add(
          _box(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _title(
                  'Buy the items',
                  'Customer budget: RM ${(r.itemBudget ?? 0).toStringAsFixed(2)}',
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _costCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Actual item price (RM)',
                    prefixText: 'RM ',
                  ),
                ),
                if (over)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Over budget. The customer must approve before you continue.',
                      style: TextStyle(
                        color: Colors.orange.shade800,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _chooseSource,
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: Text(
                    _receipt == null
                        ? 'Add receipt photo (required)'
                        : 'Change receipt photo',
                  ),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                ),
                if (_receipt != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.file(
                        _receipt!,
                        height: 140,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                const SizedBox(height: 14),
                _bigButton(
                  'Submit purchase',
                  Icons.check_rounded,
                  _submitPurchase,
                ),
              ],
            ),
          ),
        );
      } else if (s == 'awaiting_approval') {
        children.add(
          _box(
            color: const Color(0xFFFFF4E5),
            child: _title(
              'Waiting for customer',
              'The item price is over budget. The customer must approve it.',
            ),
          ),
        );
        children.add(_summary());
      } else if ((s == 'accepted' && !_buys) || s == 'purchased') {
        if (s == 'purchased') children.add(_summary());
        children.add(
          _bigButton(
            'Start delivery',
            Icons.play_arrow_rounded,
            () => _run(() => _service.startDelivery(r.id, r.category)),
          ),
        );
      } else if (s == 'in_progress') {
        children.add(_summary());
        children.add(
          _bigButton(
            'Complete delivery',
            Icons.flag_rounded,
            () => _run(() => _service.completeDelivery(r.id)),
          ),
        );
      } else if (s == 'completed') {
        children.add(_summary());
      }
    } else {
      if (s == 'accepted') {
        children.add(
          _box(
            child: _title(
              _buys ? 'Runner is buying your items' : 'Runner is on the way',
              _buys
                  ? 'You will see the price and receipt here.'
                  : 'Your parcel will be picked up soon.',
            ),
          ),
        );
      } else if (s == 'awaiting_approval') {
        children.add(
          _box(
            color: const Color(0xFFFFF4E5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _title(
                  'Approve the price?',
                  'The items cost more than your budget.',
                ),
                const SizedBox(height: 10),
                _row(
                  'Your budget',
                  'RM ${(r.itemBudget ?? 0).toStringAsFixed(2)}',
                ),
                _row(
                  'Actual price',
                  'RM ${(r.itemCost ?? 0).toStringAsFixed(2)}',
                  bold: true,
                ),
                _receiptImage(),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy
                            ? null
                            : () => _run(() => _service.declinePurchase(r.id)),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                        child: const Text(
                          'Decline',
                          style: TextStyle(color: Colors.red),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: _bigButton(
                        'Approve',
                        Icons.check_rounded,
                        () => _run(() => _service.approvePurchase(r.id)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      } else if (s == 'purchased' || s == 'in_progress' || s == 'completed') {
        children.add(
          _box(
            child: _title(
              s == 'purchased'
                  ? 'Items bought'
                  : s == 'in_progress'
                  ? 'Runner is on the way to you'
                  : 'Delivered',
              s == 'completed' && r.paymentStatus != 'paid'
                  ? 'Review your payment total.'
                  : null,
            ),
          ),
        );
        children.add(_summary());
      }
    }

    if (children.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}
