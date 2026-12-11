// The session whose Games tab should open the Add score form on arrival (the session screen bottom bar, js quickAddGame).
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AddScoreRequest extends Notifier<String?> {
  @override
  String? build() => null;
  void request(String? sessionId) => state = sessionId;
}

final addScoreRequestProvider = NotifierProvider<AddScoreRequest, String?>(AddScoreRequest.new);
