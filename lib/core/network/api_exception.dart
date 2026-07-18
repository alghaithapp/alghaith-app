class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.code});

  final String message;
  final int? statusCode;
  final String? code;

  @override
  String toString() {
    final codePart = (code ?? '').trim();
    if (codePart.isEmpty) return message;
    return '$message [$codePart]';
  }
}
