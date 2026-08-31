import 'package:equatable/equatable.dart';

/// Something to do instead of scrolling. Kept deliberately concrete —
/// "read 10 pages" beats "be more present".
class OfflineActivity extends Equatable {
  const OfflineActivity({
    required this.id,
    required this.title,
    required this.icon,
    required this.minutes,
  });

  final String id;
  final String title;
  final String icon;
  final int minutes;

  static const List<OfflineActivity> suggestions = [
    OfflineActivity(id: 'walk', title: 'Walk without your phone', icon: '🚶', minutes: 20),
    OfflineActivity(id: 'read', title: 'Read 10 pages', icon: '📖', minutes: 25),
    OfflineActivity(id: 'stretch', title: 'Stretch or work out', icon: '🧘', minutes: 20),
    OfflineActivity(id: 'cook', title: 'Cook something real', icon: '🍳', minutes: 40),
    OfflineActivity(id: 'call', title: 'Call someone instead of texting', icon: '📞', minutes: 15),
    OfflineActivity(id: 'tidy', title: 'Tidy one room', icon: '🧹', minutes: 15),
    OfflineActivity(id: 'write', title: 'Write by hand', icon: '✍️', minutes: 15),
    OfflineActivity(id: 'outside', title: 'Sit outside doing nothing', icon: '🌤️', minutes: 10),
    OfflineActivity(id: 'music', title: 'Play an instrument', icon: '🎸', minutes: 30),
    OfflineActivity(id: 'sleep', title: 'Go to bed early', icon: '😴', minutes: 30),
  ];

  @override
  List<Object?> get props => [id];
}

/// A stretch of time the user committed to staying off their phone.
///
/// Unlike a plain pomodoro, this one can be checked: after the fact we ask
/// UsageStatsManager how much screen time actually happened inside the
/// window, so "phone-free" means something.
class PhoneFreeSession extends Equatable {
  const PhoneFreeSession({
    required this.id,
    required this.startedAt,
    this.endedAt,
    this.plannedMinutes = 25,
    this.completed = false,
    this.activityTitle,
    this.minutesOnPhoneDuring,
  });

  final String id;
  final DateTime startedAt;
  final DateTime? endedAt;
  final int plannedMinutes;
  final bool completed;
  final String? activityTitle;

  /// Screen time measured inside the session window. Null when we couldn't
  /// check (no permission, iOS), which is shown as "unverified" rather than
  /// as a pass.
  final int? minutesOnPhoneDuring;

  Duration get elapsed => (endedAt ?? DateTime.now()).difference(startedAt);

  int get actualMinutes => elapsed.inMinutes;

  bool get isVerified => minutesOnPhoneDuring != null;

  /// A minute or two of leakage is a glance at a notification, not a relapse.
  bool get stayedOff => isVerified && minutesOnPhoneDuring! <= 2;

  Map<String, dynamic> toJson() => {
        'id': id,
        'startedAt': startedAt.toIso8601String(),
        'endedAt': endedAt?.toIso8601String(),
        'plannedMinutes': plannedMinutes,
        'completed': completed,
        'activityTitle': activityTitle,
        'minutesOnPhoneDuring': minutesOnPhoneDuring,
      };

  factory PhoneFreeSession.fromJson(Map<String, dynamic> json) =>
      PhoneFreeSession(
        id: json['id'] as String,
        startedAt: DateTime.parse(json['startedAt'] as String),
        endedAt: json['endedAt'] != null
            ? DateTime.parse(json['endedAt'] as String)
            : null,
        plannedMinutes: json['plannedMinutes'] as int? ?? 25,
        completed: json['completed'] as bool? ?? false,
        activityTitle: json['activityTitle'] as String?,
        minutesOnPhoneDuring: json['minutesOnPhoneDuring'] as int?,
      );

  PhoneFreeSession copyWith({
    DateTime? endedAt,
    bool? completed,
    String? activityTitle,
    int? minutesOnPhoneDuring,
  }) {
    return PhoneFreeSession(
      id: id,
      startedAt: startedAt,
      endedAt: endedAt ?? this.endedAt,
      plannedMinutes: plannedMinutes,
      completed: completed ?? this.completed,
      activityTitle: activityTitle ?? this.activityTitle,
      minutesOnPhoneDuring: minutesOnPhoneDuring ?? this.minutesOnPhoneDuring,
    );
  }

  @override
  List<Object?> get props => [id, completed, minutesOnPhoneDuring];
}
