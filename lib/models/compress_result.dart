import 'image_item.dart';
import 'compress_settings.dart';

class CompressResult {
  final String id;
  final ImageItem? originalImage;
  final String compressedPath;
  final int originalSize;
  final int compressedSize;
  final double savingsPercent;
  final Duration compressionDuration;
  final CompressSettings settings;
  final DateTime createdAt;
  final bool isFailed;
  final String? errorMessage;
  final bool compressionHelped;
  final bool isFileCompression;

  CompressResult({
    required this.id,
    required this.originalImage,
    required this.compressedPath,
    required this.originalSize,
    required this.compressedSize,
    required this.savingsPercent,
    required this.compressionDuration,
    required this.settings,
    DateTime? createdAt,
    this.isFailed = false,
    this.errorMessage,
    this.compressionHelped = true,
    this.isFileCompression = false,
  }) : createdAt = createdAt ?? DateTime.now();

  CompressResult.failed({
    required ImageItem originalImage,
    this.errorMessage,
  })  : id = DateTime.now().millisecondsSinceEpoch.toString(),
        originalImage = originalImage,
        compressedPath = '',
        originalSize = originalImage.size,
        compressedSize = 0,
        savingsPercent = 0,
        compressionDuration = Duration.zero,
        settings = CompressSettings(),
        createdAt = DateTime.now(),
        isFailed = true,           // ✅ comma, not semicolon
        compressionHelped = false,
        isFileCompression = false;

  String get savedSpace {
    final saved = originalSize - compressedSize;
    if (saved <= 0) return '0 B';
    if (saved < 1024) return '$saved B';
    if (saved < 1024 * 1024) return '${(saved / 1024).toStringAsFixed(1)} KB';
    return '${(saved / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}