/// Accept a lost acknowledgement only when the server confirms the requested phase.
Future<void> confirmTaxiStatus({
  required String expectedStatus,
  required Future<void> Function() send,
  required Future<String?> Function() readStatus,
}) async {
  try {
    await send();
  } catch (_) {
    String? actual;
    try {
      actual = await readStatus();
    } catch (_) {}
    if (actual != expectedStatus) rethrow;
  }
}
