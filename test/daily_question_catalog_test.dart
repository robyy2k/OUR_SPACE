import 'package:flutter_test/flutter_test.dart';
import 'package:our_space/features/couple_experience/data/models/daily_question_model.dart';

String _dateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

void main() {
  group('DailyQuestionCatalog — banco expandido e anti-repetição', () {
    test('banco tem milhares de perguntas únicas, incluindo íntimas', () {
      final all = DailyQuestionCatalog.all;
      expect(all.length, greaterThan(2000));
      expect(all.map((q) => q.id).toSet().length, all.length);
      expect(
        all.map((q) => q.questionText.trim().toLowerCase()).toSet().length,
        all.length,
      );
      final intimate = all
          .where((q) => q.category == DailyQuestionCategory.intima)
          .length;
      expect(intimate, greaterThan(500));
      // Perguntas curadas originais preservadas (compatibilidade).
      expect(all.any((q) => q.id == 'dq_leve_01'), isTrue);
      expect(all.any((q) => q.id == 'dq_int_01'), isTrue);
    });

    test('sem repetição em 3 anos, com e sem perguntas íntimas', () {
      for (final allowIntimate in [true, false]) {
        final seen = <String>{};
        final start = DateTime.utc(2026, 12, 12);
        for (var i = 0; i < 365 * 3; i++) {
          final q = DailyQuestionCatalog.selectForDay(
            coupleId: 'casal_teste',
            dateKey: _dateKey(start.add(Duration(days: i))),
            allowIntimate: allowIntimate,
          );
          if (!allowIntimate) {
            expect(q.category, isNot(DailyQuestionCategory.intima));
          }
          expect(
            seen.add(q.id),
            isTrue,
            reason: 'repetiu ${q.id} no dia $i (intimate=$allowIntimate)',
          );
        }
      }
    });

    test('mesmo casal e mesmo dia veem a mesma pergunta', () {
      final a = DailyQuestionCatalog.selectForDay(
        coupleId: 'casal_x',
        dateKey: '2026-12-12',
        allowIntimate: true,
      );
      final b = DailyQuestionCatalog.selectForDay(
        coupleId: 'casal_x',
        dateKey: '2026-12-12',
        allowIntimate: true,
      );
      expect(a.id, b.id);
    });

    test('pular troca a pergunta e respeita excluídas', () {
      final base = DailyQuestionCatalog.selectForDay(
        coupleId: 'casal_x',
        dateKey: '2026-12-12',
        allowIntimate: true,
      );
      final skipped = DailyQuestionCatalog.selectForDay(
        coupleId: 'casal_x',
        dateKey: '2026-12-12',
        allowIntimate: true,
        skipCount: 1,
        excludedIds: {base.id},
      );
      expect(skipped.id, isNot(base.id));
    });
  });
}
