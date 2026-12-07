/// Constants copied from the web app (js/perms.js, js/sessions.js, js/stats.js, js/stats-core.js,
/// js/tournament.js). Same values, same names (camelCase), so the QA docs map 1:1.
library;

/// js/perms.js SUPER_ADMIN_EMAIL: the app owner. firestore.rules checks the same address.
const String superAdminEmail = 'phounsiri.s@aidctech.com.la';

/// js/sessions.js ROUND_TO: payments round to the nearest 1,000 (LAK). THB and USD round to 1, see [Currency.roundTo].
const int roundTo = 1000;

/// js/stats.js
const double ratingStart = 1500;
const double ratingK = 32;
const int rankMinMatches = 10;
const int pairMinMatches = 5;

/// js/stats-core.js
const int minPartnerGames = 5;

/// js/tournament.js
const int tourMinN = 4;
const int tourMaxN = 20;
const int tourMaxScore = 30;
const int tourWo = 21;

/// Firestore doc id rule from firestore.rules idOk(): letters, digits, _ and -, 1 to 80 chars.
final RegExp idPattern = RegExp(r'^[A-Za-z0-9_-]{1,80}$');
