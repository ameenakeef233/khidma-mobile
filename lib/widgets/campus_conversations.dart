import '../services/campus_service.dart';
import 'campus_ui.dart';

Future<List<Map<String, dynamic>>> loadCampusConversations(
  CampusService service,
) => service.inbox();

List<Map<String, dynamic>> withRecentMessages(
  List<Map<String, dynamic>> inbox,
  List<Map<String, dynamic>> recent,
  String user,
) {
  final latest = <(bool, String), Map<String, dynamic>>{};
  for (final message in recent) {
    final circle = message['circle_id'];
    final peer = message['sender_id'] == user
        ? message['recipient_id']
        : message['sender_id'];
    if (circle == null &&
        (peer == null ||
            (message['sender_id'] != user &&
                message['recipient_id'] != user))) {
      continue;
    }
    latest.putIfAbsent((
      circle != null,
      (circle ?? peer) as String,
    ), () => message);
  }
  final result = <Map<String, dynamic>>[];
  for (final row in inbox) {
    final circle = row['circle_id'];
    final message =
        latest[(circle != null, row['circle_id'] ?? row['peer_id'])];
    final body = (message?['body'] as String?)?.trim() ?? '';
    final kind = message?['content_kind'];
    result.add({
      ...row,
      if (message != null) ...{
        'time': message['created_at'],
        'preview': kind != null
            ? campusKind(kind).$2
            : body.isEmpty
            ? null
            : body,
      },
    });
  }
  return result..sort((a, b) {
    final byTime = (b['time'] ?? '').toString().compareTo(
      (a['time'] ?? '').toString(),
    );
    return byTime != 0
        ? byTime
        : ((b['unread'] as num?) ?? 0).compareTo((a['unread'] as num?) ?? 0);
  });
}
