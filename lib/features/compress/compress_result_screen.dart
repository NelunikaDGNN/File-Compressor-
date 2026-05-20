import 'dart:io';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:saver_gallery/saver_gallery.dart';
import '../../models/compress_result.dart';
import '../../models/compress_settings.dart';
import '../../services/compression_service.dart';
import '../../widgets/before_after_slider.dart';
import '../../widgets/savings_badge.dart';

class CompressionResultScreen extends StatefulWidget {
  final List<CompressResult> results;
  final CompressSettings settings;
  // Optional: file compression result
  final FileCompressResult? fileResult;

  const CompressionResultScreen({
    super.key,
    required this.results,
    required this.settings,
    this.fileResult,
  });

  @override
  State<CompressionResultScreen> createState() =>
      _CompressionResultScreenState();
}

class _CompressionResultScreenState extends State<CompressionResultScreen> {
  int _currentIndex = 0;

  List<CompressResult> get _successfulResults =>
      widget.results.where((r) => !r.isFailed).toList();

  @override
  Widget build(BuildContext context) {
    // ── File compression result view ──
    if (widget.fileResult != null) {
      return _buildFileResultScreen(widget.fileResult!);
    }

    final successfulResults = _successfulResults;

    if (successfulResults.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Compression Failed')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              const Text('No images were compressed successfully'),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Go Back'),
              ),
            ],
          ),
        ),
      );
    }

    final result = successfulResults[_currentIndex];

    return Scaffold(
      appBar: AppBar(
        title:
            Text('Result ${_currentIndex + 1}/${successfulResults.length}'),
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
        actions: [
          IconButton(
            icon: const Icon(Icons.share),
            onPressed: () => _shareResult(result),
          ),
          IconButton(
            icon: const Icon(Icons.save_alt),
            onPressed: () => _saveToGallery(result),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: PageView.builder(
              itemCount: successfulResults.length,
              onPageChanged: (index) => setState(() => _currentIndex = index),
              itemBuilder: (context, index) {
                final r = successfulResults[index];
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      // ⚠️ No savings warning
                      if (r.compressionHelped == false)
                        _buildNoSavingsWarning(r),

                      // Before/After Slider
                      Card(
                        elevation: 4,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: BeforeAfterSlider(
                            beforeImage: File(r.originalImage!.path),
                            afterImage: File(r.compressedPath),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Size cards
                      Row(
                        children: [
                          Expanded(
                            child: _buildStatCard(
                              'Original',
                              CompressionService.formatFileSize(r.originalSize),
                              Icons.photo_library,
                              Colors.blue,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildStatCard(
                              'Compressed',
                              CompressionService.formatFileSize(
                                  r.compressedSize),
                              Icons.compress,
                              r.compressionHelped == false
                                  ? Colors.orange
                                  : Colors.green,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Savings badge — only if compression helped
                      if (r.compressionHelped != false)
                        SavingsBadge(
                            savingsPercent: r.savingsPercent, size: 80),
                      if (r.compressionHelped != false)
                        const SizedBox(height: 16),

                      // Details card
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            children: [
                              _buildInfoRow(
                                'Space Saved',
                                r.compressionHelped == false
                                    ? 'None (original kept)'
                                    : r.savedSpace,
                                Icons.save,
                              ),
                              const Divider(),
                              _buildInfoRow(
                                'Reduction',
                                '${r.savingsPercent.toStringAsFixed(1)}%',
                                Icons.trending_down,
                              ),
                              const Divider(),
                              _buildInfoRow(
                                'Quality Used',
                                '${r.settings.quality}%',
                                Icons.high_quality,
                              ),
                              const Divider(),
                              _buildInfoRow(
                                'Format',
                                r.settings.outputFormat
                                    .toString()
                                    .split('.')
                                    .last
                                    .toUpperCase(),
                                Icons.image,
                              ),
                              if (r.settings.resizeEnabled) ...[
                                const Divider(),
                                _buildInfoRow(
                                  'Resized To',
                                  '${r.settings.maxWidth}×${r.settings.maxHeight}',
                                  Icons.aspect_ratio,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),

                      // Tips if no savings
                      if (r.compressionHelped == false)
                        _buildCompressionTips(r),
                    ],
                  ),
                );
              },
            ),
          ),
          _buildActionButtons(),
        ],
      ),
    );
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // File result screen
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  Widget _buildFileResultScreen(FileCompressResult r) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('File Compression Result'),
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
        actions: [
          IconButton(
            icon: const Icon(Icons.share),
            onPressed: () async {
              await Share.shareXFiles([XFile(r.compressedPath)],
                  text: 'Compressed file');
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            if (!r.compressionHelped) _buildFileNoSavingsWarning(),

            // File icon
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  const Icon(Icons.insert_drive_file, size: 80),
                  const SizedBox(height: 12),
                  Text(
                    r.fileName,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Size cards
            Row(
              children: [
                Expanded(
                  child: _buildStatCard(
                    'Original',
                    CompressionService.formatFileSize(r.originalSize),
                    Icons.folder,
                    Colors.blue,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildStatCard(
                    'Compressed',
                    CompressionService.formatFileSize(r.compressedSize),
                    Icons.compress,
                    r.compressionHelped ? Colors.green : Colors.orange,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            if (r.compressionHelped)
              SavingsBadge(savingsPercent: r.savingsPercent, size: 80),
            const SizedBox(height: 16),

            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    _buildInfoRow('Space Saved',
                        r.compressionHelped ? r.savedSpace : 'None', Icons.save),
                    const Divider(),
                    _buildInfoRow('Reduction',
                        '${r.savingsPercent.toStringAsFixed(1)}%', Icons.trending_down),
                    const Divider(),
                    _buildInfoRow('Output Format', '.gz (GZip)', Icons.archive),
                    const Divider(),
                    _buildInfoRow('Time Taken',
                        '${r.duration.inMilliseconds}ms', Icons.timer),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () async {
                  await Share.shareXFiles([XFile(r.compressedPath)],
                      text: 'Compressed with ImageCompressor');
                  _showSnackBar('Sharing file...');
                },
                icon: const Icon(Icons.share),
                label: const Text('Share Compressed File'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () =>
                    Navigator.popUntil(context, (route) => route.isFirst),
                icon: const Icon(Icons.home),
                label: const Text('Home'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // Widgets
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  Widget _buildNoSavingsWarning(CompressResult r) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.shade300),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded,
              color: Colors.orange, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'No size reduction achieved',
                  style: TextStyle(
                      fontWeight: FontWeight.bold, color: Colors.orange),
                ),
                const SizedBox(height: 4),
                Text(
                  'This image was already well-compressed. Original file was kept. '
                  'Try lowering quality or switching to JPEG format.',
                  style: TextStyle(fontSize: 12, color: Colors.orange.shade800),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFileNoSavingsWarning() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.shade300),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded,
              color: Colors.orange, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'This file type doesn\'t compress well with GZip. '
              'Already-compressed files (ZIP, MP4, MP3) rarely shrink further.',
              style: TextStyle(fontSize: 12, color: Colors.orange.shade800),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompressionTips(CompressResult r) {
    final isJpeg =
        r.settings.outputFormat == OutputFormat.jpeg;
    final isPng = r.settings.outputFormat == OutputFormat.png;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.lightbulb_outline, color: Colors.blue, size: 20),
              SizedBox(width: 8),
              Text('Tips to reduce size',
                  style: TextStyle(
                      fontWeight: FontWeight.bold, color: Colors.blue)),
            ],
          ),
          const SizedBox(height: 8),
          if (isPng)
            const _TipRow('Switch format to JPEG — PNG is lossless and always larger'),
          if (!isJpeg)
            const _TipRow('JPEG gives the best compression for photos'),
          if (r.settings.quality > 60)
            const _TipRow('Lower quality below 60% for stronger compression'),
          const _TipRow('Enable resize to reduce pixel dimensions'),
          const _TipRow('Use "Target Size" mode to hit an exact file size'),
        ],
      ),
    );
  }

  Widget _buildStatCard(
      String title, String value, IconData icon, Color color) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: 8),
            Text(value,
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold)),
            Text(title,
                style: TextStyle(fontSize: 12, color: Colors.grey[600])),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value, IconData icon) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 20, color: Colors.grey[600]),
          const SizedBox(width: 12),
          Expanded(child: Text(label)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _buildActionButtons() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.1),
              blurRadius: 4,
              offset: const Offset(0, -2)),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () =>
                  Navigator.popUntil(context, (route) => route.isFirst),
              icon: const Icon(Icons.home),
              label: const Text('Home'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ElevatedButton.icon(
              onPressed: _saveAllToGallery,
              icon: const Icon(Icons.save_alt),
              label: const Text('Save All'),
            ),
          ),
        ],
      ),
    );
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // Actions
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  Future<void> _shareResult(CompressResult result) async {
    try {
      await Share.shareXFiles(
        [XFile(result.compressedPath)],
        text: result.compressionHelped == false
            ? 'Original image (compression had no effect)'
            : 'Compressed image — ${result.savingsPercent.toStringAsFixed(1)}% smaller!',
      );
    } catch (e) {
      _showSnackBar('Error sharing: $e');
    }
  }

  Future<void> _saveToGallery(CompressResult result) async {
    try {
      final res = await SaverGallery.saveFile(
        filePath: result.compressedPath,
        fileName: result.compressedPath.split('/').last,
        androidRelativePath: 'Pictures/ImageCompressor',
        skipIfExists: false,
      );
      _showSnackBar(res.isSuccess ? 'Saved to gallery' : 'Failed to save');
    } catch (e) {
      _showSnackBar('Error saving: $e');
    }
  }

  Future<void> _saveAllToGallery() async {
    int saved = 0;
    for (final result in _successfulResults) {
      try {
        final res = await SaverGallery.saveFile(
          filePath: result.compressedPath,
          fileName: result.compressedPath.split('/').last,
          androidRelativePath: 'Pictures/ImageCompressor',
          skipIfExists: false,
        );
        if (res.isSuccess) saved++;
      } catch (e) {
        debugPrint('Error saving: $e');
      }
    }
    _showSnackBar('Saved $saved/${_successfulResults.length} images');
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }
}

class _TipRow extends StatelessWidget {
  final String tip;
  const _TipRow(this.tip);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('• ', style: TextStyle(color: Colors.blue)),
          Expanded(
              child: Text(tip,
                  style:
                      const TextStyle(fontSize: 12, color: Colors.black87))),
        ],
      ),
    );
  }
}