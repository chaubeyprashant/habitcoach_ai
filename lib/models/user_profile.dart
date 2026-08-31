import 'package:equatable/equatable.dart';

/// Why the user wants their hours back. Asked once during onboarding and
/// quoted back at them on the days they're over target — a concrete reason
/// beats a generic "you've hit your limit".
enum ReductionReason {
  sleep('Sleep better', '😴'),
  focus('Focus and get work done', '🎯'),
  people('Be present with people', '🫂'),
  mood('Feel less anxious and scattered', '🌤️'),
  time('Get my time back for something else', '⏳'),
  other('Something else', '✨');

  const ReductionReason(this.label, this.icon);
  final String label;
  final String icon;
}

/// Tone the coach writes in.
enum CoachTone {
  kind('Kind', 'Warm and forgiving. Assumes you are trying.'),
  blunt('Blunt', 'Direct about the numbers. No sugar-coating.'),
  funny('Funny', 'Light and self-deprecating. Keeps it from feeling grim.');

  const CoachTone(this.label, this.description);
  final String label;
  final String description;
}

/// Everything we know about the person using the app.
///
/// v1 carried a goal/deadline/skill-level model for generic life coaching.
/// None of that survived the pivot: the only goal now is fewer hours on the
/// phone, and that lives on [TaperPlan].
class UserProfile extends Equatable {
  const UserProfile({
    required this.id,
    this.displayName,
    this.reason = ReductionReason.time,
    this.reasonDetail,
    this.coachTone = CoachTone.kind,
    this.onboardingComplete = false,
    this.createdAt,
    this.xp = 0,
    this.level = 1,
    this.currentStreak = 0,
    this.longestStreak = 0,
  });

  final String id;
  final String? displayName;
  final ReductionReason reason;

  /// Free text the user typed for [ReductionReason.other], or extra colour
  /// on any reason.
  final String? reasonDetail;

  final CoachTone coachTone;
  final bool onboardingComplete;
  final DateTime? createdAt;
  final int xp;
  final int level;
  final int currentStreak;
  final int longestStreak;

  /// The line shown back to the user when they're drifting over target.
  String get motivationLine =>
      (reasonDetail != null && reasonDetail!.trim().isNotEmpty)
          ? reasonDetail!.trim()
          : reason.label;

  UserProfile copyWith({
    String? id,
    String? displayName,
    ReductionReason? reason,
    String? reasonDetail,
    CoachTone? coachTone,
    bool? onboardingComplete,
    DateTime? createdAt,
    int? xp,
    int? level,
    int? currentStreak,
    int? longestStreak,
  }) {
    return UserProfile(
      id: id ?? this.id,
      displayName: displayName ?? this.displayName,
      reason: reason ?? this.reason,
      reasonDetail: reasonDetail ?? this.reasonDetail,
      coachTone: coachTone ?? this.coachTone,
      onboardingComplete: onboardingComplete ?? this.onboardingComplete,
      createdAt: createdAt ?? this.createdAt,
      xp: xp ?? this.xp,
      level: level ?? this.level,
      currentStreak: currentStreak ?? this.currentStreak,
      longestStreak: longestStreak ?? this.longestStreak,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'displayName': displayName,
        'reason': reason.name,
        'reasonDetail': reasonDetail,
        'coachTone': coachTone.name,
        'onboardingComplete': onboardingComplete,
        'createdAt': createdAt?.toIso8601String(),
        'xp': xp,
        'level': level,
        'currentStreak': currentStreak,
        'longestStreak': longestStreak,
      };

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        id: json['id'] as String,
        displayName: json['displayName'] as String?,
        reason: ReductionReason.values.byName(
          json['reason'] as String? ?? 'time',
        ),
        reasonDetail: json['reasonDetail'] as String?,
        coachTone: CoachTone.values.byName(
          json['coachTone'] as String? ?? 'kind',
        ),
        // A v1 profile has onboardingComplete: true but none of the taper
        // fields, so force it back through the new onboarding.
        onboardingComplete: json['reason'] != null &&
            (json['onboardingComplete'] as bool? ?? false),
        createdAt: json['createdAt'] != null
            ? DateTime.parse(json['createdAt'] as String)
            : null,
        xp: json['xp'] as int? ?? 0,
        level: json['level'] as int? ?? 1,
        currentStreak: json['currentStreak'] as int? ?? 0,
        longestStreak: json['longestStreak'] as int? ?? 0,
      );

  @override
  List<Object?> get props => [id, reason, onboardingComplete, xp, currentStreak];
}
