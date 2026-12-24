import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/campus_service.dart';
import 'khidma_design.dart';

Future<File?> pickGroupPhoto(BuildContext context) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Choose from gallery'),
            onTap: () => Navigator.pop(context, ImageSource.gallery),
          ),
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Take a photo'),
            onTap: () => Navigator.pop(context, ImageSource.camera),
          ),
        ],
      ),
    ),
  );
  if (source == null) return null;
  return pickGroupPhotoFromSource(source);
}

Future<File?> pickGroupPhotoFromSource(ImageSource source) async {
  final image = await ImagePicker().pickImage(
    source: source,
    maxWidth: 1024,
    maxHeight: 1024,
    imageQuality: 80,
  );
  return image == null ? null : File(image.path);
}

class GroupAvatar extends StatefulWidget {
  const GroupAvatar({
    super.key,
    required this.service,
    this.reference,
    this.size = 48,
    this.onTap,
    this.tooltip,
  });
  final CampusService service;
  final String? reference;
  final double size;
  final VoidCallback? onTap;
  final String? tooltip;
  @override
  State<GroupAvatar> createState() => _GroupAvatarState();
}

class _GroupAvatarState extends State<GroupAvatar> {
  late Future<String?> photo;
  Future<String?> resolve() async => widget.reference == null
      ? null
      : widget.service.groupPhotoUrl(widget.reference);
  @override
  void initState() {
    super.initState();
    photo = resolve();
  }

  @override
  void didUpdateWidget(covariant GroupAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reference != widget.reference ||
        oldWidget.service != widget.service ||
        widget.reference?.startsWith(CampusService.groupPhotoPrefix) == true) {
      photo = resolve();
    }
  }

  @override
  Widget build(BuildContext context) => Tooltip(
    message:
        widget.tooltip ??
        (widget.onTap == null ? 'Group photo' : 'Change group photo'),
    child: InkWell(
      onTap: widget.onTap,
      customBorder: const CircleBorder(),
      child: SizedBox.square(
        dimension: widget.size,
        child: ClipOval(
          child: FutureBuilder<String?>(
            future: photo,
            builder: (context, snapshot) {
              final placeholder = ColoredBox(
                color: context.khidma.softGreen,
                child: Icon(
                  Icons.groups_outlined,
                  size: widget.size * .5,
                  color: context.khidma.accent,
                ),
              );
              return snapshot.data == null
                  ? placeholder
                  : Image.network(
                      snapshot.data!,
                      fit: BoxFit.cover,
                      semanticLabel: 'Group photo',
                      errorBuilder: (_, _, _) => placeholder,
                    );
            },
          ),
        ),
      ),
    ),
  );
}
