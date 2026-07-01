import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart';
import 'package:gymkhana/core/database/app_database.dart';
import 'package:gymkhana/core/database/database_provider.dart';
import 'package:gymkhana/core/enums/app_enums.dart';
import 'package:gymkhana/core/services/folder_manager.dart';
import 'package:gymkhana/features/dashboard/providers/dashboard_provider.dart';

// Model to hold a Member and their normalized list of Tag names
class MemberWithTags {
  final Member member;
  final List<Tag> tags;

  MemberWithTags({required this.member, required this.tags});
}

class MembersNotifier extends StateNotifier<AsyncValue<List<MemberWithTags>>> {
  final AppDatabase _db;
  final Ref _ref;

  MembersNotifier(this._db, this._ref) : super(const AsyncValue.loading()) {
    fetchMembers();
  }

  // Load all non-deleted members, along with their tags
  Future<void> fetchMembers({String? query, String? tagFilter}) async {
    state = const AsyncValue.loading();
    try {
      // Base query fetching non-deleted members
      final selectQuery = _db.select(_db.members)
        ..where((t) => t.deletedAt.isNull());

      if (query != null && query.trim().isNotEmpty) {
        final clean = '%${query.trim()}%';
        selectQuery.where((t) => t.fullName.like(clean) | t.phone.like(clean) | t.membershipId.like(clean));
      }

      final membersList = await selectQuery.get();
      final List<MemberWithTags> results = [];

      for (final member in membersList) {
        // Fetch junction tags
        final junctionQuery = _db.select(_db.memberTags)
          ..where((t) => t.memberId.equals(member.id));
        final junctions = await junctionQuery.get();
        
        final List<Tag> tagsList = [];
        for (final j in junctions) {
          final tagQuery = _db.select(_db.tags)
            ..where((t) => t.id.equals(j.tagId));
          final tag = await tagQuery.getSingleOrNull();
          if (tag != null) {
            tagsList.add(tag);
          }
        }

        // Apply tag filter if specified
        if (tagFilter != null && tagFilter.isNotEmpty) {
          if (!tagsList.any((tag) => tag.name == tagFilter)) {
            continue;
          }
        }

        results.add(MemberWithTags(member: member, tags: tagsList));
      }

      state = AsyncValue.data(results);
    } catch (e, stack) {
      state = AsyncValue.error(e, stack);
    }
  }

  // Generate automated unique Membership ID format: GF-YYYY-XXXX
  Future<String> generateUniqueMembershipId() async {
    final now = DateTime.now();
    final year = now.year;

    // Get count of all members registered in this year to compute the next number
    final query = _db.select(_db.members);
    final allCount = (await query.get()).length;

    final nextNumber = allCount + 1;
    final paddedNumber = nextNumber.toString().padLeft(4, '0');
    return 'GF-$year-$paddedNumber';
  }

  // Add a new member
  Future<int> addMember({
    required String fullName,
    required String phone,
    required Gender gender,
    DateTime? dob,
    required String emergencyContact,
    String? address,
    required DateTime joiningDate,
    String? tempPhotoPath,
    String? trainerName,
    String? medicalNotes,
    required List<String> selectedTagNames,
  }) async {
    final membershipId = await generateUniqueMembershipId();
    
    // Save image if present
    String? finalPhotoName;
    if (tempPhotoPath != null && tempPhotoPath.isNotEmpty) {
      finalPhotoName = await FolderManager.instance.saveMemberPhoto(tempPhotoPath, membershipId.replaceAll('-', '_'));
    }

    final newMemberCompanion = MembersCompanion.insert(
      membershipId: membershipId,
      fullName: fullName,
      phone: phone,
      gender: gender,
      dateOfBirth: Value(dob),
      emergencyContact: emergencyContact,
      address: Value(address),
      joiningDate: joiningDate,
      photoName: Value(finalPhotoName),
      trainerName: Value(trainerName),
      medicalNotes: Value(medicalNotes),
    );

    final memberId = await _db.into(_db.members).insert(newMemberCompanion);

    // Map Tags
    for (final tagName in selectedTagNames) {
      // Find or create Tag
      final tagQuery = _db.select(_db.tags)..where((t) => t.name.equals(tagName));
      var tag = await tagQuery.getSingleOrNull();
      if (tag == null) {
        final tagId = await _db.into(_db.tags).insert(TagsCompanion.insert(name: tagName));
        tag = await (_db.select(_db.tags)..where((t) => t.id.equals(tagId))).getSingle();
      }
      
      await _db.into(_db.memberTags).insert(
        MemberTagsCompanion.insert(memberId: memberId, tagId: tag.id),
      );
    }

    // Log Activity
    await _db.into(_db.activityLogs).insert(
      ActivityLogsCompanion.insert(
        action: 'Add Member',
        details: Value('Registered member $fullName ($membershipId)'),
        entityType: const Value('Member'),
        entityId: Value(memberId),
      ),
    );

    // Invalidate Dashboard cache
    _ref.invalidate(dashboardProvider);
    fetchMembers();

    return memberId;
  }

  // Update an existing member
  Future<void> updateMember({
    required int memberId,
    required String fullName,
    required String phone,
    required Gender gender,
    DateTime? dob,
    required String emergencyContact,
    String? address,
    required DateTime joiningDate,
    String? tempPhotoPath,
    String? trainerName,
    String? medicalNotes,
    required List<String> selectedTagNames,
  }) async {
    // Get existing member to check for photo updates
    final existingQuery = _db.select(_db.members)..where((t) => t.id.equals(memberId));
    final existing = await existingQuery.getSingle();

    String? finalPhotoName = existing.photoName;
    if (tempPhotoPath != null && tempPhotoPath.isNotEmpty && tempPhotoPath != existing.photoName) {
      // Clean up old photo first
      await FolderManager.instance.deletePhoto(existing.photoName);
      // Save new photo
      finalPhotoName = await FolderManager.instance.saveMemberPhoto(tempPhotoPath, existing.membershipId.replaceAll('-', '_'));
    }

    final updateCompanion = MembersCompanion(
      fullName: Value(fullName),
      phone: Value(phone),
      gender: Value(gender),
      dateOfBirth: Value(dob),
      emergencyContact: Value(emergencyContact),
      address: Value(address),
      joiningDate: Value(joiningDate),
      photoName: Value(finalPhotoName),
      trainerName: Value(trainerName),
      medicalNotes: Value(medicalNotes),
      updatedAt: Value(DateTime.now()),
    );

    await (_db.update(_db.members)..where((t) => t.id.equals(memberId))).write(updateCompanion);

    // Update tags junction mapping (delete existing and rewrite)
    await (_db.delete(_db.memberTags)..where((t) => t.memberId.equals(memberId))).go();

    for (final tagName in selectedTagNames) {
      final tagQuery = _db.select(_db.tags)..where((t) => t.name.equals(tagName));
      var tag = await tagQuery.getSingleOrNull();
      if (tag == null) {
        final tagId = await _db.into(_db.tags).insert(TagsCompanion.insert(name: tagName));
        tag = await (_db.select(_db.tags)..where((t) => t.id.equals(tagId))).getSingle();
      }

      await _db.into(_db.memberTags).insert(
        MemberTagsCompanion.insert(memberId: memberId, tagId: tag.id),
      );
    }

    // Log Activity
    await _db.into(_db.activityLogs).insert(
      ActivityLogsCompanion.insert(
        action: 'Update Member',
        details: Value('Updated profile of $fullName (${existing.membershipId})'),
        entityType: const Value('Member'),
        entityId: Value(memberId),
      ),
    );

    _ref.invalidate(dashboardProvider);
    fetchMembers();
  }

  // Soft Delete a Member (Moves to Recycle Bin)
  Future<void> softDeleteMember(int memberId) async {
    final existingQuery = _db.select(_db.members)..where((t) => t.id.equals(memberId));
    final existing = await existingQuery.getSingle();

    await (_db.update(_db.members)..where((t) => t.id.equals(memberId))).write(
      MembersCompanion(
        deletedAt: Value(DateTime.now()),
      ),
    );

    // Log Activity
    await _db.into(_db.activityLogs).insert(
      ActivityLogsCompanion.insert(
        action: 'Delete Member',
        details: Value('Moved ${existing.fullName} to Recycle Bin'),
        entityType: const Value('Member'),
        entityId: Value(memberId),
      ),
    );

    _ref.invalidate(dashboardProvider);
    fetchMembers();
  }
}

// Global Provider for Members
final membersProvider = StateNotifierProvider<MembersNotifier, AsyncValue<List<MemberWithTags>>>((ref) {
  final db = ref.watch(databaseProvider);
  return MembersNotifier(db, ref);
});

// Provider to fetch a single member's detailed timeline & history
class MemberDetailModel {
  final Member member;
  final List<Tag> tags;
  final List<Membership> memberships;
  final List<Measurement> measurements;
  final List<AttendanceData> attendance;

  MemberDetailModel({
    required this.member,
    required this.tags,
    required this.memberships,
    required this.measurements,
    required this.attendance,
  });
}

final memberDetailsProvider = FutureProvider.family<MemberDetailModel, int>((ref, memberId) async {
  final db = ref.watch(databaseProvider);

  // 1. Fetch Member
  final member = await (db.select(db.members)..where((t) => t.id.equals(memberId))).getSingle();

  // 2. Fetch Junction Tags
  final junctions = await (db.select(db.memberTags)..where((t) => t.memberId.equals(memberId))).get();
  final List<Tag> tags = [];
  for (final j in junctions) {
    final tag = await (db.select(db.tags)..where((t) => t.id.equals(j.tagId))).getSingleOrNull();
    if (tag != null) tags.add(tag);
  }

  // 3. Fetch Memberships timeline
  final memberships = await (db.select(db.memberships)
    ..where((t) => t.memberId.equals(memberId) & t.deletedAt.isNull())
    ..orderBy([(t) => OrderingTerm(expression: t.startDate, mode: OrderingMode.desc)]))
    .get();

  // 4. Fetch Measurements history
  final measurements = await (db.select(db.measurements)
    ..where((t) => t.memberId.equals(memberId))
    ..orderBy([(t) => OrderingTerm(expression: t.date, mode: OrderingMode.desc)]))
    .get();

  // 5. Fetch Attendance history
  final attendance = await (db.select(db.attendance)
    ..where((t) => t.memberId.equals(memberId))
    ..orderBy([(t) => OrderingTerm(expression: t.checkInTime, mode: OrderingMode.desc)]))
    .get();

  return MemberDetailModel(
    member: member,
    tags: tags,
    memberships: memberships,
    measurements: measurements,
    attendance: attendance,
  );
});
