import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_mode_service.dart';
import 'campus_service.dart';

class JobHandoff {
  const JobHandoff({
    required this.id,
    required this.kind,
    required this.jobId,
    required this.fromDriverId,
    required this.toDriverId,
    required this.pickup,
    required this.destination,
    required this.fare,
    required this.status,
    required this.expiresAt,
    this.fromName = 'Driver',
    this.toName = 'Driver',
  });
  final String id,
      kind,
      jobId,
      fromDriverId,
      toDriverId,
      pickup,
      destination,
      status,
      fromName,
      toName;
  final double fare;
  final DateTime expiresAt;
  String statusAt(DateTime now) =>
      status == 'pending' && !expiresAt.isAfter(now) ? 'expired' : status;
  factory JobHandoff.fromMap(Map<String, dynamic> row) => JobHandoff(
    id: row['id'] as String,
    kind: row['job_kind'] as String,
    jobId: row['job_id'] as String,
    fromDriverId: row['from_driver_id'] as String,
    toDriverId: row['to_driver_id'] as String,
    pickup: row['pickup_name'] as String,
    destination: row['destination_name'] as String,
    fare: (row['fare'] as num).toDouble(),
    status: row['status'] as String,
    expiresAt: DateTime.parse(row['expires_at'] as String),
    fromName: (row['from_driver'] as Map?)?['name'] as String? ?? 'Driver',
    toName: (row['to_driver'] as Map?)?['name'] as String? ?? 'Driver',
  );
}

class JobHandoffService {
  JobHandoffService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;
  final SupabaseClient _client;
  SupabaseClient get client => _client;
  bool get inDriverMode => AppModeService.modeFor(_client) == AppMode.driver;
  String? get userId => _client.auth.currentUser?.id;

  void _requireDriverMode() {
    if (userId == null)
      throw const JobHandoffException('Please sign in again.');
    if (AppModeService.modeFor(_client) != AppMode.driver) {
      throw const JobHandoffException(AppModeService.driverMessage);
    }
  }

  Future<T> _request<T>(Future<T> Function() task) async {
    try {
      return await task();
    } on PostgrestException catch (error) {
      if (['PGRST202', 'PGRST205', '42P01', '42883'].contains(error.code)) {
        throw const JobHandoffException(
          'Job handover is not available on this server yet. Please try again later.',
        );
      }
      throw JobHandoffException(error.message);
    }
  }

  Future<List<Map<String, dynamic>>> candidates(
    String kind,
    String jobId,
  ) async {
    _requireDriverMode();
    return _request(
      () async => List<Map<String, dynamic>>.from(
        await _client.rpc(
          'job_handoff_candidates',
          params: {'p_kind': kind, 'p_job_id': jobId, 'p_search': ''},
        ),
      ),
    );
  }

  Future<String> offer(String kind, String jobId, String toDriverId) async {
    _requireDriverMode();
    return _request(() async {
      final id = await _client.rpc(
        'offer_job_handoff',
        params: {
          'p_kind': kind,
          'p_job_id': jobId,
          'p_to_driver_id': toDriverId,
        },
      ) as String;
      CampusService(client: _client).notifyChanges();
      return id;
    });
  }

  Future<JobHandoff> get(String id) => _request(() async {
    final row = await _client
        .from('job_handoffs')
        .select(
          '*,from_driver:profile_directory!job_handoffs_from_driver_id_fkey(name),to_driver:profile_directory!job_handoffs_to_driver_id_fkey(name)',
        )
        .eq('id', id)
        .single();
    return JobHandoff.fromMap(row);
  });

  Future<String> respond(String id, String action) async {
    if (action == 'accept') _requireDriverMode();
    if (!['accept', 'decline', 'cancel'].contains(action))
      throw const JobHandoffException('Unknown handover action.');
    return _request(() async {
      final row = Map<String, dynamic>.from(
        await _client.rpc(
          'respond_job_handoff',
          params: {'p_id': id, 'p_action': action},
        ),
      );
      CampusService(client: _client).notifyChanges();
      return row['status'] as String;
    });
  }

  Stream<List<JobHandoff>> watchMine() => CampusService(client: _client).watch(
    () => _request(() async {
      final id = userId;
      if (id == null) return <JobHandoff>[];
      final rows = await _client
          .from('job_handoffs')
          .select(
            '*,from_driver:profile_directory!job_handoffs_from_driver_id_fkey(name),to_driver:profile_directory!job_handoffs_to_driver_id_fkey(name)',
          )
          .or('from_driver_id.eq.$id,to_driver_id.eq.$id')
          .order('created_at', ascending: false)
          .limit(50);
      return rows.map(JobHandoff.fromMap).toList();
    }),
  );
}

class JobHandoffException implements Exception {
  const JobHandoffException(this.message);
  final String message;
}
