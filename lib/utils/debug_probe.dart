import 'dart:convert';

import 'package:http/http.dart' as http;

const String _debugIngestUrl =
    'http://127.0.0.1:7242/ingest/a804d910-1e9f-481f-895d-b53d7cf73138';

void debugProbe({
  required String runId,
  required String hypothesisId,
  required String location,
  required String message,
  Map<String, dynamic>? data,
}) {
  final payload = <String, dynamic>{
    'runId': runId,
    'hypothesisId': hypothesisId,
    'location': location,
    'message': message,
    'data': data ?? <String, dynamic>{},
    'timestamp': DateTime.now().millisecondsSinceEpoch,
  };

  http
      .post(
        Uri.parse(_debugIngestUrl),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      )
      .catchError((error) {
        // Silently ignore debug probe errors
        return http.Response('', 500);
      });
}
