/// TEMP until P0 provides date formatting: js app.js weekdayShort / monthShort (Sunday first, like Date.getDay()).
library;

import '../../../core/core.dart';

const _wdEn = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const _wdLa = ['ອາທິດ', 'ຈັນ', 'ອັງຄານ', 'ພຸດ', 'ພະຫັດ', 'ສຸກ', 'ເສົາ'];
const _monEn = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const _monLa = ['ມັງກອນ', 'ກຸມພາ', 'ມີນາ', 'ເມສາ', 'ພຶດສະພາ', 'ມິຖຸນາ', 'ກໍລະກົດ', 'ສິງຫາ', 'ກັນຍາ', 'ຕຸລາ', 'ພະຈິກ', 'ທັນວາ'];

String weekdayShort(int wd, {String? lang}) => ((lang ?? I18n.instance.lang) == 'la' ? _wdLa : _wdEn)[wd % 7];

/// month 0..11
String monthShort(int m, {String? lang}) => (lang ?? I18n.instance.lang) == 'la' ? _monLa[m] : _monEn[m].substring(0, 3);
