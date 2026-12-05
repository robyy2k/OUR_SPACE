import 'dart:async';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/models/visibility_scope.dart';
import '../../../../core/services/linux_firebase_auth_client.dart';
import '../../../../core/services/linux_firestore_rest_client.dart';
import '../../../../core/utils/platform_runtime.dart';
import '../models/couple_invitation_model.dart';
import '../models/couple_space_model.dart';
import '../models/user_profile_model.dart';
import 'couple_auth_repository.dart';

/// Implementação de [CoupleAuthRepository] para Linux Desktop usando
/// Firebase Auth REST API + Cloud Firestore REST API (100% plano Spark).
class LinuxRestCoupleAuthRepository implements CoupleAuthRepository {
  LinuxRestCoupleAuthRepository({
    LinuxFirebaseAuthClient? authClient,
    LinuxFirestoreRestClient? firestoreClient,
  })  : _auth = authClient ?? LinuxFirebaseAuthClient.instance,
        _db = firestoreClient ?? LinuxFirestoreRestClient.instance;

  final LinuxFirebaseAuthClient _auth;
  final LinuxFirestoreRestClient _db;

  UserProfileModel? _cachedProfile;
  final StreamController<UserProfileModel?> _profileController =
      StreamController<UserProfileModel?>.broadcast();

  @override
  UserProfileModel? get currentUserProfile => _cachedProfile;

  @override
  bool get isAuthenticated => _auth.currentSession != null;

  @override
  Stream<UserProfileModel?> watchCurrentUserProfile() async* {
    if (_cachedProfile == null && isLinuxDesktopRuntime) {
      final session = await _auth.restoreSession();
      if (session != null) {
        await _loadProfile(session.uid, fallbackEmail: session.email);
      }
    }
    yield _cachedProfile;
    yield* _profileController.stream;
  }

  Future<UserProfileModel?> _loadProfile(
    String uid, {
    String fallbackEmail = '',
    String fallbackName = '',
  }) async {
    final data = await _db.getDocument('users/$uid');
    if (data == null) {
      final now = DateTime.now();
      final created = UserProfileModel(
        uid: uid,
        displayName: fallbackName.isNotEmpty ? fallbackName : 'Parceiro',
        email: fallbackEmail,
        partnerTheme: 'blue',
        coupleId: null,
        createdBy: uid,
        createdAt: now,
        updatedBy: uid,
        updatedAt: now,
      );
      await _db.setDocument('users/$uid', created.toFirestoreCreateMap());
      _cachedProfile = created;
      _profileController.add(created);
      return created;
    }
    final profile = UserProfileModel.fromFirestore(data);
    _cachedProfile = profile;
    _profileController.add(profile);
    return profile;
  }

  @override
  Future<UserProfileModel> signUp({
    required String displayName,
    required String email,
    required String password,
    required String partnerTheme,
  }) async {
    final session = await _auth.signUpWithPassword(
      email: email,
      password: password,
      displayName: displayName,
    );
    final now = DateTime.now();
    final profile = UserProfileModel(
      uid: session.uid,
      displayName: displayName.trim(),
      email: session.email,
      partnerTheme: partnerTheme,
      coupleId: null,
      createdBy: session.uid,
      createdAt: now,
      updatedBy: session.uid,
      updatedAt: now,
    );
    await _db.setDocument('users/${session.uid}', profile.toFirestoreCreateMap());
    _cachedProfile = profile;
    _profileController.add(profile);
    return profile;
  }

  @override
  Future<UserProfileModel> signIn({
    required String email,
    required String password,
  }) async {
    final session = await _auth.signInWithPassword(
      email: email,
      password: password,
    );
    final profile = await _loadProfile(
      session.uid,
      fallbackEmail: session.email,
      fallbackName: session.displayName,
    );
    return profile!;
  }

  @override
  Future<void> sendPasswordResetEmail(String email) =>
      _auth.sendPasswordResetEmail(email);

  @override
  Future<void> signOut() async {
    await _auth.signOut();
    _cachedProfile = null;
    _profileController.add(null);
  }

  @override
  Future<UserProfileModel> updateProfile({
    required String displayName,
    required String partnerTheme,
  }) async {
    final current = _cachedProfile;
    if (current == null) throw StateError('Usuário não autenticado.');
    final now = DateTime.now();
    final updated = UserProfileModel(
      uid: current.uid,
      displayName: displayName.trim(),
      email: current.email,
      partnerTheme: partnerTheme,
      coupleId: current.coupleId,
      createdBy: current.createdBy,
      createdAt: current.createdAt,
      updatedBy: current.uid,
      updatedAt: now,
    );
    await _db.setDocument(
      'users/${current.uid}',
      updated.toFirestoreCreateMap(),
      updateMaskFields: const ['displayName', 'partnerTheme', 'updatedBy', 'updatedAt'],
    );
    _cachedProfile = updated;
    _profileController.add(updated);
    return updated;
  }

  @override
  Future<UserProfileModel> updateAvatarBase64(String? avatarBase64) async {
    final current = _cachedProfile;
    if (current == null) throw StateError('Usuário não autenticado.');
    final now = DateTime.now();
    final normalized =
        (avatarBase64 != null && avatarBase64.trim().isNotEmpty)
            ? avatarBase64.trim()
            : null;
    final updated = UserProfileModel(
      uid: current.uid,
      displayName: current.displayName,
      email: current.email,
      photoUrl: current.photoUrl,
      avatarBase64: normalized,
      partnerTheme: current.partnerTheme,
      coupleId: current.coupleId,
      birthDateIso: current.birthDateIso,
      createdBy: current.createdBy,
      createdAt: current.createdAt,
      updatedBy: current.uid,
      updatedAt: now,
    );
    await _db.setDocument(
      'users/${current.uid}',
      {
        'avatarBase64': normalized,
        'updatedBy': current.uid,
        'updatedAt': now,
      },
      updateMaskFields: const ['avatarBase64', 'updatedBy', 'updatedAt'],
    );
    if (current.coupleId != null) {
      try {
        await _db.setDocument(
          'couples/${current.coupleId!}/members/${current.uid}',
          {'avatarBase64': normalized},
          updateMaskFields: const ['avatarBase64'],
        );
      } catch (_) {}
    }
    _cachedProfile = updated;
    _profileController.add(updated);
    return updated;
  }

  @override
  Future<UserProfileModel> updateCharacterConfig(
    Map<String, dynamic> characterConfig,
  ) async {
    final current = _cachedProfile;
    if (current == null) throw StateError('Usuário não autenticado.');
    final now = DateTime.now();
    final updated = UserProfileModel(
      uid: current.uid,
      displayName: current.displayName,
      email: current.email,
      photoUrl: current.photoUrl,
      avatarBase64: current.avatarBase64,
      characterConfig: Map<String, dynamic>.from(characterConfig),
      partnerTheme: current.partnerTheme,
      coupleId: current.coupleId,
      birthDateIso: current.birthDateIso,
      createdBy: current.createdBy,
      createdAt: current.createdAt,
      updatedBy: current.uid,
      updatedAt: now,
    );
    await _db.setDocument(
      'users/${current.uid}',
      {
        'characterConfig': characterConfig,
        'updatedBy': current.uid,
        'updatedAt': now,
      },
      updateMaskFields: const ['characterConfig', 'updatedBy', 'updatedAt'],
    );
    if (current.coupleId != null) {
      try {
        await _db.setDocument(
          'couples/${current.coupleId!}/members/${current.uid}',
          {'characterConfig': characterConfig},
          updateMaskFields: const ['characterConfig'],
        );
      } catch (_) {}
    }
    _cachedProfile = updated;
    _profileController.add(updated);
    return updated;
  }

  @override
  Future<CoupleSpaceModel> createCoupleSpace({
    required String spaceName,
    String? nextJointDayOff,
  }) async {
    final profile = _cachedProfile;
    if (profile == null) throw StateError('Usuário não autenticado.');
    final now = DateTime.now();
    final coupleId = 'couple_${profile.uid.substring(0, 6)}_${now.millisecondsSinceEpoch}';
    final space = CoupleSpaceModel(
      coupleId: coupleId,
      name: spaceName.trim(),
      ownerUid: profile.uid,
      memberUids: [profile.uid],
      status: 'active',
      createdBy: profile.uid,
      createdAt: now,
      updatedBy: profile.uid,
      updatedAt: now,
      nextJointDayOff: nextJointDayOff,
    );
    await _db.setDocument('couples/$coupleId', space.toFirestoreCreateMap());
    final member = CoupleMemberModel(
      userId: profile.uid,
      coupleId: coupleId,
      displayName: profile.displayName,
      partnerTheme: profile.partnerTheme,
      role: 'owner',
      createdBy: profile.uid,
      createdAt: now,
      updatedBy: profile.uid,
      updatedAt: now,
    );
    await _db.setDocument('couples/$coupleId/members/${profile.uid}', member.toFirestoreCreateMap());
    final updatedProfile = UserProfileModel(
      uid: profile.uid,
      displayName: profile.displayName,
      email: profile.email,
      partnerTheme: profile.partnerTheme,
      coupleId: coupleId,
      createdBy: profile.createdBy,
      createdAt: profile.createdAt,
      updatedBy: profile.uid,
      updatedAt: now,
    );
    await _db.setDocument(
      'users/${profile.uid}',
      {'coupleId': coupleId, 'updatedBy': profile.uid, 'updatedAt': now},
      updateMaskFields: const ['coupleId', 'updatedBy', 'updatedAt'],
    );
    _cachedProfile = updatedProfile;
    _profileController.add(updatedProfile);
    return space;
  }

  @override
  Future<CoupleInvitationModel> generateInviteCode({
    String? targetEmail,
    Duration validity = const Duration(hours: 48),
  }) async {
    final profile = _cachedProfile;
    if (profile == null || profile.coupleId == null) {
      throw StateError('Espaço do casal não encontrado.');
    }
    final code = CoupleAuthRepository.generateSecureInviteToken();
    final now = DateTime.now();
    final invite = CoupleInvitationModel(
      code: code,
      coupleId: profile.coupleId!,
      coupleName: 'Nosso Espaço',
      creatorName: profile.displayName,
      targetEmail: targetEmail,
      status: 'pending',
      createdBy: profile.uid,
      createdAt: now,
      updatedBy: profile.uid,
      updatedAt: now,
      expiresAt: now.add(validity),
    );
    await _db.setDocument('invitations/$code', invite.toFirestoreCreateMap());
    return invite;
  }

  @override
  Future<void> revokeInviteCode(String inviteCode) async {
    await _db.setDocument(
      'invitations/$inviteCode',
      {'status': 'revoked'},
      updateMaskFields: const ['status'],
    );
  }

  @override
  Future<CoupleSpaceModel> joinCoupleWithInvite({
    required String inviteCode,
  }) async {
    final profile = _cachedProfile;
    if (profile == null) throw StateError('Usuário não autenticado.');
    final code = inviteCode.trim().toUpperCase();
    final invData = await _db.getDocument('invitations/$code');
    if (invData == null) throw StateError('Convite não encontrado.');
    final invite = CoupleInvitationModel.fromFirestore(invData);
    if (invite.status != 'pending' || invite.expiresAt.isBefore(DateTime.now())) {
      throw StateError('Convite expirado ou já utilizado.');
    }

    final coupleData = await _db.getDocument('couples/${invite.coupleId}');
    if (coupleData == null) throw StateError('Espaço do casal não encontrado.');
    final space = CoupleSpaceModel.fromFirestore(coupleData);
    final now = DateTime.now();
    final nextMembers = <String>{...space.memberUids, profile.uid}.toList();

    await _db.setDocument(
      'couples/${space.coupleId}',
      {'memberUids': nextMembers, 'updatedBy': profile.uid, 'updatedAt': now},
      updateMaskFields: const ['memberUids', 'updatedBy', 'updatedAt'],
    );
    final member = CoupleMemberModel(
      userId: profile.uid,
      coupleId: space.coupleId,
      displayName: profile.displayName,
      partnerTheme: profile.partnerTheme,
      role: 'partner',
      createdBy: profile.uid,
      createdAt: now,
      updatedBy: profile.uid,
      updatedAt: now,
    );
    await _db.setDocument('couples/${space.coupleId}/members/${profile.uid}', member.toFirestoreCreateMap());
    await _db.setDocument(
      'invitations/$code',
      {'status': 'accepted', 'acceptedByUid': profile.uid},
      updateMaskFields: const ['status', 'acceptedByUid'],
    );
    final updatedProfile = UserProfileModel(
      uid: profile.uid,
      displayName: profile.displayName,
      email: profile.email,
      partnerTheme: profile.partnerTheme,
      coupleId: space.coupleId,
      createdBy: profile.createdBy,
      createdAt: profile.createdAt,
      updatedBy: profile.uid,
      updatedAt: now,
    );
    await _db.setDocument(
      'users/${profile.uid}',
      {'coupleId': space.coupleId, 'updatedBy': profile.uid, 'updatedAt': now},
      updateMaskFields: const ['coupleId', 'updatedBy', 'updatedAt'],
    );
    _cachedProfile = updatedProfile;
    _profileController.add(updatedProfile);
    return space.copyWith(memberUids: nextMembers);
  }

  @override
  Stream<CoupleSpaceModel?> watchCoupleSpace(String coupleId) {
    late final StreamController<CoupleSpaceModel?> controller;
    Timer? timer;
    Future<void> fetch() async {
      if (controller.isClosed) return;
      try {
        final data = await _db.getDocument('couples/$coupleId');
        if (!controller.isClosed) {
          controller.add(
            data == null ? null : CoupleSpaceModel.fromFirestore(data),
          );
        }
      } catch (_) {}
    }

    controller = StreamController<CoupleSpaceModel?>.broadcast(
      onListen: () {
        fetch();
        if (isLinuxDesktopRuntime) {
          timer = Timer.periodic(const Duration(seconds: 4), (_) => fetch());
        }
      },
      onCancel: () {
        timer?.cancel();
      },
    );
    return controller.stream;
  }

  @override
  Stream<UserProfileModel?> watchUserProfileById(String uid) async* {
    if (uid.trim().isEmpty) {
      yield null;
      return;
    }
    Future<UserProfileModel?> fetch() async {
      try {
        final data = await _db.getDocument('users/$uid');
        return data == null ? null : UserProfileModel.fromFirestore(data);
      } catch (_) {
        return null;
      }
    }

    yield await fetch();
    await for (final _ in Stream<void>.periodic(const Duration(seconds: 8))) {
      yield await fetch();
    }
  }

  @override
  Stream<List<CoupleMemberModel>> watchCoupleMembers(String coupleId) =>
      _db.watchCollection('couples/$coupleId/members').map(
            (docs) => docs.map(CoupleMemberModel.fromFirestore).toList(),
          );

  @override
  Stream<CoupleInvitationModel?> watchInvitation(String inviteCode) async* {
    final data = await _db.getDocument('invitations/$inviteCode');
    yield data == null ? null : CoupleInvitationModel.fromFirestore(data);
  }

  @override
  Stream<List<FinanceEntryItem>> watchTransactions(String coupleId, String currentUid) =>
      Stream.value(const <FinanceEntryItem>[]);

  @override
  Stream<List<GoalItem>> watchGoals(String coupleId, String currentUid) =>
      Stream.value(const <GoalItem>[]);

  @override
  Stream<List<PlanningEventItem>> watchCalendarEvents(String coupleId, String currentUid) =>
      Stream.value(const <PlanningEventItem>[]);

  @override
  Stream<List<ActivityLogItem>> watchActivityLogs(String coupleId, String currentUid) =>
      Stream.value(const <ActivityLogItem>[]);

  @override
  Future<void> addTransaction({
    required String coupleId,
    required String title,
    required String category,
    required double amount,
    required bool isIncome,
    required VisibilityScope visibility,
  }) async {
    final uid = _auth.currentUid ?? '';
    final id = 'tx_${DateTime.now().millisecondsSinceEpoch}';
    final now = DateTime.now();
    await _db.setDocument('couples/$coupleId/transactions/$id', {
      'id': id,
      'coupleId': coupleId,
      'ownerUid': uid,
      'title': title,
      'category': category,
      'amount': amount,
      'isIncome': isIncome,
      'visibility': visibility.firestoreValue,
      'createdBy': uid,
      'createdAt': now,
      'updatedBy': uid,
      'updatedAt': now,
    });
  }

  @override
  Future<void> addGoal({
    required String coupleId,
    required String title,
    required String subtitle,
    required double currentAmount,
    required double targetAmount,
    required String deadlineLabel,
    required VisibilityScope visibility,
  }) async {
    final uid = _auth.currentUid ?? '';
    final id = 'goal_${DateTime.now().millisecondsSinceEpoch}';
    final now = DateTime.now();
    await _db.setDocument('couples/$coupleId/goals/$id', {
      'id': id,
      'coupleId': coupleId,
      'ownerUid': uid,
      'title': title,
      'subtitle': subtitle,
      'currentAmount': currentAmount,
      'targetAmount': targetAmount,
      'deadlineLabel': deadlineLabel,
      'visibility': visibility.firestoreValue,
      'createdBy': uid,
      'createdAt': now,
      'updatedBy': uid,
      'updatedAt': now,
    });
  }

  @override
  Future<void> addCalendarEvent({
    required String coupleId,
    required String title,
    required String notes,
    required String eventType,
    required DateTime eventDate,
    required VisibilityScope visibility,
  }) async {
    final uid = _auth.currentUid ?? '';
    final id = 'ev_${DateTime.now().millisecondsSinceEpoch}';
    final now = DateTime.now();
    await _db.setDocument('couples/$coupleId/events/$id', {
      'id': id,
      'coupleId': coupleId,
      'ownerUid': uid,
      'title': title,
      'notes': notes,
      'eventType': eventType,
      'eventDate': eventDate,
      'visibility': visibility.firestoreValue,
      'createdBy': uid,
      'createdAt': now,
      'updatedBy': uid,
      'updatedAt': now,
    });
  }
}
