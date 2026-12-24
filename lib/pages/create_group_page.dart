import 'dart:io';

import '../widgets/group_photo.dart';

import 'package:flutter/material.dart';

import '../services/campus_service.dart';
import '../widgets/khidma_design.dart';

class CreateGroupPage extends StatefulWidget {
  const CreateGroupPage({
    super.key,
    required this.service,
    this.groupId,
    this.photoPicker,
    this.existingMembers = const {},
  });
  final CampusService service;
  final String? groupId;
  final Future<File?> Function(BuildContext)? photoPicker;
  final Set<String> existingMembers;
  @override
  State<CreateGroupPage> createState() => _CreateGroupPageState();
}

class _CreateGroupPageState extends State<CreateGroupPage> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController(), description = TextEditingController();
  final selected = <String>{};
  late final id = widget.groupId ?? campusRequestId();
  late Future<List<Map<String, dynamic>>> friends = widget.service
      .mutualPeople();
  String search = '';
  bool saving = false;
  String? error;
  File? photo;
  String? uploadedPhoto;
  String photoId = campusRequestId();

  Future<void> choosePhoto() async {
    if (saving) return;
    try {
      final picked = await (widget.photoPicker ?? pickGroupPhoto)(context);
      if (picked != null && mounted)
        setState(() {
          photo = picked;
          uploadedPhoto = null;
          photoId = campusRequestId();
          error = null;
        });
    } catch (_) {
      if (mounted)
        setState(
          () => error = 'Couldn’t open the photo picker. Please try again.',
        );
    }
  }

  void refreshFriends() {
    setState(() {
      friends = widget.service.mutualPeople().then((people) {
        if (mounted)
          setState(
            () => selected.retainAll(
              people.map((person) => person['id'] as String),
            ),
          );
        return people;
      });
      error = null;
    });
  }

  @override
  void dispose() {
    name.dispose();
    description.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      if (photo != null && uploadedPhoto == null) {
        uploadedPhoto = await widget.service.uploadGroupPhoto(
          file: photo!,
          groupId: id,
          clientId: photoId,
        );
      }
      await widget.service.saveGroup(
        id: id,
        name: name.text.trim(),
        description: description.text.trim(),
        members: selected.toList(),
        create: widget.groupId == null,
        imageUrl: uploadedPhoto,
      );
      if (mounted) Navigator.pop(context, id);
    } on GroupException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } catch (_) {
      if (mounted)
        setState(
          () => error = 'Couldn’t save the group right now. Your group details and selected friends are kept. Please try again.',
        );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: Scaffold(
      backgroundColor: context.khidma.background,
      appBar: AppBar(
        centerTitle: true,
        title: Text(widget.groupId == null ? 'Create group' : 'Add members'),
      ),
      bottomNavigationBar: AnimatedPadding(
        duration: const Duration(milliseconds: 180),
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: FilledButton.icon(
              key: const ValueKey('save-group'),
              onPressed: saving || (widget.groupId != null && selected.isEmpty)
                  ? null
                  : save,
              icon: saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check),
              label: Text(
                saving
                    ? 'Saving…'
                    : widget.groupId == null
                    ? 'Create group'
                    : 'Add selected friends',
              ),
            ),
          ),
        ),
      ),
      body: Form(
        key: form,
        child: ListView(
          padding: KhidmaLayout.pagePadding,
          children: [
            if (widget.groupId == null) ...[
              Center(
                child: Column(
                  children: [
                    Tooltip(
                      message: 'Add group photo',
                      child: InkWell(
                        onTap: saving ? null : choosePhoto,
                        customBorder: const CircleBorder(),
                        child: SizedBox.square(
                          dimension: 88,
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: ClipOval(
                                  child: photo == null
                                      ? ColoredBox(
                                          color: context.khidma.softGreen,
                                          child: Icon(
                                            Icons.groups_outlined,
                                            size: 40,
                                            color: context.khidma.accent,
                                          ),
                                        )
                                      : Image.file(
                                          photo!,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) => const Icon(
                                            Icons.groups_outlined,
                                            size: 40,
                                          ),
                                        ),
                                ),
                              ),
                              Positioned(
                                right: 0,
                                bottom: 0,
                                child: CircleAvatar(
                                  radius: 14,
                                  backgroundColor: context.khidma.actionSurface,
                                  child: const Icon(
                                    Icons.add_a_photo_outlined,
                                    size: 15,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: saving ? null : choosePhoto,
                      child: Text(
                        photo == null ? 'Add photo (optional)' : 'Change photo',
                      ),
                    ),
                    if (photo != null)
                      TextButton(
                        onPressed: saving
                            ? null
                            : () => setState(() {
                                photo = null;
                                uploadedPhoto = null;
                              }),
                        child: const Text('Remove photo'),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              TextFormField(
                controller: name,
                enabled: !saving,
                maxLength: 80,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Group name',
                  hintText: 'e.g. Weekend study group',
                ),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Enter a group name' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: description,
                enabled: !saving,
                minLines: 2,
                maxLines: 4,
                maxLength: 1000,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  hintText: 'What is this group for?',
                ),
              ),
              const SizedBox(height: 20),
            ],
            Text(
              'Add friends · ${selected.length} selected',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              'Friends follow each other. Selected friends join immediately; no invitation approval is needed.',
              style: TextStyle(color: context.khidma.mutedInk, height: 1.4),
            ),
            const SizedBox(height: 16),
            TextField(
              enabled: !saving,
              onChanged: (v) => setState(() => search = v.toLowerCase().trim()),
              decoration: const InputDecoration(
                hintText: 'Search friends',
                prefixIcon: Icon(Icons.search),
              ),
            ),
            const SizedBox(height: 12),
            FutureBuilder<List<Map<String, dynamic>>>(
              future: friends,
              builder: (context, snapshot) {
                if (snapshot.hasError)
                  return Column(
                    children: [
                      const Text('Couldn’t load friends.'),
                      TextButton(
                        onPressed: refreshFriends,
                        child: const Text('Retry'),
                      ),
                    ],
                  );
                if (!snapshot.hasData)
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: CircularProgressIndicator(),
                    ),
                  );
                final people = snapshot.data!
                    .where(
                      (p) =>
                          !widget.existingMembers.contains(p['id']) &&
                          '${p['name']}'.toLowerCase().contains(search),
                    )
                    .toList();
                if (people.isEmpty)
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      'No friends to add. Follow each other first, then come back here.',
                      textAlign: TextAlign.center,
                    ),
                  );
                return Material(
                  color: context.khidma.card,
                  borderRadius: KhidmaLayout.cardRadius,
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (final person in people)
                        CheckboxListTile(
                          value: selected.contains(person['id']),
                          onChanged: saving
                              ? null
                              : (v) => setState(() {
                                  if (v == true) {
                                    selected.add(person['id'] as String);
                                  } else {
                                    selected.remove(person['id']);
                                  }
                                }),
                          secondary: const CircleAvatar(
                            child: Icon(Icons.person_outline),
                          ),
                          title: Text(person['name'] as String? ?? 'Friend'),
                          subtitle: const Text('Follows you back'),
                          controlAffinity: ListTileControlAffinity.trailing,
                        ),
                    ],
                  ),
                );
              },
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                    TextButton(
                      onPressed: saving ? null : refreshFriends,
                      child: const Text('Refresh friends'),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    ),
  );
}
