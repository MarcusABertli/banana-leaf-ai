import 'package:flutter/material.dart';

/// Class mapping and metadata for the YOLO26x Banana Leaf Disease model.
///
/// Classes:
/// 0 = Cordana
/// 1 = Healty (Strictly preserved spelling as defined in trained model)
/// 2 = Pestalotiopsis
/// 3 = Sigatoka
class DiseaseInfo {
  final int id;
  /// User-facing display name (always "Healthy" for healthy leaves)
  final String name;
  /// Internal model class name as trained in weights (e.g. "Healty")
  final String rawModelName;
  final String description;
  final String treatment;
  final Color color;
  final bool isHealthy;

  const DiseaseInfo({
    required this.id,
    required this.name,
    required this.rawModelName,
    required this.description,
    required this.treatment,
    required this.color,
    this.isHealthy = false,
  });

  /// Formatted presentation name
  String get displayName => isHealthy ? 'Healthy Banana Leaf' : 'Banana Leaf: $name';
}

class DiseaseClasses {
  static const int cordanaId = 0;
  static const int healtyId = 1; // Preserved ID matching model weights
  static const int pestalotiopsisId = 2;
  static const int sigatokaId = 3;

  /// Centralized mapping of class ID to metadata
  static const Map<int, DiseaseInfo> classes = {
    cordanaId: DiseaseInfo(
      id: cordanaId,
      name: 'Cordana',
      rawModelName: 'Cordana',
      description:
          'Cordana leaf spot is characterized by large oval to diamond-shaped pale brown lesions with distinct concentric rings.',
      treatment:
          'Remove infected leaves, improve field aeration and drainage, and apply approved copper-based or systemic fungicides.',
      color: Color(0xFFFFA000), // Amber / Gold
      isHealthy: false,
    ),
    healtyId: DiseaseInfo(
      id: healtyId,
      name: 'Healthy', // User-facing name strictly corrected to Healthy
      rawModelName: 'Healty', // Strictly preserved model weights spelling
      description:
          'Leaf tissue appears vibrant, green, and free from pathogenic fungal spots or necrotic lesions.',
      treatment:
          'Maintain regular irrigation, optimal soil nutrition, and periodic monitoring.',
      color: Color(0xFF00E676), // Bright Green
      isHealthy: true,
    ),
    pestalotiopsisId: DiseaseInfo(
      id: pestalotiopsisId,
      name: 'Pestalotiopsis',
      rawModelName: 'Pestalotiopsis',
      description:
          'Pestalotiopsis leaf spot manifests as grayish-brown spots with dark borders, often developing tiny black fungal fruiting bodies.',
      treatment:
          'Prune severely infected foliage, disinfect pruning tools, and apply protectant fungicides during humid periods.',
      color: Color(0xFFFF5722), // Deep Orange
      isHealthy: false,
    ),
    sigatokaId: DiseaseInfo(
      id: sigatokaId,
      name: 'Sigatoka',
      rawModelName: 'Sigatoka',
      description:
          'Black or Yellow Sigatoka produces narrow yellow/brown streaks that expand into dark brown or black necrotic patches.',
      treatment:
          'Regular de-leafing, canopy management, and integrated rotation of systemic fungicides to prevent resistance.',
      color: Color(0xFFFF1744), // Crimson / Red
      isHealthy: false,
    ),
  };

  /// Returns true if the class ID corresponds to a healthy leaf.
  static bool isHealthy(int classId) {
    return classId == healtyId;
  }

  /// Returns the user-facing class name for a given class ID (displays "Healthy" for Class 1).
  static String getClassName(int classId) {
    return classes[classId]?.name ?? 'Unknown ($classId)';
  }

  /// Returns the internal model class name (e.g. "Healty" for Class 1).
  static String getRawModelName(int classId) {
    return classes[classId]?.rawModelName ?? 'Unknown ($classId)';
  }

  /// Returns the accent color for a given class ID.
  static Color getClassColor(int classId) {
    return classes[classId]?.color ?? const Color(0xFF9E9E9E);
  }

  /// Returns DiseaseInfo metadata for a class ID.
  static DiseaseInfo? getInfo(int classId) {
    return classes[classId];
  }

  /// List of all user-facing supported class names.
  static List<String> get allNames =>
      classes.values.map((e) => e.name).toList();

  /// List of internal model class names.
  static List<String> get allModelNames =>
      classes.values.map((e) => e.rawModelName).toList();
}
