/// Utility helpers used across the app.
class AppUtils {
  AppUtils._();

  static String greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  static String formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    if (hours > 0) {
      return '${hours}h ${minutes}m';
    }
    if (minutes > 0) {
      return '${minutes}m ${seconds}s';
    }
    return '${seconds}s';
  }

  static String formatHours(double hours) {
    if (hours < 1) return '${(hours * 60).round()} min';
    return '${hours.toStringAsFixed(1)} hr';
  }

  /// Screen time, written the way people say it: "4h 20m", "45m".
  static String formatMinutes(int minutes) {
    final safe = minutes < 0 ? 0 : minutes;
    final hours = safe ~/ 60;
    final mins = safe % 60;
    if (hours == 0) return '${mins}m';
    if (mins == 0) return '${hours}h';
    return '${hours}h ${mins}m';
  }

  /// Long spans, for the cumulative "time you got back" figure.
  static String formatMinutesLong(int minutes) {
    final safe = minutes < 0 ? 0 : minutes;
    if (safe < 60) return '$safe minutes';
    final hours = safe / 60;
    if (safe < 60 * 24) {
      return '${hours.toStringAsFixed(hours < 10 ? 1 : 0)} hours';
    }
    final days = safe / (60 * 24);
    return '${days.toStringAsFixed(1)} days';
  }

  static int xpForLevel(int level) => level * level * 100;

  static int levelFromXp(int xp) {
    var level = 1;
    while (xpForLevel(level + 1) <= xp) {
      level++;
    }
    return level;
  }

  static int xpProgressInLevel(int xp, int level) {
    final currentLevelXp = xpForLevel(level);
    return xp - currentLevelXp;
  }

  static int xpNeededForNextLevel(int level) {
    return xpForLevel(level + 1) - xpForLevel(level);
  }

  static double xpProgressPercent(int xp, int level) {
    final needed = xpNeededForNextLevel(level);
    if (needed <= 0) return 1;
    return (xpProgressInLevel(xp, level) / needed).clamp(0.0, 1.0);
  }

  static String rankTitle(int level) {
    if (level >= 15) return 'Off the hook';
    if (level >= 10) return 'In control';
    if (level >= 6) return 'Cutting back';
    if (level >= 3) return 'Paying attention';
    return 'Just starting';
  }

  static double clampPercent(double value) => value.clamp(0.0, 100.0);
}
