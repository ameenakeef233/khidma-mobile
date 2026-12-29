import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/shared_resource.dart';
import '../models/service_chat_context.dart';
import '../models/unified_conversation.dart';
import 'chat_inbox_service.dart';

String campusRequestId() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

class CampusService {
  static const enabled = bool.fromEnvironment(
    'KHIDMA_CAMPUS_ENABLED',
    defaultValue: false,
  );
  CampusService({SupabaseClient? client, this.invalidations})
    : client = client ?? Supabase.instance.client;
  final SupabaseClient client;
  final Stream<void>? invalidations;
  final _photoUrls = <String, ({String url, DateTime expires})>{};
  static const groupPhotoBucket = 'campus-group-avatars';
  static const groupPhotoPrefix = 'campus-group:';
  static const chatPhotoBucket = 'campus-chat-images';
  static const chatPhotoPrefix = 'campus-chat:';
  static final _hubs = Expando<_CampusEvents>();
  _CampusEvents get _events => _hubs[client] ??= _CampusEvents(client);
  String get userId => client.auth.currentUser!.id;
  void notifyChanges() => _events.notify();
  Future<Map<String, dynamic>> action(
    String action, [
    Map<String, dynamic> data = const {},
  ]) async {
    final result = Map<String, dynamic>.from(
      await client.rpc(
        'campus_action',
        params: {'p_action': action, 'p_data': data},
      ),
    );
    _events.notify();
    return result;
  }

  Future<Map<String, dynamic>?> preview(SharedResource resource) async {
    final row = await client.rpc(
      resource.kind == 'invite' ? 'campus_invitation' : 'campus_preview',
      params: resource.kind == 'invite'
          ? {'p_id': resource.id}
          : {'p_kind': resource.kind, 'p_id': resource.id},
    );
    return row == null ? null : Map<String, dynamic>.from(row);
  }

  Future<List<Map<String, dynamic>>> people(String search) async =>
      List<Map<String, dynamic>>.from(
        await client.rpc('campus_people', params: {'p_search': search}),
      );
  Future<List<Map<String, dynamic>>> followedPeople([
    String search = '',
  ]) async {
    final data = await client.rpc(
      'social_people',
      params: {
        'p_search': search,
        'p_scope': 'following',
        'p_owner': userId,
        'p_offset': 0,
      },
    );
    return (data['people'] as List)
        .take(30)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
  }

  Future<List<Map<String, dynamic>>> inbox() async =>
      List<Map<String, dynamic>>.from(await client.rpc('campus_conversations'));
  Future<List<UnifiedConversation>> serviceChats() =>
      ChatInboxService(client: client).getConversations();
  Future<Map<String, dynamic>> dashboard() async =>
      Map<String, dynamic>.from(await client.rpc('campus_dashboard'));
  Future<Map<String, dynamic>> circle(String id) async {
    final circle = await client
        .from('campus_circles')
        .select()
        .eq('id', id)
        .maybeSingle();
    if (circle == null) {
      throw StateError(
        'This Circle is unavailable or you are no longer a member.',
      );
    }
    final rows = await Future.wait([
      client.from('campus_members').select().eq('circle_id', id),
      client
          .from('campus_plans')
          .select()
          .eq('circle_id', id)
          .order('departure_at')
          .limit(100),
      client
          .from('campus_invites')
          .select()
          .eq('circle_id', id)
          .order('created_at', ascending: false)
          .limit(100),
    ]);
    final members = List<Map<String, dynamic>>.from(rows[0]);
    final profiles = <String, Map<String, dynamic>>{};
    bool namesUnavailable = false;
    if (members.isNotEmpty) {
      try {
        final people = await client
            .from('profile_directory')
            .select('id,name,avatar_url')
            .inFilter(
              'id',
              members.map((member) => member['user_id'] as String).toList(),
            );
        for (final person in people) {
          profiles[person['id'] as String] = person;
        }
      } catch (_) {
        namesUnavailable = true;
      }
    }
    return {
      ...circle,
      'members': [
        for (final member in members)
          {
            ...member,
            'name': profiles[member['user_id']]?['name'],
            'avatar_url': profiles[member['user_id']]?['avatar_url'],
          },
      ],
      'member_profiles_error': namesUnavailable,
      'plans': rows[1],
      'invites': rows[2],
    };
  }

  Future<List<Map<String, dynamic>>> mutualPeople([String search = '']) async {
    final rows = (await dashboard())['mutuals'] as List? ?? [];
    return rows
        .map((row) => Map<String, dynamic>.from(row as Map))
        .where(
          (row) => '${row['name']}'.toLowerCase().contains(
            search.trim().toLowerCase(),
          ),
        )
        .toList();
  }

  Future<List<Map<String, dynamic>>> shareRecipients() async {
    final data = await Future.wait([inbox(), followedPeople()]);
    final people = <String, Map<String, dynamic>>{};
    for (final row in data[1]) {
      people[row['id']] = row;
    }
    for (final row in data[0]) {
      if (row['peer_id'] != null) {
        people[row['peer_id']] = {'id': row['peer_id'], 'name': row['title']};
      }
    }
    return people.values.toList()
      ..sort((a, b) => '${a['name']}'.compareTo('${b['name']}'));
  }

  Future<void> saveGroup({
    required String id,
    required String name,
    required String description,
    required List<String> members,
    required bool create,
    String? imageUrl,
  }) async {
    try {
      await client.rpc(
        create && imageUrl != null
            ? 'campus_save_group_with_photo'
            : 'campus_save_group',
        params: {
          'p_id': id,
          'p_name': name,
          'p_description': description,
          'p_members': members,
          if (create && imageUrl != null)
            'p_image_url': imageUrl
          else
            'p_create': create,
        },
      );
      notifyChanges();
    } on PostgrestException catch (error) {
      throw GroupException(groupErrorMessage(error));
    } on SocketException {
      throw const GroupException(
        'Couldn’t connect. Your group details are kept. Check your connection and try again.',
      );
    }
  }

  Future<String> uploadGroupPhoto({
    required File file,
    required String groupId,
    required String clientId,
  }) async {
    final length = await file.length();
    if (length == 0 || length > 5 * 1024 * 1024)
      throw const GroupException('Choose a group photo smaller than 5 MB.');
    final reader = await file.open();
    late List<int> header;
    try {
      header = await reader.read(12);
    } finally {
      await reader.close();
    }
    final (extension, mime) = switch (header) {
      [0xff, 0xd8, 0xff, ...] => ('jpg', 'image/jpeg'),
      [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, ...] => (
        'png',
        'image/png',
      ),
      [0x52, 0x49, 0x46, 0x46, _, _, _, _, 0x57, 0x45, 0x42, 0x50] => (
        'webp',
        'image/webp',
      ),
      _ => throw const GroupException('Choose a JPG, PNG or WebP group photo.'),
    };
    final path = '$userId/$groupId/$clientId.$extension';
    final bucket = client.storage.from(groupPhotoBucket);
    try {
      await bucket.upload(
        path,
        file,
        fileOptions: FileOptions(contentType: mime, upsert: false),
      );
    } on StorageException catch (error) {
      if (error.statusCode == '409' || error.error == 'Duplicate') {
        await bucket.createSignedUrl(path, 60);
      } else {
        throw const GroupException(
          'Couldn’t upload the group photo. Try again or choose another photo.',
        );
      }
    }
    return '$groupPhotoPrefix$path';
  }

  Future<String?> groupPhotoUrl(String? reference) async {
    if (reference == null || reference.isEmpty) return null;
    if (Uri.tryParse(reference)?.scheme == 'https') return reference;
    if (!reference.startsWith(groupPhotoPrefix)) return null;
    final path = reference.substring(groupPhotoPrefix.length);
    final key = 'group:$userId:$path';
    final cached = _photoUrls[key];
    if (cached?.expires.isAfter(DateTime.now()) == true) return cached!.url;
    final url = await client.storage
        .from(groupPhotoBucket)
        .createSignedUrl(path, 300);
    _photoUrls[key] = (
      url: url,
      expires: DateTime.now().add(const Duration(minutes: 3)),
    );
    return url;
  }

  Future<void> setGroupPhoto(String id, String? imageUrl) async {
    try {
      await client.rpc(
        'campus_set_group_photo',
        params: {'p_id': id, 'p_image_url': imageUrl},
      );
      notifyChanges();
    } on PostgrestException catch (error) {
      throw GroupException(groupErrorMessage(error));
    }
  }

  Future<void> updateGroupField(String id, String field, String value) async {
    if (!{'name', 'description'}.contains(field)) {
      throw const GroupException('Choose the group name or description.');
    }
    try {
      await client.rpc(
        'campus_update_group_info',
        params: {'p_id': id, 'p_field': field, 'p_value': value},
      );
      notifyChanges();
    } on PostgrestException catch (error) {
      throw GroupException(groupErrorMessage(error));
    }
  }

  Future<void> groupAction(String actionName, Map<String, dynamic> data) async {
    if (!{
      'set_role',
      'transfer',
      'remove_member',
      'leave',
      'delete_circle',
      'revoke_invite',
    }.contains(actionName)) {
      throw const GroupException('This group action is unavailable.');
    }
    try {
      await action(actionName, data);
    } on PostgrestException catch (error) {
      throw GroupException(groupErrorMessage(error));
    }
  }

  Future<Map<String, dynamic>?> groupIdentity(String id) => client
      .from('campus_circles')
      .select('name,image_url')
      .eq('id', id)
      .maybeSingle();

  Future<ServiceChatContext> chatContext(String kind, String id) async =>
      ServiceChatContext.fromMap(
        Map<String, dynamic>.from(
          await client.rpc(
            'campus_chat_context',
            params: {'p_kind': kind, 'p_id': id},
          ),
        ),
      );

  Future<void> sendPersonMessage({
    required String peerId,
    required String body,
    required String clientId,
    ServiceChatContext? context,
    String? imageUrl,
  }) async {
    await client.rpc(
      'campus_send_person_message',
      params: {
        'p_peer': peerId,
        'p_body': body,
        'p_client_id': clientId,
        'p_context_kind': context?.kind,
        'p_context_id': context?.id,
        'p_image_url': imageUrl,
      },
    );
    notifyChanges();
  }

  Future<String> uploadChatPhoto(
    ServiceChatContext context,
    File file,
    String clientId,
  ) async {
    final prefix = switch (context.kind) {
      'transport' => context.id,
      'delivery' => 'delivery_${context.id}',
      'carpool' => 'carpool_${context.id}',
      'marketplace' => 'market_${context.id}',
      _ => throw StateError('Unsupported service'),
    };
    final ext = file.path.split('.').last.toLowerCase();
    final path = '$prefix/$userId/$clientId.$ext';
    await client.storage
        .from('chat-images')
        .upload(path, file, fileOptions: const FileOptions(upsert: false));
    return client.storage.from('chat-images').getPublicUrl(path);
  }

  Future<String> uploadConversationPhoto({
    required File file,
    required String clientId,
    String? peerId,
    String? circleId,
    ServiceChatContext? context,
  }) async {
    if ((peerId == null) == (circleId == null)) {
      throw StateError('Choose one conversation.');
    }
    if (await file.length() > 8 * 1024 * 1024) {
      throw StateError('Choose a photo smaller than 8 MB.');
    }
    if (context != null) return uploadChatPhoto(context, file, clientId);
    final ext = file.path.split('.').last.toLowerCase();
    final mime = switch (ext) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'heic' => 'image/heic',
      'heif' => 'image/heif',
      _ => throw StateError('Choose a JPG, PNG, WebP or HEIC photo.'),
    };
    final prefix = circleId == null
        ? 'direct/$userId/$peerId'
        : 'circle/$circleId/$userId';
    final path = '$prefix/$clientId.$ext';
    final bucket = client.storage.from(chatPhotoBucket);
    try {
      await bucket.upload(
        path,
        file,
        fileOptions: FileOptions(contentType: mime, upsert: false),
      );
    } on StorageException catch (error) {
      if (error.statusCode != '409' && error.error != 'Duplicate') rethrow;
      // A timed-out upload may already have completed. Check access instead of
      // uploading again or changing the message's idempotency key.
      await bucket.createSignedUrl(path, 60);
    }
    return '$chatPhotoPrefix$path';
  }

  Future<void> sendConversationPhoto({
    required String imageUrl,
    required String body,
    required String clientId,
    String? peerId,
    String? circleId,
    ServiceChatContext? context,
  }) async {
    if (context != null) {
      await sendPersonMessage(
        peerId: peerId!,
        body: body,
        clientId: clientId,
        context: context,
        imageUrl: imageUrl,
      );
      return;
    }
    if (!imageUrl.startsWith(chatPhotoPrefix)) {
      throw StateError('Upload the photo before sending it.');
    }
    await client.rpc(
      'campus_send_chat_photo',
      params: {
        'p_peer': peerId,
        'p_circle': circleId,
        'p_body': body,
        'p_client_id': clientId,
        'p_image_path': imageUrl.substring(chatPhotoPrefix.length),
      },
    );
    notifyChanges();
  }

  Future<List<Map<String, dynamic>>> _resolvePhotos(
    List<Map<String, dynamic>> rows,
  ) async {
    final now = DateTime.now();
    final pending = <String>{};
    for (final row in rows) {
      final image = row['image_url'];
      if (image is String && image.startsWith(chatPhotoPrefix)) {
        final path = image.substring(chatPhotoPrefix.length);
        if (!(_photoUrls[path]?.expires.isAfter(now) ?? false)) {
          pending.add(path);
        }
      }
    }
    if (pending.isNotEmpty) {
      try {
        final urls = await client.storage
            .from(chatPhotoBucket)
            .createSignedUrls(pending.toList(), 3600);
        for (final photo in urls) {
          _photoUrls[photo.path] = (
            url: photo.signedUrl,
            expires: now.add(const Duration(minutes: 50)),
          );
        }
      } catch (_) {
        // A missing or temporarily unavailable photo must not hide the chat.
      }
    }
    return rows.map((row) {
      final image = row['image_url'];
      if (image is! String || !image.startsWith(chatPhotoPrefix)) return row;
      final cached = _photoUrls[image.substring(chatPhotoPrefix.length)];
      return cached != null && cached.expires.isAfter(now)
          ? {...row, 'image_url': cached.url}
          : {...row, 'image_url': null, 'image_unavailable': true};
    }).toList();
  }

  Future<List<Map<String, dynamic>>> messages({
    String? circleId,
    String? peerId,
    Map<String, dynamic>? before,
  }) async {
    final rows = List<Map<String, dynamic>>.from(
      await client.rpc(
        circleId == null ? 'campus_person_thread' : 'campus_thread',
        params: circleId == null
            ? {
                'p_peer': peerId,
                'p_before': before?['created_at'],
                'p_before_source': before?['message_source'],
                'p_before_id': before?['id'],
              }
            : {
                'p_circle': circleId,
                'p_peer': null,
                'p_before': before?['created_at'],
                'p_before_id': before?['id'],
              },
      ),
    );
    return _resolvePhotos(rows);
  }

  Future<void>? _radarReady;
  Future<void> _requireRadarBackend() async {
    try {
      final version = await client.rpc('campus_radar_version');
      if (version is! num || version < 4) {
        throw const CampusRadarSetupException();
      }
    } on PostgrestException catch (error) {
      if (error.code == 'PGRST202' || error.code == '42883') {
        throw const CampusRadarSetupException();
      }
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> radar(
    double south,
    double west,
    double north,
    double east,
  ) async {
    try {
      await (_radarReady ??= _requireRadarBackend());
    } catch (_) {
      _radarReady = null;
      rethrow;
    }
    final rows =
        List<Map<String, dynamic>>.from(
          await client.rpc(
            'campus_radar',
            params: {
              'p_south': south,
              'p_west': west,
              'p_north': north,
              'p_east': east,
            },
          ),
        ).where((row) {
          final details = row['details'];
          if (details is! Map) return false;
          return switch (row['kind']) {
            'carpool' => details['destination'] is String,
            'listing' => details['item_location'] is String,
            'delivery' || 'solo' =>
              row['resource_id'] == null &&
                  details['completed_requests'] is num,
            _ => false,
          };
        }).toList();
    // Older Radar projections omit cover URLs. Read only the public listings
    // already returned as pins, using the existing Marketplace RLS policies.
    final missing = <String>{
      for (final row in rows)
        if (row['kind'] == 'listing' &&
            (row['details'] as Map)['image_url']
                    ?.toString()
                    .trim()
                    .isNotEmpty !=
                true &&
            row['resource_id'] is String)
          row['resource_id'] as String,
    };
    if (missing.isEmpty) return rows;
    try {
      final photos = await client
          .from('marketplace_listings')
          .select('id,image_url')
          .inFilter('id', missing.toList())
          .eq('status', 'available');
      final covers = {
        for (final photo in photos) photo['id']: photo['image_url'],
      };
      return [
        for (final row in rows)
          if (row['kind'] == 'listing' &&
              missing.contains(row['resource_id']) &&
              covers[row['resource_id']] is String)
            {
              ...row,
              'details': {
                ...row['details'] as Map,
                'image_url': covers[row['resource_id']],
              },
            }
          else
            row,
      ];
    } catch (_) {
      // Photo loading must not remove otherwise valid map results.
      return rows;
    }
  }

  /// One shared realtime channel per client, with serialized per-screen reads.
  /// In-flight responses from a previous identity are never emitted.
  Stream<T> watch<T>(Future<T> Function() query) {
    late StreamController<T> controller;
    StreamSubscription<void>? subscription;
    Timer? debounce;
    bool running = false, dirty = false, cancelled = false;
    final account = client.auth.currentUser?.id;
    Future<void> refresh() async {
      if (cancelled) return;
      if (running) {
        dirty = true;
        return;
      }
      running = true;
      try {
        if (client.auth.currentUser?.id != account) {
          throw StateError('Account changed. Reopen this page.');
        }
        final value = await query();
        if (!cancelled && client.auth.currentUser?.id == account) {
          controller.add(value);
        }
      } catch (error, stack) {
        if (!cancelled) controller.addError(error, stack);
      } finally {
        running = false;
        if (dirty && !cancelled) {
          dirty = false;
          unawaited(refresh());
        }
      }
    }

    controller = StreamController<T>(
      onListen: () {
        subscription = (invalidations ?? _events.stream).listen((_) {
          debounce?.cancel();
          debounce = Timer(const Duration(milliseconds: 80), refresh);
        });
        refresh();
      },
      onCancel: () async {
        cancelled = true;
        debounce?.cancel();
        await subscription?.cancel();
      },
    );
    return controller.stream;
  }
}

class _CampusEvents {
  _CampusEvents(this.client);
  final SupabaseClient client;
  RealtimeChannel? channel;
  StreamSubscription<AuthState>? auth;
  Timer? timer;
  late final events = StreamController<void>.broadcast(
    onListen: _start,
    onCancel: _stop,
  );
  Stream<void> get stream => events.stream;
  void notify() {
    if (events.hasListener) events.add(null);
  }

  void _start() {
    channel = client.channel('campus-${campusRequestId()}');
    for (final table in [
      'profiles',
      'campus_circles',
      'community_follows',
      'community_reviews',
      'campus_members',
      'campus_invites',
      'campus_connections',
      'campus_plans',
      'campus_responses',
      'campus_messages',
      'campus_public_points',
      'campus_blocks',
      'campus_reads',
      'campus_attention_seen',
      'campus_availability',
      'campus_private_shares',
      'campus_saved_places',
      'carpool_rides',
      'marketplace_listings',
      'campus_food_spots',
      'campus_radar_places',
      'job_handoffs',
      'earnings_ledger',
      'withdrawal_requests',
      'notifications',
      'carpool_bookings',
      'marketplace_orders',
      'transport_bookings',
      'delivery_requests',
      'booking_messages',
      'carpool_messages',
      'delivery_messages',
      'marketplace_messages',
    ]) {
      channel!.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: table,
        callback: (_) => notify(),
      );
    }
    channel!.subscribe((status, error) {
      if (status == RealtimeSubscribeStatus.subscribed) notify();
    });
    timer = Timer.periodic(const Duration(seconds: 15), (_) => notify());
    auth = client.auth.onAuthStateChange.listen(
      (_) {
        notify();
      },
      onError: (Object error) {
        notify();
      },
    );
  }

  Future<void> _stop() async {
    timer?.cancel();
    timer = null;
    final old = channel;
    channel = null;
    final oldAuth = auth;
    auth = null;
    await oldAuth?.cancel();
    if (old != null) await client.removeChannel(old);
  }
}

class CampusRadarSetupException implements Exception {
  const CampusRadarSetupException();
  String get message =>
      'Live Radar needs a server update before rides, listings and food spots can appear. Your saved bookings and listings are unchanged.';
}

class GroupException implements Exception {
  const GroupException(this.message);
  final String message;
  @override
  String toString() => message;
}

String groupErrorMessage(PostgrestException error) {
  final message = error.message.toLowerCase();
  if (message.contains('only friends'))
    return 'A selected person no longer follows you back, or you no longer follow them. Refresh your friends and try again.';
  if (message.contains('owner required') ||
      message.contains('only the owner can remove'))
    return 'Only the group owner can make this change.';
  if (message.contains('transfer ownership'))
    return 'Transfer group ownership to another member first.';
  if (message.contains('member unavailable'))
    return 'This person is no longer a member. Refresh the group and try again.';
  if (message.contains('description within'))
    return 'Keep the group description within 1000 characters.';
  if (message.contains('administrator required'))
    return 'Only the group owner or an administrator can make this change.';
  if (message.contains('conflicting group retry'))
    return 'This group was already created with different details. Reopen it from Community.';
  if (message.contains('choose up to 100'))
    return 'You can add up to 100 friends at a time.';
  if (message.contains('enter a group name'))
    return 'Enter a group name of up to 80 characters and a description of up to 1000 characters.';
  if (message.contains('sign in'))
    return 'Please sign in again before creating a group.';
  if (message.contains('group photo'))
    return 'Choose and upload a new group photo, then try again.';
  if (error.code == 'PGRST202')
    return 'Group creation is temporarily unavailable. Please try again shortly.';
  return 'Couldn’t save the group right now. Your group details and selected friends are kept. Please try again.';
}
