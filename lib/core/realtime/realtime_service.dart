import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/phone_utils.dart';

class RealtimeService {
  final SupabaseClient _client;

  RealtimeService(this._client);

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
    final isPhoneColumn =
        filterColumn == 'phone' || filterColumn == 'driver_phone';
    // أعمدة الهاتف قد تُخزَّن بصيغ مختلفة (+964… / 964… / 07…)، فيُفلتر
    // السيرفر بكل صيغ الرقم بدل إرسال كل تغييرات الجدول لكل جهاز.
    final phoneVariants =
        isPhoneColumn ? PhoneUtils.variants(normalizedValue) : const <String>[];
    PostgresChangeFilter? filter;
    if (serverSideFilter) {
      if (!isPhoneColumn) {
        filter = PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: filterColumn,
          value: normalizedValue,
        );
      } else if (phoneVariants.isNotEmpty) {
        filter = PostgresChangeFilter(
          type: PostgresChangeFilterType.inFilter,
          column: filterColumn,
          value: phoneVariants,
        );
      }
    }
    return _client
        .channel(channelName)
        .onPostgresChanges(
          event: event,
          schema: 'public',
          table: table,
          filter: filter,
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
