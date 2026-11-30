import 'package:flutter_test/flutter_test.dart';
import 'package:banana_leaf_disease_detector/config/disease_classes.dart';

void main() {
  group('DiseaseClasses Tests', () {
    test('strictly contains exactly 4 classes', () {
      expect(DiseaseClasses.classes.length, 4);
    });

    test('Class 0 is Cordana', () {
      expect(DiseaseClasses.cordanaId, 0);
      expect(DiseaseClasses.getClassName(0), 'Cordana');
      expect(DiseaseClasses.isHealthy(0), isFalse);
    });

    test('Class 1 is Healty internally and Healthy for UI', () {
      expect(DiseaseClasses.healtyId, 1);
      // Raw model label compatibility strictly preserved
      expect(DiseaseClasses.getRawModelName(1), 'Healty');
      expect(DiseaseClasses.classes[1]!.rawModelName, 'Healty');
      // User-facing presentation must always be Healthy
      expect(DiseaseClasses.getClassName(1), 'Healthy');
      expect(DiseaseClasses.classes[1]!.name, 'Healthy');
      expect(DiseaseClasses.classes[1]!.displayName, 'Healthy Banana Leaf');
      expect(DiseaseClasses.isHealthy(1), isTrue);
    });

    test('Class 2 is Pestalotiopsis', () {
      expect(DiseaseClasses.pestalotiopsisId, 2);
      expect(DiseaseClasses.getClassName(2), 'Pestalotiopsis');
      expect(DiseaseClasses.isHealthy(2), isFalse);
    });

    test('Class 3 is Sigatoka', () {
      expect(DiseaseClasses.sigatokaId, 3);
      expect(DiseaseClasses.getClassName(3), 'Sigatoka');
      expect(DiseaseClasses.isHealthy(3), isFalse);
    });

    test('Unknown class returns fallback', () {
      expect(DiseaseClasses.getClassName(99), contains('Unknown'));
      expect(DiseaseClasses.isHealthy(99), isFalse);
    });

    test('Colors are distinct and valid', () {
      final colors = DiseaseClasses.classes.values.map((c) => c.color).toSet();
      expect(colors.length, 4, reason: 'All 4 classes should have distinct colors');
    });
  });
}
