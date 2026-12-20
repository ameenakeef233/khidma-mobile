import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/marketplace_listing.dart';
import 'marketplace_ui.dart';

class ListingPhotoPicker extends StatelessWidget {
  const ListingPhotoPicker({
    super.key,
    this.urls = const [],
    required this.files,
    required this.onChanged,
    this.enabled = true,
  });
  final List<String> urls;
  final List<File> files;
  final bool enabled;
  final void Function(List<String>, List<File>) onChanged;

  Future<void> _pick(BuildContext context) async {
    try {
      final remaining =
          MarketplaceListing.maxImages - urls.length - files.length;
      if (remaining <= 0) return;
      final picked = await ImagePicker().pickMultiImage(
        imageQuality: 75,
        maxWidth: 1600,
      );
      if (!context.mounted || picked.isEmpty) return;
      final additions = picked.take(remaining).map((p) => File(p.path));
      onChanged([...urls], [...files, ...additions]);
      if (picked.length > remaining) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('You can add up to 5 photos.')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unable to open photos. Please try again.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = urls.length + files.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Photos ($total/${MarketplaceListing.maxImages})',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 6),
        const Text('The first photo is your cover. Add up to 5 photos.'),
        const SizedBox(height: 12),
        SizedBox(
          key: const ValueKey('listing-photo-preview'),
          width: double.infinity,
          height: 240,
          child: total == 0
              ? OutlinedButton(
                  onPressed: enabled ? () => _pick(context) : null,
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_photo_alternate_outlined, size: 42),
                      SizedBox(height: 12),
                      Text(
                        'Add photos',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Show your item from different angles',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                )
              : ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: PageView(
                    key: ValueKey(total),
                    children: [
                      for (var i = 0; i < total; i++)
                        Stack(
                          fit: StackFit.expand,
                          children: [
                            i < urls.length
                                ? MarketImage(url: urls[i])
                                : Image.file(
                                    files[i - urls.length],
                                    fit: BoxFit.cover,
                                  ),
                            if (i == 0)
                              const Positioned(
                                left: 12,
                                bottom: 12,
                                child: Chip(label: Text('Cover')),
                              ),
                            Positioned(
                              right: 12,
                              bottom: 12,
                              child: Chip(label: Text('${i + 1} / $total')),
                            ),
                            Positioned(
                              right: 8,
                              top: 8,
                              child: IconButton.filledTonal(
                                tooltip: 'Remove photo ${i + 1}',
                                icon: const Icon(Icons.close),
                                onPressed: !enabled
                                    ? null
                                    : () {
                                        final nextUrls = [...urls],
                                            nextFiles = [...files];
                                        if (i < urls.length) {
                                          nextUrls.removeAt(i);
                                        } else {
                                          nextFiles.removeAt(i - urls.length);
                                        }
                                        onChanged(nextUrls, nextFiles);
                                      },
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
        ),
        if (total > 0 && total < MarketplaceListing.maxImages) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: enabled ? () => _pick(context) : null,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: const Text('Add more photos'),
            ),
          ),
        ],
      ],
    );
  }
}

class ListingPhotoGallery extends StatefulWidget {
  const ListingPhotoGallery({super.key, required this.urls});
  final List<String> urls;
  @override
  State<ListingPhotoGallery> createState() => _ListingPhotoGalleryState();
}

class _ListingPhotoGalleryState extends State<ListingPhotoGallery> {
  int page = 0;
  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: widget.urls.isEmpty
            ? const MarketImage()
            : PageView(
                onPageChanged: (value) => setState(() => page = value),
                children: [
                  for (final url in widget.urls) MarketImage(url: url),
                ],
              ),
      ),
      if (widget.urls.length > 1)
        Positioned(
          right: 12,
          bottom: 12,
          child: Chip(label: Text('${page + 1} / ${widget.urls.length}')),
        ),
    ],
  );
}
