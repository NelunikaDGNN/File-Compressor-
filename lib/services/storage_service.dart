import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/compress_result.dart';
import '../models/image_item.dart';
import '../models/compress_settings.dart';

class StorageService {
  static const String _historyKey = 'compression_history';

  Future<void> saveCompressionResult(CompressResult result) async {
    final prefs = await SharedPreferences.getInstance();
    final history = await getCompressionHistory();
    history.insert(0, result);
    if (history.length > 100) history.removeLast();
    final jsonList = history.map((r) => _compressResultToJson(r)).toList();
    await prefs.setString(_historyKey, jsonEncode(jsonList));
  }

  Future<List<CompressResult>> getCompressionHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString(_historyKey);
    if (jsonString == null) return [];
    try {
      final List<dynamic> jsonList = jsonDecode(jsonString);
      return jsonList.map((json) => _compressResultFromJson(json)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<void> deleteResult(int index) async {
    final history = await getCompressionHistory();
    if (index < history.length) {
      history.removeAt(index);
      final prefs = await SharedPreferences.getInstance();
      final jsonList = history.map((r) => _compressResultToJson(r)).toList();
      await prefs.setString(_historyKey, jsonEncode(jsonList));
    }
  }

  Future<void> clearAllHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_historyKey);
  }

  Future<int> getTotalSavings() async {
    final history = await getCompressionHistory();
    int total = 0;
    for (final result in history) {
      if (!result.isFailed) {
        total += (result.originalSize - result.compressedSize);
      }
    }
    return total;
  }

  Map<String, dynamic> _compressResultToJson(CompressResult result) {
    return {
      'id': result.id,
      'isFileCompression': result.isFileCompression, // ✅
      'originalImage': result.originalImage == null ? null : {
        'id': result.originalImage?.id,
        'path': result.originalImage?.path,
        'name': result.originalImage?.name,
        'size': result.originalImage?.size,
        'createdAt': result.originalImage?.createdAt.toIso8601String(),
      },
      'compressedPath': result.compressedPath,
      'originalSize': result.originalSize,
      'compressedSize': result.compressedSize,
      'savingsPercent': result.savingsPercent,
      'compressionDuration': result.compressionDuration.inMilliseconds,
      'settings': {
        'quality': result.settings.quality,
        'outputFormat': result.settings.outputFormat.index,
        'resizeEnabled': result.settings.resizeEnabled,
        'maxWidth': result.settings.maxWidth,
        'maxHeight': result.settings.maxHeight,
        'resizePercentage': result.settings.resizePercentage,
        'lockAspectRatio': result.settings.lockAspectRatio,
      },
      'createdAt': result.createdAt.toIso8601String(),
      'isFailed': result.isFailed,
      'errorMessage': result.errorMessage,
      'compressionHelped': result.compressionHelped,
    };
  }

  CompressResult _compressResultFromJson(Map<String, dynamic> json) {
    final isFileCompression = json['isFileCompression'] ?? false;

    // ✅ Handle nullable originalImage safely
    ImageItem? originalImage;
    final originalImageJson = json['originalImage'];
    if (originalImageJson != null) {
      originalImage = ImageItem(
        id: originalImageJson['id'] ?? '',
        path: originalImageJson['path'] ?? '',
        name: originalImageJson['name'] ?? 'Unknown',
        size: originalImageJson['size'] ?? 0,
        createdAt: originalImageJson['createdAt'] != null
            ? DateTime.parse(originalImageJson['createdAt'])
            : DateTime.now(),
      );
    }

    final settingsJson = json['settings'] as Map<String, dynamic>;
    final settings = CompressSettings(
      quality: settingsJson['quality'],
      outputFormat: OutputFormat.values[settingsJson['outputFormat']],
      resizeEnabled: settingsJson['resizeEnabled'],
      maxWidth: settingsJson['maxWidth'],
      maxHeight: settingsJson['maxHeight'],
      resizePercentage: settingsJson['resizePercentage'],
      lockAspectRatio: settingsJson['lockAspectRatio'],
    );

    return CompressResult(
      id: json['id'],
      originalImage: originalImage,
      compressedPath: json['compressedPath'],
      originalSize: json['originalSize'],
      compressedSize: json['compressedSize'],
      savingsPercent: json['savingsPercent'],
      compressionDuration: Duration(milliseconds: json['compressionDuration']),
      settings: settings,
      createdAt: DateTime.parse(json['createdAt']),
      isFailed: json['isFailed'] ?? false,
      errorMessage: json['errorMessage'],
      compressionHelped: json['compressionHelped'] ?? true,
      isFileCompression: isFileCompression,
    );
  }
}