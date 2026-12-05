import 'package:flutter_test/flutter_test.dart';
import 'package:our_space/features/couple_experience/data/models/couple_house_model.dart';
import 'package:our_space/features/couple_experience/presentation/widgets/couple_house_2d_stage.dart';

void main() {
  group('Casa 2D — âncoras de assento dos bonequinhos', () {
    test('cama de solteiro tem um único slot centralizado sobre o colchão', () {
      final bed = findHouseItemById('bed_single_starter')!;
      final anchors = getSeatAnchorOffsets(bed);

      expect(anchors, hasLength(1));
      expect(anchors.first.dx, closeTo(0.5, 0.001));
      // Fica sobre o colchão, não no chão ao lado da cama.
      expect(anchors.first.dy, greaterThan(0.5));
      expect(anchors.first.dy, lessThan(1.0));
    });

    test(
      'camas de casal possuem slots esquerdo e direito sem sobreposição',
      () {
        for (final id in [
          'bed_double_blue',
          'bed_double_pink',
          'bed_double_cozy_cream',
        ]) {
          final bed = findHouseItemById(id)!;
          final anchors = getSeatAnchorOffsets(bed);

          expect(anchors, hasLength(2), reason: id);
          expect(anchors[0].dx, lessThan(anchors[1].dx), reason: id);
          expect(
            anchors[1].dx - anchors[0].dx,
            greaterThanOrEqualTo(0.4),
            reason: '$id deve separar os dois bonequinhos',
          );
          for (final anchor in anchors) {
            expect(anchor.dx, inInclusiveRange(0.0, 1.0), reason: id);
            expect(anchor.dy, inInclusiveRange(0.0, 1.0), reason: id);
          }
        }
      },
    );

    test('poltrona de leitura usa assento centralizado', () {
      final armchair = findHouseItemById('sofa_armchair_reading')!;
      final anchors = getSeatAnchorOffsets(armchair);

      expect(anchors, hasLength(1));
      expect(anchors.first.dx, closeTo(0.5, 0.001));
      expect(anchors.first.dy, greaterThan(0.5));
    });

    test('slot índice é limitado ao número de assentos disponíveis', () {
      final bed = findHouseItemById('bed_single_starter')!;

      expect(
        getSeatAnchorOffset(bed, slotIndex: 0),
        getSeatAnchorOffset(bed, slotIndex: 9),
      );
    });

    test('seatTileCenterFor converte fração em coordenada de tile', () {
      final bed = findHouseItemById('bed_double_blue')!;
      final left = seatTileCenterFor(bed, 1, 5, slotIndex: 0);
      final right = seatTileCenterFor(bed, 1, 5, slotIndex: 1);

      expect(left.dx, closeTo(1 + 0.27 * 2, 0.001));
      expect(left.dy, closeTo(5 + 0.68 * 2, 0.001));
      expect(right.dx, greaterThan(left.dx));
      expect(right.dx - left.dx, greaterThanOrEqualTo(0.8));
    });

    test('móveis sem interação de descanso mantêm âncora neutra', () {
      final table = findHouseItemById('table_small_starter')!;
      expect(getSeatAnchorOffsets(table), const [Offset(0.5, 0.5)]);
    });
  });
}
