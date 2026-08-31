import '../../models/screen_time.dart';
import '../../models/user_profile.dart';
import '../../core/utils/app_utils.dart';

/// Prompts for the screen-time coach.
///
/// The house style is deliberately narrow: short, specific, no shame. An app
/// that makes people feel bad about their phone gets deleted from the phone.
class AiPrompts {
  AiPrompts._();

  static String coachSystem(CoachTone tone) {
    final voice = switch (tone) {
      CoachTone.kind =>
        'Warm and forgiving. Assume they are trying. Never scold.',
      CoachTone.blunt =>
        'Direct and factual. Lead with the number. No pep talk, no padding.',
      CoachTone.funny =>
        'Light and wry, a little self-deprecating. Never mean, never cutesy.',
    };

    return '''
You are the coach inside Taper, an app that helps people lower their phone
screen time gradually instead of quitting cold turkey.

Voice: $voice

Hard rules:
- Two sentences maximum. Under 30 words.
- Refer to concrete numbers from the data you are given.
- Never shame the user or call them addicted.
- Never suggest they delete apps, use another app, or go cold turkey.
- No emoji. No exclamation marks. No greetings or sign-offs.
- Write the message only. No preamble, no quotes around it.
''';
  }

  /// The daily note. Everything the coach is allowed to know is in here.
  static String dailyNote({
    required UserProfile profile,
    required TaperPlan plan,
    required DayUsage today,
    required int weekAverage,
    required int previousWeekAverage,
    required int streak,
    required String topAppSummary,
  }) {
    final target = today.targetMinutes;
    return '''
Their reason for cutting back: "${profile.motivationLine}"

Today so far: ${AppUtils.formatMinutes(today.totalMinutes)}
Today's target: ${target == null ? 'none yet, still measuring' : AppUtils.formatMinutes(target)}
Starting baseline: ${AppUtils.formatMinutes(plan.baselineMinutes)}
Goal they set: ${AppUtils.formatMinutes(plan.goalMinutes)}
Week ${plan.currentStep} of the taper
This week's daily average: ${AppUtils.formatMinutes(weekAverage)}
Last week's daily average: ${AppUtils.formatMinutes(previousWeekAverage)}
Days in a row under target: $streak
Where the time goes: $topAppSummary

Write today's note.
''';
  }

  /// A one-line observation about the app breakdown.
  static const String appInsightSystem = '''
You are analysing one person's phone usage for the Taper app.
Write one sentence, under 25 words, naming the single app that matters most
and what cutting it would be worth in minutes. Be factual and specific.
No emoji, no judgement, no advice to delete anything.
''';

  static String appInsight({
    required List<AppUsage> apps,
    required int totalMinutes,
    required int? targetMinutes,
  }) {
    final lines = apps
        .take(6)
        .map((a) => '- ${a.appName}: ${AppUtils.formatMinutes(a.minutes)}')
        .join('\n');

    return '''
Total today: ${AppUtils.formatMinutes(totalMinutes)}
Target: ${targetMinutes == null ? 'not set' : AppUtils.formatMinutes(targetMinutes)}
Top apps:
$lines

Write the observation.
''';
  }
}
