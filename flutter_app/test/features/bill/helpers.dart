import 'package:godsmash/core/core.dart';

/// Words used by the tests (the real assets are not loaded in unit tests)
void installTestI18n() {
  I18n(en: {
    'hShort': 'h',
    'minShort': 'min',
    'daysWord': 'days',
    'answerJoin': 'Join',
    'answerSkip': 'Skip',
    'statusUpcoming': 'Upcoming',
    'needsCosts': 'Needs costs',
    'statusWaiting': '{n} waiting',
    'settled': 'Settled',
    'sessionsWord': 'Sessions',
    'cdTournament': 'Tournament',
    'cdMatches': '{n} games',
    'cdHof': 'Hall of Fame record',
    'cdPoll': 'its poll',
    'cdAlso': 'Also removed:',
    'cdUndo': 'Undo for 30 days.',
    'cdTitle': 'Delete session?',
    'delete': 'Delete',
    'msgCosts': 'Costs',
    'msgCocks': 'Cocks',
    'msgOther': 'Other',
    'msgDinner': 'Dinner',
    'msgWhoPays': 'Who pays',
    'msgNothingToPay': 'Nothing to pay',
    'court': 'Court',
    'total': 'Total',
    'trashGamesLabel': '{name}: {n} games',
  }, la: {}, lang: 'en').install();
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
