import 'package:cloud_firestore/cloud_firestore.dart';

/// Evento de Toque Fantasma ("Pensando em Você") em `/couples/{coupleId}/pulse_touches`.
class PulseTouchEvent {
  const PulseTouchEvent({
    required this.id,
    required this.fromUid,
    required this.fromName,
    required this.toUid,
    this.type = 'heartbeat',
    required this.createdAt,
  });

  final String id;
  final String fromUid;
  final String fromName;
  final String toUid;
  final String type;
  final DateTime createdAt;

  Map<String, dynamic> toFirestoreMap() {
    return {
      'id': id,
      'fromUid': fromUid,
      'fromName': fromName.trim(),
      'toUid': toUid,
      'type': type,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  Map<String, dynamic> toRestMap() {
    return {
      'id': id,
      'fromUid': fromUid,
      'fromName': fromName.trim(),
      'toUid': toUid,
      'type': type,
      'createdAt': createdAt,
    };
  }

  factory PulseTouchEvent.fromFirestore(
    String id,
    Map<String, dynamic> data,
  ) {
    final raw = data['createdAt'];
    DateTime createdAt;
    if (raw is DateTime) {
      createdAt = raw;
    } else if (raw is Timestamp) {
      createdAt = raw.toDate();
    } else if (raw is String) {
      createdAt = DateTime.tryParse(raw) ?? DateTime.now();
    } else {
      createdAt = DateTime.now();
    }
    return PulseTouchEvent(
      id: (data['id'] as String?) ?? id,
      fromUid: (data['fromUid'] as String?) ?? '',
      fromName: (data['fromName'] as String?) ?? 'Seu par',
      toUid: (data['toUid'] as String?) ?? '',
      type: (data['type'] as String?) ?? 'heartbeat',
      createdAt: createdAt,
    );
  }
}
