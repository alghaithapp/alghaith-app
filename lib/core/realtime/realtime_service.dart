import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/phone_utils.dart';

class RealtimeService {
  final SupabaseClient _client;

  RealtimeService(this._client);

  RealtimeChannel subscribeToOrders({
    required String phone,
    required void Function(Map<String, dynamic> payload) onUpsert,
    required void Function(Map<String, dynamic> payload) onDelete,
  }) {
    return _client
        .channel('public:customer_orders')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'customer_orders',
          callback: (payload) {
            final record = payload.eventType == PostgresChangeEvent.delete
                ? payload.oldRecord
                : payload.newRecord;
            if (record['phone'] == phone ||
                record['merchant_phone'] == phone ||
                record['courier_phone'] == phone) {
              if (payload.eventType == PostgresChangeEvent.delete) {
                onDelete(payload.oldRecord);
              } else {
                onUpsert(payload.newRecord);
              }
            }
          },
        )
        .subscribe();
  }

  RealtimeChannel subscribeToTaxiRequests({
    required String phone,
    required void Function(Map<String, dynamic> payload) onNewRequest,
  }) {
    return _client
        .channel('public:taxi_requests')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'taxi_requests',
          callback: (payload) {
            final newRecord = payload.newRecord;
            onNewRequest(newRecord);
          },
        )
        .subscribe();
  }

  RealtimeChannel subscribeToChatMessages({
    required String threadType,
    required String threadId,
    required void Function() onInsert,
  }) {
    final normalizedType = threadType.trim();
    final normalizedId = threadId.trim();
    return _client
        .channel('chat:$normalizedType:$normalizedId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'chat_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'thread_id',
            value: normalizedId,
          ),
          callback: (payload) {
            final record = payload.newRecord;
            if (record['thread_type']?.toString() == normalizedType) {
              onInsert();
            }
          },
        )
        .subscribe();
  }

  bool _recordMatchesFilter(
    String filterColumn,
    String filterValue,
    Map<String, dynamic> record,
  ) {
    final raw = record[filterColumn]?.toString() ?? '';
    if (filterColumn == 'phone' || filterColumn == 'driver_phone') {
      return PhoneUtils.overlap(raw, filterValue);
    }
    return raw == filterValue;
  }

  RealtimeChannel subscribeToTable({
    required String table,
    required String filterColumn,
    required String filterValue,
    required void Function(Map<String, dynamic> payload) onData,
    PostgresChangeEvent event = PostgresChangeEvent.all,
    bool serverSideFilter = true,
  }) {
    final normalizedValue = filterValue.trim();
    final channelName =
        'public:$table:$filterColumn:$normalizedValue:${event.name}';
    final useServerFilter = serverSideFilter &&
        filterColumn != 'phone' &&
        filterColumn != 'driver_phone';
    return _client
        .channel(channelName)
        .onPostgresChanges(
          event: event,
          schema: 'public',
          table: table,
          filter: useServerFilter
              ? PostgresChangeFilter(
                  type: PostgresChangeFilterType.eq,
                  column: filterColumn,
                  value: normalizedValue,
                )
              : null,
          callback: (payload) {
            final record = payload.eventType == PostgresChangeEvent.delete
                ? payload.oldRecord
                : payload.newRecord;
            if (_recordMatchesFilter(filterColumn, normalizedValue, record)) {
              onData(record);
            }
          },
        )
        .subscribe();
  }

  void dispose() {
    _client.removeAllChannels();
  }
}
