import 'package:material_ui/material_ui.dart';

/// Team colours of the live score: [name, A from, A to, B from, B to]. js/livescore.js LS_THEMES / LS_PALETTE_TEAMS.
@immutable
class TeamColors {
  const TeamColors(this.name, this.aFrom, this.aTo, this.bFrom, this.bTo);
  final String name;
  final Color aFrom;
  final Color aTo;
  final Color bFrom;
  final Color bTo;
}

class LiveColors {
  LiveColors._();

  /// js LS_THEMES (18 sets, same order: the index is what a special theme points to)
  static const List<TeamColors> themes = [
    TeamColors('Classic', Color(0xFFE2554F), Color(0xFFEF7A73), Color(0xFF4F86F0), Color(0xFF7AA2F5)),
    TeamColors('Sunset', Color(0xFFF97316), Color(0xFFFB923C), Color(0xFF7C3AED), Color(0xFFA78BFA)),
    TeamColors('Forest', Color(0xFF16A34A), Color(0xFF4ADE80), Color(0xFF0F766E), Color(0xFF2DD4BF)),
    TeamColors('Ocean', Color(0xFF0891B2), Color(0xFF22D3EE), Color(0xFF4338CA), Color(0xFF818CF8)),
    TeamColors('Night', Color(0xFFDB2777), Color(0xFFF472B6), Color(0xFF1E293B), Color(0xFF475569)),
    TeamColors('Royal', Color(0xFFCA8A04), Color(0xFFFACC15), Color(0xFF1E3A8A), Color(0xFF3B82F6)),
    TeamColors('Halloween', Color(0xFFEA580C), Color(0xFFFB923C), Color(0xFF4C1D95), Color(0xFF7C3AED)),
    TeamColors('Christmas', Color(0xFFB91C1C), Color(0xFFEF4444), Color(0xFF166534), Color(0xFF22C55E)),
    TeamColors('Chinese New Year', Color(0xFFDC2626), Color(0xFFF87171), Color(0xFFB45309), Color(0xFFFCD34D)),
    TeamColors('Arcade', Color(0xFFC026D3), Color(0xFFE879F9), Color(0xFF0891B2), Color(0xFF22D3EE)),
    TeamColors('Ninja Village', Color(0xFFEA580C), Color(0xFFFB923C), Color(0xFF1E3A8A), Color(0xFF3B82F6)),
    TeamColors('Dragon Orbs', Color(0xFFD97706), Color(0xFFFCD34D), Color(0xFF1D4ED8), Color(0xFF60A5FA)),
    TeamColors('Pirate Seas', Color(0xFFDC2626), Color(0xFFF87171), Color(0xFF1D4ED8), Color(0xFFFBBF24)),
    TeamColors('Soul Reaper', Color(0xFFEA580C), Color(0xFFFB923C), Color(0xFF18181B), Color(0xFF52525B)),
    TeamColors('Kitty Pink', Color(0xFFDB2777), Color(0xFFF9A8D4), Color(0xFF9D174D), Color(0xFFF472B6)),
    TeamColors('Sky Pocket', Color(0xFF0284C7), Color(0xFF38BDF8), Color(0xFFDC2626), Color(0xFFFBBF24)),
    TeamColors('Valentine', Color(0xFFE11D48), Color(0xFFFB7185), Color(0xFF9F1239), Color(0xFFFDA4AF)),
    TeamColors('Cursed Night', Color(0xFF6D28D9), Color(0xFFA78BFA), Color(0xFF0369A1), Color(0xFF38BDF8)),
  ];

  /// js LS_SPECIAL_IDX: a special theme gives the live score its own team colours (index into [themes])
  static const Map<String, int> specialIndex = {
    'halloween': 6,
    'cny': 8,
    'orbs': 11,
    'pirate': 12,
    'reaper': 13,
    'doraemon': 15,
    'valentine': 16,
    'jujutsu': 17,
  };

  /// js LS_PALETTE_TEAMS: without a special theme the team colours follow the app palette
  static const Map<String, TeamColors> paletteTeams = {
    'navy': TeamColors('Navy', Color(0xFF0D9488), Color(0xFF2DD4BF), Color(0xFFEA580C), Color(0xFFFB923C)),
    'mint': TeamColors('Mint', Color(0xFF0D9488), Color(0xFF2DD4BF), Color(0xFFEA580C), Color(0xFFFB923C)),
    'violet': TeamColors('Violet', Color(0xFF7C4DFF), Color(0xFFA78BFA), Color(0xFF0D9488), Color(0xFF5EEAD4)),
    'lilac': TeamColors('Lilac', Color(0xFF7C4DFF), Color(0xFFA78BFA), Color(0xFF0D9488), Color(0xFF5EEAD4)),
    'court': TeamColors('Court', Color(0xFF1D5FD1), Color(0xFF60A5FA), Color(0xFFD97706), Color(0xFFFBBF24)),
    'sky': TeamColors('Sky', Color(0xFF1D5FD1), Color(0xFF60A5FA), Color(0xFFD97706), Color(0xFFFBBF24)),
    'clean': TeamColors('Clean', Color(0xFF3B74D9), Color(0xFF7AA2F5), Color(0xFF059669), Color(0xFF34D399)),
    'paper': TeamColors('Paper', Color(0xFF3B74D9), Color(0xFF7AA2F5), Color(0xFF059669), Color(0xFF34D399)),
    'midnight': TeamColors('Midnight', Color(0xFF5B4DFF), Color(0xFF8B80FF), Color(0xFFDB2777), Color(0xFFF472B6)),
    'sunrise': TeamColors('Sunrise', Color(0xFFEA580C), Color(0xFFFB923C), Color(0xFF0D9488), Color(0xFF2DD4BF)),
  };
}
