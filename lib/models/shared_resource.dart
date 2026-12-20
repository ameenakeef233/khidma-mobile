/// An internal source reference. Never a public URL or authorization token.
class SharedResource {
  const SharedResource(this.kind, this.id);
  final String kind, id;
  static const kinds = {
    'carpool',
    'listing',
    'profile',
    'plan',
    'location',
    'invite',
    'private',
    'service',
  };
  static final _uuid = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
  static SharedResource? fromMap(Map<String, dynamic> data) {
    final kind = data['kind'], id = data['id'];
    if (kind is! String ||
        id is! String ||
        !kinds.contains(kind) ||
        !_uuid.hasMatch(id))
      return null;
    return SharedResource(kind, id);
  }

  Map<String, String> toMap() => {'kind': kind, 'id': id};
}
