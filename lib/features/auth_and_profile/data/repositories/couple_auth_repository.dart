import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/models/audited_record.dart';
import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/models/visibility_scope.dart';
import '../models/couple_invitation_model.dart';
import '../models/couple_space_model.dart';
import '../models/user_profile_model.dart';

/// Exceção de domínio amigável para operações de autenticação, casal e convites.
class CoupleSpaceException implements Exception {
  const CoupleSpaceException(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => message;
}

/// Contrato do repositório de Autenticação, Perfil, Espaço do Casal, Convites e
/// Sincronização em Tempo Real respeitando os 3 níveis de privacidade.
abstract class CoupleAuthRepository {
  UserProfileModel? get currentUserProfile;
  bool get isAuthenticated;

  Stream<UserProfileModel?> watchCurrentUserProfile();

  Future<UserProfileModel> signUp({
    required String displayName,
    required String email,
    required String password,
    required String partnerTheme,
  });

  Future<UserProfileModel> signIn({
    required String email,
    required String password,
  });

  Future<void> sendPasswordResetEmail(String email);

  Future<void> signOut();

  Future<UserProfileModel> updateProfile({
    required String displayName,
    required String partnerTheme,
  });

  Future<UserProfileModel> updateAvatarBase64(String? avatarBase64);

  Future<UserProfileModel> updateCharacterConfig(
    Map<String, dynamic> characterConfig,
  );

  Future<CoupleSpaceModel> createCoupleSpace({
    required String spaceName,
    String? nextJointDayOff,
  });

  Future<CoupleInvitationModel> generateInviteCode({
    String? targetEmail,
    Duration validity = const Duration(hours: 48),
  });

  Future<void> revokeInviteCode(String inviteCode);

  Future<CoupleSpaceModel> joinCoupleWithInvite({
    required String inviteCode,
  });

  Stream<CoupleSpaceModel?> watchCoupleSpace(String coupleId);
  Stream<List<CoupleMemberModel>> watchCoupleMembers(String coupleId);
  Stream<UserProfileModel?> watchUserProfileById(String uid) =>
      Stream.value(null);
  Stream<CoupleInvitationModel?> watchInvitation(String inviteCode);

  Stream<List<FinanceEntryItem>> watchTransactions(
    String coupleId,
    String currentUid,
  );

  Stream<List<GoalItem>> watchGoals(
    String coupleId,
    String currentUid,
  );

  Stream<List<PlanningEventItem>> watchCalendarEvents(
    String coupleId,
    String currentUid,
  );

  Stream<List<ActivityLogItem>> watchActivityLogs(
    String coupleId,
    String currentUid,
  );

  Future<void> addTransaction({
    required String coupleId,
    required String title,
    required String category,
    required double amount,
    required bool isIncome,
    required VisibilityScope visibility,
  });

  Future<void> addGoal({
    required String coupleId,
    required String title,
    required String subtitle,
    required double currentAmount,
    required double targetAmount,
    required String deadlineLabel,
    required VisibilityScope visibility,
  });

  Future<void> addCalendarEvent({
    required String coupleId,
    required String title,
    required String notes,
    required String eventType,
    required DateTime eventDate,
    required VisibilityScope visibility,
  });

  /// Gera um código de convite criptograficamente aleatório (`OS-XXXX-XXXX`).
  static String generateSecureInviteToken() {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random.secure();
    String block(int length) => List.generate(
          length,
          (_) => alphabet[random.nextInt(alphabet.length)],
        ).join();
    return 'OS-${block(4)}-${block(4)}';
  }
}

/// Implementação real conectada ao Firebase Authentication e Cloud Firestore
/// do projeto `our-space-20d65`, obedecendo integralmente `firebase/firestore.rules`.
class FirebaseCoupleAuthRepository implements CoupleAuthRepository {
  FirebaseCoupleAuthRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  UserProfileModel? _cachedProfile;

  @override
  UserProfileModel? get currentUserProfile => _cachedProfile;

  @override
  bool get isAuthenticated => _auth.currentUser != null;

  @override
  Stream<UserProfileModel?> watchCurrentUserProfile() {
    return _auth.authStateChanges().asyncExpand((user) {
      if (user == null) {
        _cachedProfile = null;
        return Stream<UserProfileModel?>.value(null);
      }
      return _firestore
          .collection('users')
          .doc(user.uid)
          .snapshots()
          .map((snap) {
        if (!snap.exists || snap.data() == null) {
          return _cachedProfile;
        }
        final profile = UserProfileModel.fromFirestore(snap.data()!);
        _cachedProfile = profile;
        return profile;
      });
    });
  }

  @override
  Future<UserProfileModel> signUp({
    required String displayName,
    required String email,
    required String password,
    required String partnerTheme,
  }) async {
    final trimmedName = displayName.trim();
    final trimmedEmail = email.trim().toLowerCase();
    if (trimmedName.length < 2) {
      throw const CoupleSpaceException(
        'Informe um nome com pelo menos 2 caracteres.',
      );
    }
    if (partnerTheme != 'blue' && partnerTheme != 'pink') {
      throw const CoupleSpaceException('Escolha o Perfil Azul ou Perfil Rosa.');
    }

    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: trimmedEmail,
        password: password,
      );
      final user = credential.user;
      if (user == null) {
        throw const CoupleSpaceException(
          'Não foi possível concluir o cadastro no Firebase Auth.',
        );
      }

      await user.updateDisplayName(trimmedName);

      final now = DateTime.now();
      final profile = UserProfileModel(
        uid: user.uid,
        displayName: trimmedName,
        email: trimmedEmail,
        photoUrl: null,
        coupleId: null,
        partnerTheme: partnerTheme,
        createdBy: user.uid,
        createdAt: now,
        updatedBy: user.uid,
        updatedAt: now,
      );

      await _firestore
          .collection('users')
          .doc(user.uid)
          .set(profile.toFirestoreCreateMap());

      _cachedProfile = profile;
      return profile;
    } on FirebaseAuthException catch (e) {
      throw CoupleSpaceException(_mapAuthError(e), code: e.code);
    } on FirebaseException catch (e) {
      throw CoupleSpaceException(_mapFirestoreError(e), code: e.code);
    }
  }

  @override
  Future<UserProfileModel> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim().toLowerCase(),
        password: password,
      );
      final user = credential.user;
      if (user == null) {
        throw const CoupleSpaceException('Sessão inválida ao realizar login.');
      }

      final doc = await _firestore.collection('users').doc(user.uid).get();
      if (doc.exists && doc.data() != null) {
        final profile = UserProfileModel.fromFirestore(doc.data()!);
        _cachedProfile = profile;
        return profile;
      }

      // Caso o usuário exista no Auth mas ainda não tenha documento em /users/{uid}
      final now = DateTime.now();
      final fallbackProfile = UserProfileModel(
        uid: user.uid,
        displayName: (user.displayName?.trim().isNotEmpty ?? false)
            ? user.displayName!.trim()
            : 'Integrante',
        email: user.email ?? email.trim().toLowerCase(),
        photoUrl: null,
        coupleId: null,
        partnerTheme: 'blue',
        createdBy: user.uid,
        createdAt: now,
        updatedBy: user.uid,
        updatedAt: now,
      );
      await _firestore
          .collection('users')
          .doc(user.uid)
          .set(fallbackProfile.toFirestoreCreateMap());
      _cachedProfile = fallbackProfile;
      return fallbackProfile;
    } on FirebaseAuthException catch (e) {
      throw CoupleSpaceException(_mapAuthError(e), code: e.code);
    } on FirebaseException catch (e) {
      throw CoupleSpaceException(_mapFirestoreError(e), code: e.code);
    }
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    final trimmed = email.trim().toLowerCase();
    if (trimmed.isEmpty || !trimmed.contains('@')) {
      throw const CoupleSpaceException(
        'Informe um e-mail válido para recuperar a senha.',
      );
    }
    try {
      await _auth.sendPasswordResetEmail(email: trimmed);
    } on FirebaseAuthException catch (e) {
      throw CoupleSpaceException(_mapAuthError(e), code: e.code);
    }
  }

  @override
  Future<void> signOut() async {
    _cachedProfile = null;
    await _auth.signOut();
  }

  @override
  Future<UserProfileModel> updateProfile({
    required String displayName,
    required String partnerTheme,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const CoupleSpaceException('Usuário não autenticado.');
    }
    final trimmedName = displayName.trim();
    if (trimmedName.length < 2) {
      throw const CoupleSpaceException(
        'O nome deve ter pelo menos 2 caracteres.',
      );
    }
    try {
      final now = DateTime.now();
      final nowTs = Timestamp.fromDate(now);
      await _firestore.collection('users').doc(user.uid).update({
        'displayName': trimmedName,
        'partnerTheme': partnerTheme,
        'updatedBy': user.uid,
        'updatedAt': nowTs,
      });

      final snap = await _firestore.collection('users').doc(user.uid).get();
      final updated = UserProfileModel.fromFirestore(snap.data()!);
      _cachedProfile = updated;

      if (updated.coupleId != null) {
        final memberDocId = '${updated.coupleId}_${user.uid}';
        await _firestore.collection('couple_members').doc(memberDocId).update({
          'displayName': trimmedName,
          'partnerTheme': partnerTheme,
          'updatedBy': user.uid,
          'updatedAt': nowTs,
        });
      }
      return updated;
    } on FirebaseException catch (e) {
      throw CoupleSpaceException(_mapFirestoreError(e), code: e.code);
    }
  }

  @override
  Future<UserProfileModel> updateAvatarBase64(String? avatarBase64) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const CoupleSpaceException('Usuário não autenticado.');
    }
    final normalized =
        (avatarBase64 != null && avatarBase64.trim().isNotEmpty)
            ? avatarBase64.trim()
            : null;
    try {
      final nowTs = Timestamp.fromDate(DateTime.now());
      await _firestore.collection('users').doc(user.uid).update({
        'avatarBase64': normalized,
        'updatedBy': user.uid,
        'updatedAt': nowTs,
      });

      final snap = await _firestore.collection('users').doc(user.uid).get();
      final updated = UserProfileModel.fromFirestore(snap.data()!);
      _cachedProfile = updated;

      if (updated.coupleId != null) {
        try {
          await _firestore
              .collection('couples')
              .doc(updated.coupleId!)
              .collection('members')
              .doc(user.uid)
              .update({'avatarBase64': normalized});
        } catch (_) {}
      }
      return updated;
    } on FirebaseException catch (e) {
      throw CoupleSpaceException(_mapFirestoreError(e), code: e.code);
    }
  }

  @override
  Future<UserProfileModel> updateCharacterConfig(
    Map<String, dynamic> characterConfig,
  ) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const CoupleSpaceException('Usuário não autenticado.');
    }
    try {
      final nowTs = Timestamp.fromDate(DateTime.now());
      await _firestore.collection('users').doc(user.uid).update({
        'characterConfig': characterConfig,
        'updatedBy': user.uid,
        'updatedAt': nowTs,
      });

      final snap = await _firestore.collection('users').doc(user.uid).get();
      final updated = UserProfileModel.fromFirestore(snap.data()!);
      _cachedProfile = updated;

      if (updated.coupleId != null) {
        try {
          await _firestore
              .collection('couples')
              .doc(updated.coupleId!)
              .collection('members')
              .doc(user.uid)
              .update({'characterConfig': characterConfig});
        } catch (_) {}
      }
      return updated;
    } on FirebaseException catch (e) {
      throw CoupleSpaceException(_mapFirestoreError(e), code: e.code);
    }
  }

  @override
  Future<CoupleSpaceModel> createCoupleSpace({
    required String spaceName,
    String? nextJointDayOff,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const CoupleSpaceException('Faça login para criar o espaço do casal.');
    }
    final trimmedSpaceName = spaceName.trim();
    if (trimmedSpaceName.length < 2) {
      throw const CoupleSpaceException(
        'O nome do espaço deve ter pelo menos 2 caracteres.',
      );
    }

    try {
      final userDocRef = _firestore.collection('users').doc(user.uid);
      final userSnap = await userDocRef.get();
      if (!userSnap.exists || userSnap.data() == null) {
        throw const CoupleSpaceException('Perfil de usuário não encontrado.');
      }
      final currentProfile = UserProfileModel.fromFirestore(userSnap.data()!);
      if (currentProfile.coupleId != null) {
        throw const CoupleSpaceException(
          'Sua conta já está vinculada a um espaço do casal.',
        );
      }

      final coupleRef = _firestore.collection('couples').doc();
      final coupleId = coupleRef.id;
      final now = DateTime.now();
      final nowTs = Timestamp.fromDate(now);

      final coupleSpace = CoupleSpaceModel(
        coupleId: coupleId,
        name: trimmedSpaceName,
        ownerUid: user.uid,
        partnerUid: null,
        memberUids: [user.uid],
        activeInviteCode: null,
        status: 'waiting_partner',
        nextJointDayOff: nextJointDayOff,
        createdBy: user.uid,
        createdAt: now,
        updatedBy: user.uid,
        updatedAt: now,
      );

      final memberDocRef =
          _firestore.collection('couple_members').doc('${coupleId}_${user.uid}');
      final memberModel = CoupleMemberModel(
        coupleId: coupleId,
        userId: user.uid,
        role: 'creator',
        displayName: currentProfile.displayName,
        partnerTheme: currentProfile.partnerTheme,
        createdBy: user.uid,
        createdAt: now,
        updatedBy: user.uid,
        updatedAt: now,
      );

      final logRef = _firestore.collection('activity_logs').doc();

      // Operação atômica validada por getAfter() nas regras do Firestore
      final batch = _firestore.batch();
      batch.set(coupleRef, coupleSpace.toFirestoreCreateMap());
      batch.set(memberDocRef, memberModel.toFirestoreCreateMap());
      batch.update(userDocRef, {
        'coupleId': coupleId,
        'updatedBy': user.uid,
        'updatedAt': nowTs,
      });
      batch.set(logRef, {
        'id': logRef.id,
        'coupleId': coupleId,
        'ownerUid': user.uid,
        'actionTitle':
            '${currentProfile.displayName} criou o espaço "$trimmedSpaceName"',
        'moduleName': 'Espaço do Casal',
        'visibility': VisibilityScope.shared.firestoreValue,
        'createdBy': user.uid,
        'createdAt': nowTs,
        'updatedBy': user.uid,
        'updatedAt': nowTs,
      });

      await batch.commit();

      _cachedProfile = UserProfileModel(
        uid: currentProfile.uid,
        displayName: currentProfile.displayName,
        email: currentProfile.email,
        photoUrl: currentProfile.photoUrl,
        coupleId: coupleId,
        partnerTheme: currentProfile.partnerTheme,
        createdBy: currentProfile.createdBy,
        createdAt: currentProfile.createdAt,
        updatedBy: user.uid,
        updatedAt: now,
      );

      return coupleSpace;
    } on FirebaseException catch (e) {
      throw CoupleSpaceException(_mapFirestoreError(e), code: e.code);
    }
  }

  @override
  Future<CoupleInvitationModel> generateInviteCode({
    String? targetEmail,
    Duration validity = const Duration(hours: 48),
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const CoupleSpaceException('Usuário não autenticado.');
    }

    try {
      final userSnap =
          await _firestore.collection('users').doc(user.uid).get();
      final profile = UserProfileModel.fromFirestore(userSnap.data()!);
      final coupleId = profile.coupleId;
      if (coupleId == null) {
        throw const CoupleSpaceException(
          'Crie primeiro o espaço do casal antes de gerar um convite.',
        );
      }

      final coupleRef = _firestore.collection('couples').doc(coupleId);
      final coupleSnap = await coupleRef.get();
      if (!coupleSnap.exists || coupleSnap.data() == null) {
        throw const CoupleSpaceException('Espaço do casal não encontrado.');
      }
      final couple = CoupleSpaceModel.fromFirestore(coupleSnap.data()!);
      if (couple.memberUids.length >= 2) {
        throw const CoupleSpaceException(
          'O espaço do casal já atingiu o limite máximo de 2 integrantes.',
        );
      }
      if (couple.ownerUid != user.uid) {
        throw const CoupleSpaceException(
          'Apenas o criador do espaço pode gerar códigos de convite.',
        );
      }

      final code = CoupleAuthRepository.generateSecureInviteToken();
      final now = DateTime.now();
      final nowTs = Timestamp.fromDate(now);
      final expiresAt = now.add(validity);
      final normalizedTarget = (targetEmail?.trim().isNotEmpty ?? false)
          ? targetEmail!.trim().toLowerCase()
          : null;

      final invitation = CoupleInvitationModel(
        code: code,
        coupleId: coupleId,
        coupleName: couple.name,
        creatorName: profile.displayName,
        targetEmail: normalizedTarget,
        status: 'pending',
        usedBy: null,
        usedAt: null,
        expiresAt: expiresAt,
        createdBy: user.uid,
        createdAt: now,
        updatedBy: user.uid,
        updatedAt: now,
      );

      final inviteRef = _firestore.collection('invitations').doc(code);
      final logRef = _firestore.collection('activity_logs').doc();

      final batch = _firestore.batch();
      if (couple.activeInviteCode != null &&
          couple.activeInviteCode!.isNotEmpty) {
        final oldRef =
            _firestore.collection('invitations').doc(couple.activeInviteCode);
        batch.update(oldRef, {
          'status': 'revoked',
          'usedBy': null,
          'usedAt': null,
          'updatedBy': user.uid,
          'updatedAt': nowTs,
        });
      }
      batch.set(inviteRef, invitation.toFirestoreCreateMap());
      batch.update(coupleRef, {
        'activeInviteCode': code,
        'updatedBy': user.uid,
        'updatedAt': nowTs,
      });
      batch.set(logRef, {
        'id': logRef.id,
        'coupleId': coupleId,
        'ownerUid': user.uid,
        'actionTitle': '${profile.displayName} gerou um código de convite seguro',
        'moduleName': 'Convites',
        'visibility': VisibilityScope.shared.firestoreValue,
        'createdBy': user.uid,
        'createdAt': nowTs,
        'updatedBy': user.uid,
        'updatedAt': nowTs,
      });

      await batch.commit();
      return invitation;
    } on FirebaseException catch (e) {
      throw CoupleSpaceException(_mapFirestoreError(e), code: e.code);
    }
  }

  @override
  Future<void> revokeInviteCode(String inviteCode) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const CoupleSpaceException('Usuário não autenticado.');
    }
    try {
      final inviteRef = _firestore.collection('invitations').doc(inviteCode);
      final inviteSnap = await inviteRef.get();
      if (!inviteSnap.exists || inviteSnap.data() == null) {
        throw const CoupleSpaceException('Convite não encontrado.');
      }
      final invite = CoupleInvitationModel.fromFirestore(inviteSnap.data()!);
      final coupleRef = _firestore.collection('couples').doc(invite.coupleId);
      final nowTs = Timestamp.fromDate(DateTime.now());

      final batch = _firestore.batch();
      batch.update(inviteRef, {
        'status': 'revoked',
        'usedBy': null,
        'usedAt': null,
        'updatedBy': user.uid,
        'updatedAt': nowTs,
      });
      batch.update(coupleRef, {
        'activeInviteCode': null,
        'updatedBy': user.uid,
        'updatedAt': nowTs,
      });
      await batch.commit();
    } on FirebaseException catch (e) {
      throw CoupleSpaceException(_mapFirestoreError(e), code: e.code);
    }
  }

  @override
  Future<CoupleSpaceModel> joinCoupleWithInvite({
    required String inviteCode,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const CoupleSpaceException('Faça login para aceitar um convite.');
    }

    final normalizedCode = inviteCode.trim().toUpperCase();
    if (normalizedCode.length < 10) {
      throw const CoupleSpaceException(
        'Informe um código de convite válido (ex.: OS-ABCD-1234).',
      );
    }

    try {
      final userRef = _firestore.collection('users').doc(user.uid);
      final userSnap = await userRef.get();
      if (!userSnap.exists || userSnap.data() == null) {
        throw const CoupleSpaceException('Perfil de usuário não encontrado.');
      }
      final profile = UserProfileModel.fromFirestore(userSnap.data()!);
      if (profile.coupleId != null) {
        throw const CoupleSpaceException(
          'Sua conta já pertence a um espaço do casal.',
        );
      }

      // Leitura individual do convite pelo código exato (permitida por allow get)
      final inviteRef =
          _firestore.collection('invitations').doc(normalizedCode);
      final inviteSnap = await inviteRef.get();
      if (!inviteSnap.exists || inviteSnap.data() == null) {
        throw const CoupleSpaceException(
          'Convite inválido, expirado ou já utilizado.',
        );
      }

      final invite = CoupleInvitationModel.fromFirestore(inviteSnap.data()!);
      if (invite.createdBy == user.uid) {
        throw const CoupleSpaceException(
          'Você não pode usar o seu próprio convite.',
        );
      }
      if (!invite.isPendingAndValid) {
        throw const CoupleSpaceException(
          'Este convite já foi utilizado, revogado ou expirou.',
        );
      }
      if (invite.targetEmail != null &&
          invite.targetEmail!.toLowerCase() != profile.email.toLowerCase()) {
        throw const CoupleSpaceException(
          'Este convite foi emitido exclusivamente para outro e-mail.',
        );
      }

      final coupleId = invite.coupleId;
      final coupleRef = _firestore.collection('couples').doc(coupleId);
      final memberRef = _firestore
          .collection('couple_members')
          .doc('${coupleId}_${user.uid}');
      final logRef = _firestore.collection('activity_logs').doc();

      final now = DateTime.now();
      final nowTs = Timestamp.fromDate(now);

      final memberModel = CoupleMemberModel(
        coupleId: coupleId,
        userId: user.uid,
        role: 'partner',
        displayName: profile.displayName,
        partnerTheme: profile.partnerTheme,
        createdBy: user.uid,
        createdAt: now,
        updatedBy: user.uid,
        updatedAt: now,
      );

      // Lote atômico validado pelas regras de segurança do Firestore:
      // 1. Atualiza /invitations/{code} -> accepted
      // 2. Atualiza /couples/{coupleId} -> memberUids: [ownerUid, user.uid], status: complete
      // 3. Cria /couple_members/{coupleId}_{user.uid} -> role: partner
      // 4. Atualiza /users/{user.uid} -> coupleId
      // 5. Registra em /activity_logs
      final batch = _firestore.batch();
      batch.update(inviteRef, {
        'status': 'accepted',
        'usedBy': user.uid,
        'usedAt': nowTs,
        'updatedBy': user.uid,
        'updatedAt': nowTs,
      });
      batch.update(coupleRef, {
        'partnerUid': user.uid,
        'memberUids': [invite.createdBy, user.uid],
        'activeInviteCode': null,
        'status': 'complete',
        'updatedBy': user.uid,
        'updatedAt': nowTs,
      });
      batch.set(memberRef, memberModel.toFirestoreCreateMap());
      batch.update(userRef, {
        'coupleId': coupleId,
        'updatedBy': user.uid,
        'updatedAt': nowTs,
      });
      batch.set(logRef, {
        'id': logRef.id,
        'coupleId': coupleId,
        'ownerUid': user.uid,
        'actionTitle':
            '${profile.displayName} entrou no espaço "${invite.coupleName}"',
        'moduleName': 'Espaço do Casal',
        'visibility': VisibilityScope.shared.firestoreValue,
        'createdBy': user.uid,
        'createdAt': nowTs,
        'updatedBy': user.uid,
        'updatedAt': nowTs,
      });

      await batch.commit();

      _cachedProfile = UserProfileModel(
        uid: profile.uid,
        displayName: profile.displayName,
        email: profile.email,
        photoUrl: profile.photoUrl,
        coupleId: coupleId,
        partnerTheme: profile.partnerTheme,
        createdBy: profile.createdBy,
        createdAt: profile.createdAt,
        updatedBy: user.uid,
        updatedAt: now,
      );

      final updatedCoupleSnap = await coupleRef.get();
      return CoupleSpaceModel.fromFirestore(updatedCoupleSnap.data()!);
    } on FirebaseException catch (e) {
      throw CoupleSpaceException(_mapFirestoreError(e), code: e.code);
    }
  }

  @override
  Stream<CoupleSpaceModel?> watchCoupleSpace(String coupleId) {
    return _firestore
        .collection('couples')
        .doc(coupleId)
        .snapshots()
        .map((snap) {
      if (!snap.exists || snap.data() == null) return null;
      return CoupleSpaceModel.fromFirestore(snap.data()!);
    });
  }

  @override
  Stream<UserProfileModel?> watchUserProfileById(String uid) {
    if (uid.trim().isEmpty) return Stream.value(null);
    return _firestore.collection('users').doc(uid).snapshots().map((snap) {
      final data = snap.data();
      if (!snap.exists || data == null) return null;
      return UserProfileModel.fromFirestore(data);
    });
  }

  @override
  Stream<List<CoupleMemberModel>> watchCoupleMembers(String coupleId) {
    return _firestore
        .collection('couple_members')
        .where('coupleId', isEqualTo: coupleId)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((d) => CoupleMemberModel.fromFirestore(d.data()))
              .toList(),
        );
  }

  @override
  Stream<CoupleInvitationModel?> watchInvitation(String inviteCode) {
    return _firestore
        .collection('invitations')
        .doc(inviteCode)
        .snapshots()
        .map((snap) {
      if (!snap.exists || snap.data() == null) return null;
      return CoupleInvitationModel.fromFirestore(snap.data()!);
    });
  }

  /// Combina duas queries seguras (itens públicos ao casal + itens privados do próprio
  /// usuário) para cumprir rigorosamente `canReadScopedDoc` nas regras do Firestore.
  Stream<List<Map<String, dynamic>>> _watchScopedCollection({
    required Query<Map<String, dynamic>> baseQuery,
    required String currentUid,
  }) {
    final publicStream = baseQuery
        .where(
          'visibility',
          whereIn: const ['shared', 'individual_transparent'],
        )
        .snapshots();

    final privateStream = baseQuery
        .where('visibility', isEqualTo: 'private')
        .where('ownerUid', isEqualTo: currentUid)
        .snapshots();

    late StreamController<List<Map<String, dynamic>>> controller;
    List<Map<String, dynamic>> latestPublic = const [];
    List<Map<String, dynamic>> latestPrivate = const [];
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? subPublic;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? subPrivate;

    void emitMerged() {
      if (controller.isClosed) return;
      final mergedById = <String, Map<String, dynamic>>{};
      for (final item in latestPublic) {
        final id = item['id'] as String? ?? '';
        mergedById[id] = item;
      }
      for (final item in latestPrivate) {
        final id = item['id'] as String? ?? '';
        mergedById[id] = item;
      }
      final list = mergedById.values.toList()
        ..sort((a, b) {
          final aDate = _extractDate(a['createdAt']);
          final bDate = _extractDate(b['createdAt']);
          return bDate.compareTo(aDate);
        });
      controller.add(list);
    }

    controller = StreamController<List<Map<String, dynamic>>>.broadcast(
      onListen: () {
        subPublic = publicStream.listen(
          (snap) {
            latestPublic = snap.docs.map((d) => d.data()).toList();
            emitMerged();
          },
          onError: controller.addError,
        );
        subPrivate = privateStream.listen(
          (snap) {
            latestPrivate = snap.docs.map((d) => d.data()).toList();
            emitMerged();
          },
          onError: controller.addError,
        );
      },
      onCancel: () async {
        await subPublic?.cancel();
        await subPrivate?.cancel();
      },
    );

    return controller.stream;
  }

  @override
  Stream<List<FinanceEntryItem>> watchTransactions(
    String coupleId,
    String currentUid,
  ) {
    final base = _firestore
        .collection('couples')
        .doc(coupleId)
        .collection('transactions');
    return _watchScopedCollection(baseQuery: base, currentUid: currentUid).map(
      (items) => items.map(_mapTransaction).toList(),
    );
  }

  @override
  Stream<List<GoalItem>> watchGoals(
    String coupleId,
    String currentUid,
  ) {
    final base =
        _firestore.collection('couples').doc(coupleId).collection('goals');
    return _watchScopedCollection(baseQuery: base, currentUid: currentUid).map(
      (items) => items.map(_mapGoal).toList(),
    );
  }

  @override
  Stream<List<PlanningEventItem>> watchCalendarEvents(
    String coupleId,
    String currentUid,
  ) {
    final base = _firestore
        .collection('couples')
        .doc(coupleId)
        .collection('calendar_events');
    return _watchScopedCollection(baseQuery: base, currentUid: currentUid).map(
      (items) => items.map(_mapCalendarEvent).toList(),
    );
  }

  @override
  Stream<List<ActivityLogItem>> watchActivityLogs(
    String coupleId,
    String currentUid,
  ) {
    final base = _firestore
        .collection('activity_logs')
        .where('coupleId', isEqualTo: coupleId);
    return _watchScopedCollection(baseQuery: base, currentUid: currentUid).map(
      (items) => items.map(_mapActivityLog).toList(),
    );
  }

  @override
  Future<void> addTransaction({
    required String coupleId,
    required String title,
    required String category,
    required double amount,
    required bool isIncome,
    required VisibilityScope visibility,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const CoupleSpaceException('Usuário não autenticado.');
    }
    try {
      final now = DateTime.now();
      final nowTs = Timestamp.fromDate(now);
      final docRef = _firestore
          .collection('couples')
          .doc(coupleId)
          .collection('transactions')
          .doc();
      final logRef = _firestore.collection('activity_logs').doc();

      final batch = _firestore.batch();
      batch.set(docRef, {
        'id': docRef.id,
        'coupleId': coupleId,
        'ownerUid': user.uid,
        'title': title.trim(),
        'category': category.trim(),
        'amount': amount,
        'isIncome': isIncome,
        'transactionDate': nowTs,
        'visibility': visibility.firestoreValue,
        'createdBy': user.uid,
        'createdAt': nowTs,
        'updatedBy': user.uid,
        'updatedAt': nowTs,
      });
      batch.set(logRef, {
        'id': logRef.id,
        'coupleId': coupleId,
        'ownerUid': user.uid,
        'actionTitle': visibility == VisibilityScope.privateScope
            ? 'Registrou lançamento privado em Finanças'
            : 'Registrou ${isIncome ? "receita" : "despesa"} "${title.trim()}"',
        'moduleName': 'Finanças',
        'visibility': visibility.firestoreValue,
        'createdBy': user.uid,
        'createdAt': nowTs,
        'updatedBy': user.uid,
        'updatedAt': nowTs,
      });
      await batch.commit();
    } on FirebaseException catch (e) {
      throw CoupleSpaceException(_mapFirestoreError(e), code: e.code);
    }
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
    final user = _auth.currentUser;
    if (user == null) {
      throw const CoupleSpaceException('Usuário não autenticado.');
    }
    try {
      final now = DateTime.now();
      final nowTs = Timestamp.fromDate(now);
      final docRef = _firestore
          .collection('couples')
          .doc(coupleId)
          .collection('goals')
          .doc();
      final logRef = _firestore.collection('activity_logs').doc();

      final batch = _firestore.batch();
      batch.set(docRef, {
        'id': docRef.id,
        'coupleId': coupleId,
        'ownerUid': user.uid,
        'title': title.trim(),
        'subtitle': subtitle.trim(),
        'currentAmount': currentAmount,
        'targetAmount': targetAmount,
        'deadline': deadlineLabel.trim(),
        'visibility': visibility.firestoreValue,
        'createdBy': user.uid,
        'createdAt': nowTs,
        'updatedBy': user.uid,
        'updatedAt': nowTs,
      });
      batch.set(logRef, {
        'id': logRef.id,
        'coupleId': coupleId,
        'ownerUid': user.uid,
        'actionTitle': visibility == VisibilityScope.privateScope
            ? 'Criou uma meta privada'
            : 'Criou a meta "${title.trim()}"',
        'moduleName': 'Metas',
        'visibility': visibility.firestoreValue,
        'createdBy': user.uid,
        'createdAt': nowTs,
        'updatedBy': user.uid,
        'updatedAt': nowTs,
      });
      await batch.commit();
    } on FirebaseException catch (e) {
      throw CoupleSpaceException(_mapFirestoreError(e), code: e.code);
    }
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
    final user = _auth.currentUser;
    if (user == null) {
      throw const CoupleSpaceException('Usuário não autenticado.');
    }
    try {
      final now = DateTime.now();
      final nowTs = Timestamp.fromDate(now);
      final docRef = _firestore
          .collection('couples')
          .doc(coupleId)
          .collection('calendar_events')
          .doc();
      final logRef = _firestore.collection('activity_logs').doc();

      final batch = _firestore.batch();
      batch.set(docRef, {
        'id': docRef.id,
        'coupleId': coupleId,
        'ownerUid': user.uid,
        'title': title.trim(),
        'notes': notes.trim(),
        'eventType': eventType.trim(),
        'eventDate': Timestamp.fromDate(eventDate),
        'visibility': visibility.firestoreValue,
        'createdBy': user.uid,
        'createdAt': nowTs,
        'updatedBy': user.uid,
        'updatedAt': nowTs,
      });
      batch.set(logRef, {
        'id': logRef.id,
        'coupleId': coupleId,
        'ownerUid': user.uid,
        'actionTitle': visibility == VisibilityScope.privateScope
            ? 'Adicionou compromisso privado'
            : 'Agendou "${title.trim()}"',
        'moduleName': 'Planejamento',
        'visibility': visibility.firestoreValue,
        'createdBy': user.uid,
        'createdAt': nowTs,
        'updatedBy': user.uid,
        'updatedAt': nowTs,
      });
      await batch.commit();
    } on FirebaseException catch (e) {
      throw CoupleSpaceException(_mapFirestoreError(e), code: e.code);
    }
  }

  static DateTime _extractDate(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return DateTime.now();
  }

  static String _formatShortDate(DateTime dt) {
    final twoDigitDay = dt.day.toString().padLeft(2, '0');
    final twoDigitMonth = dt.month.toString().padLeft(2, '0');
    final twoDigitHour = dt.hour.toString().padLeft(2, '0');
    final twoDigitMin = dt.minute.toString().padLeft(2, '0');
    return '$twoDigitDay/$twoDigitMonth • $twoDigitHour:$twoDigitMin';
  }

  static AuditMetadata _mapAudit(Map<String, dynamic> data) {
    return AuditMetadata(
      ownerUid: data['ownerUid'] as String? ?? '',
      createdBy: data['createdBy'] as String? ?? '',
      updatedBy: data['updatedBy'] as String? ?? '',
      createdAt: _extractDate(data['createdAt']),
      updatedAt: _extractDate(data['updatedAt']),
      visibility: VisibilityScope.fromFirestore(
        data['visibility'] as String? ?? 'private',
      ),
    );
  }

  static FinanceEntryItem _mapTransaction(Map<String, dynamic> data) {
    final txDate = _extractDate(data['transactionDate']);
    return FinanceEntryItem(
      id: data['id'] as String? ?? '',
      title: data['title'] as String? ?? '',
      category: data['category'] as String? ?? 'Geral',
      amount: (data['amount'] as num?)?.toDouble() ?? 0.0,
      isIncome: data['isIncome'] as bool? ?? false,
      dateLabel: _formatShortDate(txDate),
      audit: _mapAudit(data),
    );
  }

  static GoalItem _mapGoal(Map<String, dynamic> data) {
    return GoalItem(
      id: data['id'] as String? ?? '',
      title: data['title'] as String? ?? '',
      subtitle: data['subtitle'] as String? ?? '',
      currentAmount: (data['currentAmount'] as num?)?.toDouble() ?? 0.0,
      targetAmount: (data['targetAmount'] as num?)?.toDouble() ?? 1.0,
      deadlineLabel: data['deadline'] as String? ?? 'Meta ativa',
      audit: _mapAudit(data),
    );
  }

  static PlanningEventItem _mapCalendarEvent(Map<String, dynamic> data) {
    final evtDate = _extractDate(data['eventDate']);
    return PlanningEventItem(
      id: data['id'] as String? ?? '',
      title: data['title'] as String? ?? '',
      dateTimeLabel: _formatShortDate(evtDate),
      locationOrNote: data['notes'] as String? ?? '',
      typeLabel: data['eventType'] as String? ?? 'Compromisso',
      audit: _mapAudit(data),
    );
  }

  static ActivityLogItem _mapActivityLog(Map<String, dynamic> data) {
    final createdAt = _extractDate(data['createdAt']);
    return ActivityLogItem(
      id: data['id'] as String? ?? '',
      actionTitle: data['actionTitle'] as String? ?? '',
      moduleName: data['moduleName'] as String? ?? 'OUR SPACE',
      timeAgoLabel: _formatShortDate(createdAt),
      audit: _mapAudit(data),
    );
  }

  static String _mapAuthError(FirebaseAuthException e) {
    return switch (e.code) {
      'email-already-in-use' =>
        'Este e-mail já está cadastrado. Faça login ou recupere sua senha.',
      'invalid-email' => 'O formato do e-mail informado é inválido.',
      'weak-password' => 'A senha deve ter pelo menos 6 caracteres.',
      'user-not-found' ||
      'wrong-password' ||
      'invalid-credential' =>
        'E-mail ou senha incorretos.',
      'network-request-failed' =>
        'Sem conexão com a internet. Verifique sua rede e tente novamente.',
      'too-many-requests' =>
        'Muitas tentativas seguidas. Aguarde alguns instantes.',
      _ => 'Erro de autenticação (${e.code}). Tente novamente.',
    };
  }

  static String _mapFirestoreError(FirebaseException e) {
    return switch (e.code) {
      'permission-denied' =>
        'Acesso negado pelas regras de segurança do OUR SPACE.',
      'unavailable' =>
        'Serviço temporariamente indisponível ou sem conexão de rede.',
      'not-found' => 'Registro não encontrado no servidor.',
      _ => 'Erro de sincronização (${e.code}).',
    };
  }
}

/// Implementação em memória com as mesmas travas de segurança do Firestore
/// (limite estrito de 2 membros, convites de uso único com validade e
/// isolamento `shared`, `individual_transparent` e `private`) para testes
/// automatizados locais determinísticos.
class InMemoryCoupleAuthRepository implements CoupleAuthRepository {
  final Map<String, String> _passwordsByEmail = {};
  final Map<String, UserProfileModel> _usersByUid = {};
  final Map<String, CoupleSpaceModel> _couplesById = {};
  final Map<String, CoupleInvitationModel> _invitesByCode = {};
  final Map<String, CoupleMemberModel> _membersByKey = {};
  final Map<String, List<FinanceEntryItem>> _txByCouple = {};
  final Map<String, List<GoalItem>> _goalsByCouple = {};
  final Map<String, List<PlanningEventItem>> _eventsByCouple = {};
  final Map<String, List<ActivityLogItem>> _logsByCouple = {};
  final List<String> passwordResetEmailsSent = [];

  UserProfileModel? _currentUser;
  int _idCounter = 100;

  final StreamController<UserProfileModel?> _authController =
      StreamController<UserProfileModel?>.broadcast();
  final StreamController<void> _changeSignal =
      StreamController<void>.broadcast();

  String _nextId(String prefix) {
    _idCounter += 1;
    return '${prefix}_$_idCounter';
  }

  void _emitAll() {
    if (!_authController.isClosed) {
      _authController.add(_currentUser);
    }
    if (!_changeSignal.isClosed) {
      _changeSignal.add(null);
    }
  }

  @override
  UserProfileModel? get currentUserProfile => _currentUser;

  @override
  bool get isAuthenticated => _currentUser != null;

  @override
  Stream<UserProfileModel?> watchCurrentUserProfile() async* {
    yield _currentUser;
    yield* _authController.stream;
  }

  @override
  Future<UserProfileModel> signUp({
    required String displayName,
    required String email,
    required String password,
    required String partnerTheme,
  }) async {
    final cleanName = displayName.trim();
    final cleanEmail = email.trim().toLowerCase();
    if (cleanName.length < 2) {
      throw const CoupleSpaceException(
        'Informe um nome com pelo menos 2 caracteres.',
      );
    }
    if (!cleanEmail.contains('@')) {
      throw const CoupleSpaceException('O formato do e-mail é inválido.');
    }
    if (password.length < 6) {
      throw const CoupleSpaceException(
        'A senha deve ter pelo menos 6 caracteres.',
      );
    }
    if (_passwordsByEmail.containsKey(cleanEmail)) {
      throw const CoupleSpaceException(
        'Este e-mail já está cadastrado. Faça login ou recupere sua senha.',
        code: 'email-already-in-use',
      );
    }

    final uid = _nextId('uid');
    final now = DateTime.now();
    final profile = UserProfileModel(
      uid: uid,
      displayName: cleanName,
      email: cleanEmail,
      photoUrl: null,
      coupleId: null,
      partnerTheme: partnerTheme,
      createdBy: uid,
      createdAt: now,
      updatedBy: uid,
      updatedAt: now,
    );

    _passwordsByEmail[cleanEmail] = password;
    _usersByUid[uid] = profile;
    _currentUser = profile;
    _emitAll();
    return profile;
  }

  @override
  Future<UserProfileModel> signIn({
    required String email,
    required String password,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final storedPassword = _passwordsByEmail[cleanEmail];
    if (storedPassword == null || storedPassword != password) {
      throw const CoupleSpaceException(
        'E-mail ou senha incorretos.',
        code: 'invalid-credential',
      );
    }
    final profile = _usersByUid.values.firstWhere((u) => u.email == cleanEmail);
    _currentUser = profile;
    _emitAll();
    return profile;
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (!cleanEmail.contains('@')) {
      throw const CoupleSpaceException(
        'Informe um e-mail válido para recuperar a senha.',
      );
    }
    passwordResetEmailsSent.add(cleanEmail);
  }

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _emitAll();
  }

  @override
  Future<UserProfileModel> updateProfile({
    required String displayName,
    required String partnerTheme,
  }) async {
    final current = _currentUser;
    if (current == null) {
      throw const CoupleSpaceException('Usuário não autenticado.');
    }
    final updated = UserProfileModel(
      uid: current.uid,
      displayName: displayName.trim(),
      email: current.email,
      photoUrl: current.photoUrl,
      coupleId: current.coupleId,
      partnerTheme: partnerTheme,
      createdBy: current.createdBy,
      createdAt: current.createdAt,
      updatedBy: current.uid,
      updatedAt: DateTime.now(),
    );
    _usersByUid[current.uid] = updated;
    _currentUser = updated;
    if (updated.coupleId != null) {
      final key = '${updated.coupleId}_${updated.uid}';
      final oldMember = _membersByKey[key];
      if (oldMember != null) {
        _membersByKey[key] = CoupleMemberModel(
          coupleId: oldMember.coupleId,
          userId: oldMember.userId,
          role: oldMember.role,
          displayName: updated.displayName,
          partnerTheme: updated.partnerTheme,
          createdBy: oldMember.createdBy,
          createdAt: oldMember.createdAt,
          updatedBy: updated.uid,
          updatedAt: DateTime.now(),
        );
      }
    }
    _emitAll();
    return updated;
  }

  @override
  Future<UserProfileModel> updateAvatarBase64(String? avatarBase64) async {
    final current = _currentUser;
    if (current == null) {
      throw const CoupleSpaceException('Usuário não autenticado.');
    }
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
      coupleId: current.coupleId,
      partnerTheme: current.partnerTheme,
      birthDateIso: current.birthDateIso,
      createdBy: current.createdBy,
      createdAt: current.createdAt,
      updatedBy: current.uid,
      updatedAt: DateTime.now(),
    );
    _usersByUid[current.uid] = updated;
    _currentUser = updated;
    if (updated.coupleId != null) {
      final key = '${updated.coupleId}_${updated.uid}';
      final oldMember = _membersByKey[key];
      if (oldMember != null) {
        _membersByKey[key] = CoupleMemberModel(
          coupleId: oldMember.coupleId,
          userId: oldMember.userId,
          role: oldMember.role,
          displayName: oldMember.displayName,
          partnerTheme: oldMember.partnerTheme,
          avatarBase64: normalized,
          createdBy: oldMember.createdBy,
          createdAt: oldMember.createdAt,
          updatedBy: updated.uid,
          updatedAt: DateTime.now(),
        );
      }
    }
    _emitAll();
    return updated;
  }

  @override
  Future<UserProfileModel> updateCharacterConfig(
    Map<String, dynamic> characterConfig,
  ) async {
    final current = _currentUser;
    if (current == null) {
      throw const CoupleSpaceException('Usuário não autenticado.');
    }
    final updated = UserProfileModel(
      uid: current.uid,
      displayName: current.displayName,
      email: current.email,
      photoUrl: current.photoUrl,
      avatarBase64: current.avatarBase64,
      characterConfig: Map<String, dynamic>.from(characterConfig),
      coupleId: current.coupleId,
      partnerTheme: current.partnerTheme,
      birthDateIso: current.birthDateIso,
      createdBy: current.createdBy,
      createdAt: current.createdAt,
      updatedBy: current.uid,
      updatedAt: DateTime.now(),
    );
    _usersByUid[current.uid] = updated;
    _currentUser = updated;
    if (updated.coupleId != null) {
      final key = '${updated.coupleId}_${updated.uid}';
      final oldMember = _membersByKey[key];
      if (oldMember != null) {
        _membersByKey[key] = CoupleMemberModel(
          coupleId: oldMember.coupleId,
          userId: oldMember.userId,
          role: oldMember.role,
          displayName: oldMember.displayName,
          partnerTheme: oldMember.partnerTheme,
          avatarBase64: oldMember.avatarBase64,
          characterConfig: Map<String, dynamic>.from(characterConfig),
          createdBy: oldMember.createdBy,
          createdAt: oldMember.createdAt,
          updatedBy: updated.uid,
          updatedAt: DateTime.now(),
        );
      }
    }
    _emitAll();
    return updated;
  }

  @override
  Future<CoupleSpaceModel> createCoupleSpace({
    required String spaceName,
    String? nextJointDayOff,
  }) async {
    final current = _currentUser;
    if (current == null) {
      throw const CoupleSpaceException('Usuário não autenticado.');
    }
    if (current.coupleId != null) {
      throw const CoupleSpaceException(
        'Sua conta já pertence a um espaço do casal.',
      );
    }
    final coupleId = _nextId('couple');
    final now = DateTime.now();
    final space = CoupleSpaceModel(
      coupleId: coupleId,
      name: spaceName.trim(),
      ownerUid: current.uid,
      partnerUid: null,
      memberUids: [current.uid],
      activeInviteCode: null,
      status: 'waiting_partner',
      nextJointDayOff: nextJointDayOff,
      createdBy: current.uid,
      createdAt: now,
      updatedBy: current.uid,
      updatedAt: now,
    );
    _couplesById[coupleId] = space;
    _membersByKey['${coupleId}_${current.uid}'] = CoupleMemberModel(
      coupleId: coupleId,
      userId: current.uid,
      role: 'creator',
      displayName: current.displayName,
      partnerTheme: current.partnerTheme,
      createdBy: current.uid,
      createdAt: now,
      updatedBy: current.uid,
      updatedAt: now,
    );
    final updatedUser = UserProfileModel(
      uid: current.uid,
      displayName: current.displayName,
      email: current.email,
      photoUrl: current.photoUrl,
      coupleId: coupleId,
      partnerTheme: current.partnerTheme,
      createdBy: current.createdBy,
      createdAt: current.createdAt,
      updatedBy: current.uid,
      updatedAt: now,
    );
    _usersByUid[current.uid] = updatedUser;
    _currentUser = updatedUser;

    _logsByCouple.putIfAbsent(coupleId, () => []).insert(
          0,
          ActivityLogItem(
            id: _nextId('log'),
            actionTitle:
                '${current.displayName} criou o espaço "${space.name}"',
            moduleName: 'Espaço do Casal',
            timeAgoLabel: 'Agora mesmo',
            audit: AuditMetadata(
              ownerUid: current.uid,
              createdBy: current.uid,
              updatedBy: current.uid,
              createdAt: now,
              updatedAt: now,
              visibility: VisibilityScope.shared,
            ),
          ),
        );
    _emitAll();
    return space;
  }

  @override
  Future<CoupleInvitationModel> generateInviteCode({
    String? targetEmail,
    Duration validity = const Duration(hours: 48),
  }) async {
    final current = _currentUser;
    if (current == null || current.coupleId == null) {
      throw const CoupleSpaceException(
        'Crie primeiro o espaço do casal antes de gerar um convite.',
      );
    }
    final couple = _couplesById[current.coupleId!];
    if (couple == null) {
      throw const CoupleSpaceException('Espaço do casal não encontrado.');
    }
    if (couple.memberUids.length >= 2) {
      throw const CoupleSpaceException(
        'O espaço do casal já possui 2 integrantes.',
      );
    }
    if (couple.ownerUid != current.uid) {
      throw const CoupleSpaceException(
        'Apenas o criador do espaço pode gerar convites.',
      );
    }

    final code = CoupleAuthRepository.generateSecureInviteToken();
    final now = DateTime.now();
    final invite = CoupleInvitationModel(
      code: code,
      coupleId: couple.coupleId,
      coupleName: couple.name,
      creatorName: current.displayName,
      targetEmail: (targetEmail?.trim().isNotEmpty ?? false)
          ? targetEmail!.trim().toLowerCase()
          : null,
      status: 'pending',
      usedBy: null,
      usedAt: null,
      expiresAt: now.add(validity),
      createdBy: current.uid,
      createdAt: now,
      updatedBy: current.uid,
      updatedAt: now,
    );

    _invitesByCode[code] = invite;
    _couplesById[couple.coupleId] = CoupleSpaceModel(
      coupleId: couple.coupleId,
      name: couple.name,
      ownerUid: couple.ownerUid,
      partnerUid: couple.partnerUid,
      memberUids: couple.memberUids,
      activeInviteCode: code,
      status: couple.status,
      nextJointDayOff: couple.nextJointDayOff,
      createdBy: couple.createdBy,
      createdAt: couple.createdAt,
      updatedBy: current.uid,
      updatedAt: now,
    );
    _emitAll();
    return invite;
  }

  @override
  Future<void> revokeInviteCode(String inviteCode) async {
    final current = _currentUser;
    if (current == null) {
      throw const CoupleSpaceException('Usuário não autenticado.');
    }
    final inv = _invitesByCode[inviteCode];
    if (inv == null || inv.createdBy != current.uid) {
      throw const CoupleSpaceException('Convite não encontrado.');
    }
    final now = DateTime.now();
    _invitesByCode[inviteCode] = CoupleInvitationModel(
      code: inv.code,
      coupleId: inv.coupleId,
      coupleName: inv.coupleName,
      creatorName: inv.creatorName,
      targetEmail: inv.targetEmail,
      status: 'revoked',
      usedBy: null,
      usedAt: null,
      expiresAt: inv.expiresAt,
      createdBy: inv.createdBy,
      createdAt: inv.createdAt,
      updatedBy: current.uid,
      updatedAt: now,
    );
    final couple = _couplesById[inv.coupleId];
    if (couple != null) {
      _couplesById[couple.coupleId] = CoupleSpaceModel(
        coupleId: couple.coupleId,
        name: couple.name,
        ownerUid: couple.ownerUid,
        partnerUid: couple.partnerUid,
        memberUids: couple.memberUids,
        activeInviteCode: null,
        status: couple.status,
        nextJointDayOff: couple.nextJointDayOff,
        createdBy: couple.createdBy,
        createdAt: couple.createdAt,
        updatedBy: current.uid,
        updatedAt: now,
      );
    }
    _emitAll();
  }

  @override
  Future<CoupleSpaceModel> joinCoupleWithInvite({
    required String inviteCode,
  }) async {
    final current = _currentUser;
    if (current == null) {
      throw const CoupleSpaceException('Faça login para aceitar um convite.');
    }
    if (current.coupleId != null) {
      throw const CoupleSpaceException(
        'Sua conta já pertence a um espaço do casal.',
      );
    }
    final cleanCode = inviteCode.trim().toUpperCase();
    final invite = _invitesByCode[cleanCode];
    if (invite == null || !invite.isPendingAndValid) {
      throw const CoupleSpaceException(
        'Convite inválido, expirado ou já utilizado.',
        code: 'permission-denied',
      );
    }
    if (invite.createdBy == current.uid) {
      throw const CoupleSpaceException(
        'Você não pode aceitar seu próprio convite.',
      );
    }
    if (invite.targetEmail != null &&
        invite.targetEmail!.toLowerCase() != current.email.toLowerCase()) {
      throw const CoupleSpaceException(
        'Este convite foi emitido exclusivamente para outro e-mail.',
        code: 'permission-denied',
      );
    }

    final couple = _couplesById[invite.coupleId];
    if (couple == null ||
        couple.memberUids.length >= 2 ||
        couple.activeInviteCode != cleanCode) {
      throw const CoupleSpaceException(
        'Este espaço já atingiu o limite máximo de 2 integrantes.',
        code: 'permission-denied',
      );
    }

    final now = DateTime.now();
    _invitesByCode[cleanCode] = CoupleInvitationModel(
      code: invite.code,
      coupleId: invite.coupleId,
      coupleName: invite.coupleName,
      creatorName: invite.creatorName,
      targetEmail: invite.targetEmail,
      status: 'accepted',
      usedBy: current.uid,
      usedAt: now,
      expiresAt: invite.expiresAt,
      createdBy: invite.createdBy,
      createdAt: invite.createdAt,
      updatedBy: current.uid,
      updatedAt: now,
    );

    final updatedCouple = CoupleSpaceModel(
      coupleId: couple.coupleId,
      name: couple.name,
      ownerUid: couple.ownerUid,
      partnerUid: current.uid,
      memberUids: [couple.ownerUid, current.uid],
      activeInviteCode: null,
      status: 'complete',
      nextJointDayOff: couple.nextJointDayOff,
      createdBy: couple.createdBy,
      createdAt: couple.createdAt,
      updatedBy: current.uid,
      updatedAt: now,
    );
    _couplesById[couple.coupleId] = updatedCouple;

    _membersByKey['${couple.coupleId}_${current.uid}'] = CoupleMemberModel(
      coupleId: couple.coupleId,
      userId: current.uid,
      role: 'partner',
      displayName: current.displayName,
      partnerTheme: current.partnerTheme,
      createdBy: current.uid,
      createdAt: now,
      updatedBy: current.uid,
      updatedAt: now,
    );

    final updatedUser = UserProfileModel(
      uid: current.uid,
      displayName: current.displayName,
      email: current.email,
      photoUrl: current.photoUrl,
      coupleId: couple.coupleId,
      partnerTheme: current.partnerTheme,
      createdBy: current.createdBy,
      createdAt: current.createdAt,
      updatedBy: current.uid,
      updatedAt: now,
    );
    _usersByUid[current.uid] = updatedUser;
    _currentUser = updatedUser;

    _logsByCouple.putIfAbsent(couple.coupleId, () => []).insert(
          0,
          ActivityLogItem(
            id: _nextId('log'),
            actionTitle:
                '${current.displayName} entrou no espaço "${couple.name}"',
            moduleName: 'Espaço do Casal',
            timeAgoLabel: 'Agora mesmo',
            audit: AuditMetadata(
              ownerUid: current.uid,
              createdBy: current.uid,
              updatedBy: current.uid,
              createdAt: now,
              updatedAt: now,
              visibility: VisibilityScope.shared,
            ),
          ),
        );
    _emitAll();
    return updatedCouple;
  }

  @override
  Stream<CoupleSpaceModel?> watchCoupleSpace(String coupleId) async* {
    yield _couplesById[coupleId];
    await for (final _ in _changeSignal.stream) {
      yield _couplesById[coupleId];
    }
  }

  @override
  Stream<UserProfileModel?> watchUserProfileById(String uid) async* {
    yield _usersByUid[uid];
    await for (final _ in _changeSignal.stream) {
      yield _usersByUid[uid];
    }
  }

  @override
  Stream<List<CoupleMemberModel>> watchCoupleMembers(String coupleId) async* {
    List<CoupleMemberModel> readMembers() => _membersByKey.values
        .where((m) => m.coupleId == coupleId)
        .toList();
    yield readMembers();
    await for (final _ in _changeSignal.stream) {
      yield readMembers();
    }
  }

  @override
  Stream<CoupleInvitationModel?> watchInvitation(String inviteCode) async* {
    yield _invitesByCode[inviteCode];
    await for (final _ in _changeSignal.stream) {
      yield _invitesByCode[inviteCode];
    }
  }

  bool _canRead(AuditMetadata audit, String currentUid) {
    if (audit.visibility == VisibilityScope.shared ||
        audit.visibility == VisibilityScope.individualTransparent) {
      return true;
    }
    return audit.ownerUid == currentUid;
  }

  @override
  Stream<List<FinanceEntryItem>> watchTransactions(
    String coupleId,
    String currentUid,
  ) async* {
    List<FinanceEntryItem> filter() => (_txByCouple[coupleId] ?? const [])
        .where((e) => _canRead(e.audit, currentUid))
        .toList();
    yield filter();
    await for (final _ in _changeSignal.stream) {
      yield filter();
    }
  }

  @override
  Stream<List<GoalItem>> watchGoals(
    String coupleId,
    String currentUid,
  ) async* {
    List<GoalItem> filter() => (_goalsByCouple[coupleId] ?? const [])
        .where((g) => _canRead(g.audit, currentUid))
        .toList();
    yield filter();
    await for (final _ in _changeSignal.stream) {
      yield filter();
    }
  }

  @override
  Stream<List<PlanningEventItem>> watchCalendarEvents(
    String coupleId,
    String currentUid,
  ) async* {
    List<PlanningEventItem> filter() => (_eventsByCouple[coupleId] ?? const [])
        .where((ev) => _canRead(ev.audit, currentUid))
        .toList();
    yield filter();
    await for (final _ in _changeSignal.stream) {
      yield filter();
    }
  }

  @override
  Stream<List<ActivityLogItem>> watchActivityLogs(
    String coupleId,
    String currentUid,
  ) async* {
    List<ActivityLogItem> filter() => (_logsByCouple[coupleId] ?? const [])
        .where((l) => _canRead(l.audit, currentUid))
        .toList();
    yield filter();
    await for (final _ in _changeSignal.stream) {
      yield filter();
    }
  }

  void _requireCoupleMembership(String coupleId) {
    final current = _currentUser;
    final couple = _couplesById[coupleId];
    if (current == null ||
        couple == null ||
        !couple.memberUids.contains(current.uid)) {
      throw const CoupleSpaceException(
        'Acesso negado pelas regras de segurança do OUR SPACE.',
        code: 'permission-denied',
      );
    }
  }

  @override
  Future<void> addTransaction({
    required String coupleId,
    required String title,
    required String category,
    required double amount,
    required bool isIncome,
    required VisibilityScope visibility,
  }) async {
    _requireCoupleMembership(coupleId);
    final current = _currentUser!;
    final now = DateTime.now();
    final audit = AuditMetadata(
      ownerUid: current.uid,
      createdBy: current.uid,
      updatedBy: current.uid,
      createdAt: now,
      updatedAt: now,
      visibility: visibility,
    );
    _txByCouple.putIfAbsent(coupleId, () => []).insert(
          0,
          FinanceEntryItem(
            id: _nextId('tx'),
            title: title.trim(),
            category: category.trim(),
            amount: amount,
            isIncome: isIncome,
            dateLabel: 'Hoje',
            audit: audit,
          ),
        );
    _logsByCouple.putIfAbsent(coupleId, () => []).insert(
          0,
          ActivityLogItem(
            id: _nextId('log'),
            actionTitle: visibility == VisibilityScope.privateScope
                ? 'Registrou lançamento privado em Finanças'
                : 'Registrou ${isIncome ? "receita" : "despesa"} "${title.trim()}"',
            moduleName: 'Finanças',
            timeAgoLabel: 'Agora mesmo',
            audit: audit,
          ),
        );
    _emitAll();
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
    _requireCoupleMembership(coupleId);
    final current = _currentUser!;
    final now = DateTime.now();
    final audit = AuditMetadata(
      ownerUid: current.uid,
      createdBy: current.uid,
      updatedBy: current.uid,
      createdAt: now,
      updatedAt: now,
      visibility: visibility,
    );
    _goalsByCouple.putIfAbsent(coupleId, () => []).insert(
          0,
          GoalItem(
            id: _nextId('goal'),
            title: title.trim(),
            subtitle: subtitle.trim(),
            currentAmount: currentAmount,
            targetAmount: targetAmount,
            deadlineLabel: deadlineLabel.trim(),
            audit: audit,
          ),
        );
    _logsByCouple.putIfAbsent(coupleId, () => []).insert(
          0,
          ActivityLogItem(
            id: _nextId('log'),
            actionTitle: visibility == VisibilityScope.privateScope
                ? 'Criou uma meta privada'
                : 'Criou a meta "${title.trim()}"',
            moduleName: 'Metas',
            timeAgoLabel: 'Agora mesmo',
            audit: audit,
          ),
        );
    _emitAll();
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
    _requireCoupleMembership(coupleId);
    final current = _currentUser!;
    final now = DateTime.now();
    final audit = AuditMetadata(
      ownerUid: current.uid,
      createdBy: current.uid,
      updatedBy: current.uid,
      createdAt: now,
      updatedAt: now,
      visibility: visibility,
    );
    _eventsByCouple.putIfAbsent(coupleId, () => []).insert(
          0,
          PlanningEventItem(
            id: _nextId('evt'),
            title: title.trim(),
            dateTimeLabel: 'Agenda Sincronizada',
            locationOrNote: notes.trim(),
            typeLabel: eventType.trim(),
            audit: audit,
          ),
        );
    _logsByCouple.putIfAbsent(coupleId, () => []).insert(
          0,
          ActivityLogItem(
            id: _nextId('log'),
            actionTitle: visibility == VisibilityScope.privateScope
                ? 'Adicionou compromisso privado'
                : 'Agendou "${title.trim()}"',
            moduleName: 'Planejamento',
            timeAgoLabel: 'Agora mesmo',
            audit: audit,
          ),
        );
    _emitAll();
  }
}
