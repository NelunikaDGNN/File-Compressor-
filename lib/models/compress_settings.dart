enum OutputFormat { jpeg, png, webp }
enum ResizeMode { dimensions, percentage }
enum CompressionMode { quality, targetSize, aiSmart }

class CompressSettings {
  final int quality;
  final OutputFormat outputFormat;
  final bool preserveMetadata;
  final bool keepOriginal;
  final bool resizeEnabled;
  final ResizeMode resizeMode;
  final int maxWidth;
  final int maxHeight;
  final double resizePercentage;
  final bool lockAspectRatio;
  final CompressionMode compressionMode;
  final int targetSizeKB;
  final bool enableAISmartCompress;
  final bool preserveFaces;
  final bool preserveText;

  CompressSettings({
    this.quality = 85,
    this.outputFormat = OutputFormat.jpeg,
    this.preserveMetadata = false,
    this.keepOriginal = true,
    this.resizeEnabled = false,
    this.resizeMode = ResizeMode.dimensions,
    this.maxWidth = 1920,
    this.maxHeight = 1920,
    this.resizePercentage = 50.0,
    this.lockAspectRatio = true,
    this.compressionMode = CompressionMode.quality,
    this.targetSizeKB = 500,
    this.enableAISmartCompress = false,
    this.preserveFaces = true,
    this.preserveText = true,
  });

  CompressSettings copyWith({
    int? quality,
    OutputFormat? outputFormat,
    bool? preserveMetadata,
    bool? keepOriginal,
    bool? resizeEnabled,
    ResizeMode? resizeMode,
    int? maxWidth,
    int? maxHeight,
    double? resizePercentage,
    bool? lockAspectRatio,
    CompressionMode? compressionMode,
    int? targetSizeKB,
    bool? enableAISmartCompress,
    bool? preserveFaces,
    bool? preserveText,
  }) {
    return CompressSettings(
      quality: quality ?? this.quality,
      outputFormat: outputFormat ?? this.outputFormat,
      preserveMetadata: preserveMetadata ?? this.preserveMetadata,
      keepOriginal: keepOriginal ?? this.keepOriginal,
      resizeEnabled: resizeEnabled ?? this.resizeEnabled,
      resizeMode: resizeMode ?? this.resizeMode,
      maxWidth: maxWidth ?? this.maxWidth,
      maxHeight: maxHeight ?? this.maxHeight,
      resizePercentage: resizePercentage ?? this.resizePercentage,
      lockAspectRatio: lockAspectRatio ?? this.lockAspectRatio,
      compressionMode: compressionMode ?? this.compressionMode,
      targetSizeKB: targetSizeKB ?? this.targetSizeKB,
      enableAISmartCompress: enableAISmartCompress ?? this.enableAISmartCompress,
      preserveFaces: preserveFaces ?? this.preserveFaces,
      preserveText: preserveText ?? this.preserveText,
    );
  }
}