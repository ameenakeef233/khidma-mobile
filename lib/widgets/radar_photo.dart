import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;

String? radarPhotoUrl(Map<String, dynamic> row) {
  final details = row['details'] as Map? ?? {};
  final url =
      details[row['kind'] == 'carpool' ? 'driver_avatar_url' : 'image_url'];
  return url is String && url.isNotEmpty ? url : null;
}

class RadarPhoto extends StatelessWidget {
  const RadarPhoto({super.key, required this.row, this.size = 56});
  final Map<String, dynamic> row;
  final double size;
  @override
  Widget build(BuildContext context) {
    final url = radarPhotoUrl(row);
    final fallback = ColoredBox(
      color: Theme.of(context).colorScheme.secondaryContainer,
      child: Icon(
        row['kind'] == 'carpool' ? Icons.person : Icons.shopping_bag_outlined,
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(
        row['kind'] == 'carpool' ? size / 2 : 12,
      ),
      child: SizedBox(
        width: size,
        height: size,
        child: url == null
            ? fallback
            : Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }
}

/// Photo markers retain a coloured border to distinguish rides from items.
Future<BitmapDescriptor?> radarPhotoMarker(
  String url, {
  required bool driver,
}) async {
  ui.Codec? codec;
  ui.Image? photo, marker;
  try {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https') return null;
    final response = await http.get(uri).timeout(const Duration(seconds: 8));
    if (response.statusCode != 200 ||
        response.bodyBytes.length > 10 * 1024 * 1024) {
      return null;
    }
    codec = await ui.instantiateImageCodec(
      response.bodyBytes,
      targetWidth: 224,
    );
    photo = (await codec.getNextFrame()).image;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const rect = Rect.fromLTWH(4, 4, 104, 104);
    final border = RRect.fromRectAndRadius(
      rect,
      Radius.circular(driver ? 52 : 20),
    );
    canvas.drawRRect(
      border,
      Paint()
        ..color = (driver ? const Color(0xFF287654) : const Color(0xFF376AB0)),
    );
    final inner = border.deflate(5);
    canvas.save();
    canvas.clipRRect(inner);
    paintImage(
      canvas: canvas,
      rect: inner.outerRect,
      image: photo,
      fit: BoxFit.cover,
    );
    canvas.restore();
    final picture = recorder.endRecording();
    marker = await picture.toImage(112, 112);
    picture.dispose();
    final bytes = await marker.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) return null;
    return BitmapDescriptor.bytes(
      bytes.buffer.asUint8List(),
      width: 56,
      height: 56,
    );
  } catch (_) {
    return null;
  } finally {
    codec?.dispose();
    photo?.dispose();
    marker?.dispose();
  }
}
