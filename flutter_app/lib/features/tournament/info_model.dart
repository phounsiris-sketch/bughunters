/// The text of the (i) rules sheet, as plain sections (js tourInfoModel). No widgets, so a test can check the words.
library;

import 'package:godsmash/core/core.dart';

import 'engine.dart';

class InfoSection {
  const InfoSection(this.h, this.p);
  final String h;
  final List<String> p;
}

class InfoModel {
  const InfoModel(this.title, this.sub, this.secs);
  final String title;
  final String sub;
  final List<InfoSection> secs;
}

String tourPairsListText(int q) => [for (var k = 1; k <= q / 2; k++) '#$k+#${q + 1 - k}'].join(', ');

/// n = players, [tour] = the tournament when there is one (format 1 gets the old rules), [per] = minutes per match (0 = default)
InfoModel tourInfoModel(int n, J? tour, [int per = 0]) {
  final hurt = InfoSection(t('tourInfoH5'), [t('tourInfoHurt')]);
  if (tour != null && tourFmt(tour) == 1) {
    final tn = (tour['n'] as num).toInt();
    return InfoModel(t('tourInfoTitle'), t('tourInfoFor', {'n': tn}), [
      InfoSection(t('tourInfoHOld'), [t(tn == 8 ? 'tourRule8' : 'tourRule6'), t(tn == 8 ? 'tourHow8' : 'tourHowRR')]),
      hurt,
    ]);
  }
  if (!tourSizeOk(n)) {
    return InfoModel(t('tourInfoTitle'), '', [
      InfoSection('', [t(n < tourMinN ? 'tourNeedMin' : 'tourNeedMax', {'n': n}), t('tourInfoRange')]),
      hurt,
    ]);
  }
  final e = tourEstimate(n, per, tour), q = e['q'] as int, kind = e['kind'] as String;
  final po = <String>[t('tourInfoPoIntro', {'q': q, 'pairs': tourPairsListText(q)})];
  po.add(t(kind == 'final' ? 'tourInfoPoFinal' : (kind == 'rr' ? 'tourInfoPoRR' : 'tourInfoPoBracket')));
  if (kind != 'rr') {
    po.add(t('tourInfoBo3'));
    po.add(t('tourInfoFormats'));
  }
  if (n > q) po.add(t('tourInfoBelow'));
  final minG = e['minGames'] as int, maxG = e['maxGames'] as int;
  return InfoModel(t('tourInfoTitle'), t('tourInfoFor', {'n': n}), [
    InfoSection(t('tourInfoH1'), [t('tourInfoMix', {'k': e['k'], 'g': e['mix']}), t('tourInfoRest', {'r': e['rest']})]),
    InfoSection(t('tourInfoH2'), [t('tourInfoTable')]),
    InfoSection(t('tourInfoH3'), po),
    InfoSection(t('tourInfoH4'), [t('tourInfoEst', {'est': tourEstimateText(e), 'per': e['per'], 'games': minG == maxG ? '$maxG' : '$minG–$maxG'})]),
    hurt,
  ]);
}
