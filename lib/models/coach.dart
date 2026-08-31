import 'package:equatable/equatable.dart';

enum CoachNoteType {
  /// Doing well — reinforce it.
  praise,

  /// Drifting over target — name it without nagging.
  warning,

  /// A concrete observation about where the time went.
  insight,

  /// The weekly target just changed.
  milestone,

  /// Still measuring; nothing to judge yet.
  neutral,
}

/// One short line of coaching shown on the home screen.
class CoachNote extends Equatable {
  const CoachNote({
    required this.message,
    required this.type,
    required this.createdAt,
    this.isAiGenerated = false,
  });

  final String message;
  final CoachNoteType type;
  final DateTime createdAt;
  final bool isAiGenerated;

  @override
  List<Object?> get props => [message, type];
}
