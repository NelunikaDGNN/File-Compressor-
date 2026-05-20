import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import '../models/image_item.dart';
import '../models/compress_settings.dart';
import '../models/compress_result.dart';
import 'storage_service.dart';

class CompressionService {
  Future<CompressResult> compressImage({
    required ImageItem image,
    required CompressSettings settings,
    Function(double progress)? onProgress,
  }) async {
    try {
      final startTime = DateTime.now();
      final originalSize = await File(image.path).length();
      final originalBytes = await File(image.path).readAsBytes();

      onProgress?.call(0.1);

      Uint8List? compressedBytes;

      if (settings.compressionMode == CompressionMode.targetSize) {
        // 🎯 Target size mode — binary search for best quality
        compressedBytes = await _compressToTargetSize(
          originalBytes,
          settings,
          onProgress: onProgress,
        );
      } else if (settings.resizeEnabled) {
        compressedBytes = await _compressWithResize(originalBytes, settings);
      } else {
        compressedBytes = await _compressDirect(originalBytes, settings);
      }

      if (compressedBytes == null) {
        throw Exception('Compression failed');
      }

      onProgress?.call(0.8);

      // ✅ If compressed is bigger than original, use original bytes
      final bool compressionHelped = compressedBytes.length < originalSize;
      final Uint8List finalBytes =
          compressionHelped ? compressedBytes : originalBytes;

      final outputPath = await _saveCompressedFile(
        finalBytes,
        image.path,
        // If compression didn't help and format is PNG (lossless), keep original format
        compressionHelped ? settings.outputFormat : _detectOriginalFormat(image.path),
      );

      final compressedSize = await File(outputPath).length();
      final savingsPercent = compressionHelped
          ? ((originalSize - compressedSize) / originalSize * 100).clamp(0.0, 100.0)
          : 0.0;

      final duration = DateTime.now().difference(startTime);

      final result = CompressResult(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        originalImage: image,
        compressedPath: outputPath,
        originalSize: originalSize,
        compressedSize: compressedSize,
        savingsPercent: savingsPercent,
        compressionDuration: duration,
        settings: settings,
        compressionHelped: compressionHelped,
      );

      await StorageService().saveCompressionResult(result);

      onProgress?.call(1.0);
      return result;
    } catch (e) {
      throw Exception('Compression error: $e');
    }
  }

  /// 🎯 Binary search to hit target file size
  Future<Uint8List?> _compressToTargetSize(
    Uint8List originalBytes,
    CompressSettings settings, {
    Function(double)? onProgress,
  }) async {
    final targetBytes = settings.targetSizeKB * 1024;
    int low = 1;
    int high = 95;
    Uint8List? bestResult;

    for (int i = 0; i < 8; i++) {
      // max 8 iterations
      final mid = (low + high) ~/ 2;
      onProgress?.call(0.1 + (i / 8) * 0.6);

      final result = await FlutterImageCompress.compressWithList(
        originalBytes,
        quality: mid,
        format: _getCompressFormat(settings.outputFormat),
        minWidth: settings.resizeEnabled ? settings.maxWidth : 0,
        minHeight: settings.resizeEnabled ? settings.maxHeight : 0,
      );

      if (result == null) break;

      if (result.length <= targetBytes) {
        bestResult = result;
        low = mid + 1; // try higher quality
      } else {
        high = mid - 1; // too big, reduce quality
      }

      if (low > high) break;
    }

    // If we couldn't hit target, use lowest quality result
    if (bestResult == null) {
      bestResult = await FlutterImageCompress.compressWithList(
        originalBytes,
        quality: 1,
        format: _getCompressFormat(settings.outputFormat),
      );
    }

    return bestResult;
  }

  Future<List<CompressResult>> compressMultipleImages({
    required List<ImageItem> images,
    required CompressSettings settings,
    Function(int current, int total, double progress)? onProgress,
  }) async {
    final List<CompressResult> results = [];
    int completed = 0;

    for (var i = 0; i < images.length; i++) {
      final image = images[i];

      try {
        final result = await compressImage(
          image: image,
          settings: settings,
          onProgress: (progress) {
            final overallProgress = (completed + progress) / images.length;
            onProgress?.call(i + 1, images.length, overallProgress);
          },
        );
        results.add(result);
        completed++;
        onProgress?.call(completed, images.length, completed / images.length);
      } catch (e) {
        results.add(CompressResult.failed(
          originalImage: image,
          errorMessage: e.toString(),
        ));
        completed++;
      }
    }

    return results;
  }

  Future<Uint8List?> _compressWithResize(
    Uint8List originalBytes,
    CompressSettings settings,
  ) async {
    try {
      if (settings.maxWidth > 0 && settings.maxHeight > 0) {
        return await FlutterImageCompress.compressWithList(
          originalBytes,
          quality: settings.quality,
          minWidth: settings.maxWidth,
          minHeight: settings.maxHeight,
          format: _getCompressFormat(settings.outputFormat),
        );
      }
      return await _compressDirect(originalBytes, settings);
    } catch (e) {
      print('Resize compression error: $e');
      return null;
    }
  }

  Future<Uint8List?> _compressDirect(
    Uint8List originalBytes,
    CompressSettings settings,
  ) async {
    try {
      return await FlutterImageCompress.compressWithList(
        originalBytes,
        quality: settings.quality,
        format: _getCompressFormat(settings.outputFormat),
      );
    } catch (e) {
      print('Direct compression error: $e');
      return null;
    }
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // FILE COMPRESSION (zip-based for non-image files)
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  /// Compress any file using dart:io GZip compression
  Future<FileCompressResult> compressFile({
    required String filePath,
    Function(double progress)? onProgress,
  }) async {
    try {
      final startTime = DateTime.now();
      final inputFile = File(filePath);
      final originalSize = await inputFile.length();
      final fileName = path.basename(filePath);

      onProgress?.call(0.1);

      final inputBytes = await inputFile.readAsBytes();

      onProgress?.call(0.4);

      // GZip compress
      final compressedBytes = GZipCodec().encode(inputBytes);

      onProgress?.call(0.8);

      // Save as .gz file
      final directory = await getApplicationDocumentsDirectory();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final outputPath =
          path.join(directory.path, '${fileName}_$timestamp.gz');

      await File(outputPath).writeAsBytes(compressedBytes);

      final compressedSize = await File(outputPath).length();
      final savingsPercent = compressedSize < originalSize
          ? ((originalSize - compressedSize) / originalSize * 100)
              .clamp(0.0, 100.0)
          : 0.0;

      onProgress?.call(1.0);

      return FileCompressResult(
        originalPath: filePath,
        compressedPath: outputPath,
        originalSize: originalSize,
        compressedSize: compressedSize,
        savingsPercent: savingsPercent,
        duration: DateTime.now().difference(startTime),
        compressionHelped: compressedSize < originalSize,
      );
    } catch (e) {
      throw Exception('File compression error: $e');
    }
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // HELPERS
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  OutputFormat _detectOriginalFormat(String filePath) {
    final ext = path.extension(filePath).toLowerCase();
    if (ext == '.png') return OutputFormat.png;
    if (ext == '.webp') return OutputFormat.webp;
    return OutputFormat.jpeg;
  }

  CompressFormat _getCompressFormat(OutputFormat format) {
    switch (format) {
      case OutputFormat.jpeg:
        return CompressFormat.jpeg;
      case OutputFormat.png:
        return CompressFormat.png;
      case OutputFormat.webp:
        return CompressFormat.webp;
    }
  }

  Future<String> _saveCompressedFile(
    Uint8List bytes,
    String originalPath,
    OutputFormat format,
  ) async {
    final directory = await getApplicationDocumentsDirectory();
    final originalName = path.basenameWithoutExtension(originalPath);
    final extension = _getFileExtension(format);
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final fileName = '${originalName}_compressed_$timestamp$extension';
    final filePath = path.join(directory.path, fileName);
    await File(filePath).writeAsBytes(bytes);
    return filePath;
  }

  String _getFileExtension(OutputFormat format) {
    switch (format) {
      case OutputFormat.jpeg:
        return '.jpg';
      case OutputFormat.png:
        return '.png';
      case OutputFormat.webp:
        return '.webp';
    }
  }

  static String formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  /// Returns true if file is a supported image type
  static bool isImageFile(String filePath) {
    final ext = path.extension(filePath).toLowerCase();
    return ['.jpg', '.jpeg', '.png', '.webp', '.heic', '.heif', '.bmp']
        .contains(ext);
  }

  /// Returns file type label for display
  static String getFileTypeLabel(String filePath) {
    final ext = path.extension(filePath).toLowerCase();
    switch (ext) {
      case '.pdf':
        return 'PDF';
      case '.mp4':
      case '.mov':
      case '.avi':
        return 'Video';
      case '.mp3':
      case '.aac':
      case '.wav':
        return 'Audio';
      case '.doc':
      case '.docx':
        return 'Word';
      case '.zip':
      case '.gz':
        return 'Archive';
      default:
        return ext.replaceFirst('.', '').toUpperCase();
    }
  }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// File compression result model
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class FileCompressResult {
  final String originalPath;
  final String compressedPath;
  final int originalSize;
  final int compressedSize;
  final double savingsPercent;
  final Duration duration;
  final bool compressionHelped;

  FileCompressResult({
    required this.originalPath,
    required this.compressedPath,
    required this.originalSize,
    required this.compressedSize,
    required this.savingsPercent,
    required this.duration,
    required this.compressionHelped,
  });

  String get savedSpace {
    final saved = originalSize - compressedSize;
    if (saved <= 0) return '0 B';
    if (saved < 1024) return '$saved B';
    if (saved < 1024 * 1024) return '${(saved / 1024).toStringAsFixed(1)} KB';
    return '${(saved / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String get fileName => originalPath.split('/').last;
}