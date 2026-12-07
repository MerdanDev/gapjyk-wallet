import 'package:equatable/equatable.dart';

/// A marker that the entry with [uuid] was deleted at [deletedAt].
///
/// Kept after the entry is gone so a deletion survives a merge: a backup
/// copy of the entry last edited before [deletedAt] stays deleted, and a
/// backup's own markers delete local entries not edited since. Markers are
/// never pruned (each is a uuid and a date): pruning would let any older
/// backup bring the entry back.
class EntryDeletion extends Equatable {
  const EntryDeletion({required this.uuid, required this.deletedAt});

  final String uuid;
  final DateTime deletedAt;

  @override
  List<Object?> get props => [uuid, deletedAt];
}
