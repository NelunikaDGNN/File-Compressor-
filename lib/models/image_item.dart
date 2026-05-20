import 'dart:io';

class ImageItem {
  final String id;
  final String path;
  final String name;
  final int size;
  final DateTime createdAt;

  ImageItem({
    required this.id,
    required this.path,
    required this.name,
    required this.size,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  File get file => File(path);

  String get formattedSize {
    if (size < 1024) return '$size B';
    if (size < 1024 * 1024) return '${(size / 1024).toStringAsFixed(1)} KB';
    return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}