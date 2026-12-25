import 'package:supabase_flutter/supabase_flutter.dart';

class EmailPreferences {
  const EmailPreferences({
    required this.enabled,
    required this.bookings,
    required this.payments,
    required this.reminders,
    required this.account,
    required this.deliveryReady,
    this.email,
    this.demoAddress = false,
  });
  final bool enabled, bookings, payments, reminders, account, deliveryReady;
  final String? email;
  final bool demoAddress;
  factory EmailPreferences.fromMap(Map<String, dynamic> data) =>
      EmailPreferences(
        enabled: data['enabled'] == true,
        bookings: data['bookings'] == true,
        payments: data['payments'] == true,
        reminders: data['reminders'] == true,
        account: data['account'] == true,
        deliveryReady: data['delivery_ready'] == true,
        email: data['email'] as String?,
        demoAddress: data['demo_address'] == true,
      );
  Map<String, dynamic> parameters({
    bool? enabled,
    bool? bookings,
    bool? payments,
    bool? reminders,
    bool? account,
  }) => {
    'p_enabled': enabled ?? this.enabled,
    'p_bookings': bookings ?? this.bookings,
    'p_payments': payments ?? this.payments,
    'p_reminders': reminders ?? this.reminders,
    'p_account': account ?? this.account,
  };
}

class EmailPreferencesService {
  EmailPreferencesService({SupabaseClient? client})
    : client = client ?? Supabase.instance.client;
  final SupabaseClient client;
  Future<EmailPreferences> load() async => EmailPreferences.fromMap(
    Map<String, dynamic>.from(await client.rpc('khidma_email_settings')),
  );
  Future<EmailPreferences> save(Map<String, dynamic> values) async =>
      EmailPreferences.fromMap(
        Map<String, dynamic>.from(
          await client.rpc('khidma_save_email_settings', params: values),
        ),
      );
}
