import 'dart:convert';
import 'dart:io';

import 'package:godsmash/core/core.dart';

/// The real English strings (assets/i18n), so tests read what the user reads
void installTestI18n() {
  Map<String, String> read(String f) => (jsonDecode(File('assets/i18n/$f').readAsStringSync()) as Map<String, dynamic>).map((k, v) => MapEntry(k, v.toString()));
  I18n(en: {...read('en.json'), ...read('fl_en.json')}, la: {...read('la.json'), ...read('fl_la.json')}, lang: 'en').install();
}

SessionDoc ses(Map<String, dynamic> o, {String id = 's'}) => SessionDoc(id, {
      'date': '2026-10-01',
      'time': '17:00',
      'duration': 2,
      'calculated': true,
      'groupId': 'g',
      'players': ['a', 'b', 'c', 'd'],
      'courtCost': 0,
      'shuttleTotal': 0,
      'otherCosts': <dynamic>[],
      'dinner': null,
      'settled': <String, dynamic>{},
      ...o,
    });

PollDoc poll(Map<String, dynamic> o, {String id = 'p'}) => PollDoc(id, {
      'groupId': 'g',
      'createdBy': 'a',
      'status': 'draft',
      'date': '2026-10-10',
      'time': '18:00',
      'duration': 2,
      'courtId': 'c1',
      'courtName': 'Court One',
      'answers': ['Join', 'Skip'],
      'responses': <String, dynamic>{},
      ...o,
    });
