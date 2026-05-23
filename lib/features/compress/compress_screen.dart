import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../models/image_item.dart';
import '../../models/compress_settings.dart';
import '../../services/compression_service.dart';
import '../../features/settings/settings_screen.dart';
import 'compress_result_screen.dart';

enum CompressMode { single, batch }

// ✅ MethodChannel for native Android file picker
const _filePickerChannel = MethodChannel('com.imagecompressor/file_picker');

class CompressScreen extends ConsumerStatefulWidget {
  final CompressMode mode;
  final int initialTab;

  const CompressScreen({
    super.key,
    required this.mode,
    this.initialTab = 0,
  });

  @override
  ConsumerState<CompressScreen> createState() => _CompressScreenState();
}

class _CompressScreenState extends ConsumerState<CompressScreen>
    with SingleTickerProviderStateMixin {
  final ImagePicker _picker = ImagePicker();
  late TabController _tabController;

  // Image selection
  ImageItem? _selectedImage;
  List<ImageItem> _selectedImages = [];
  bool _isImageSelected = false;

  // File selection
  String? _selectedFilePath;
  String? _selectedFileName;
  int _selectedFileSize = 0;

  // Compression settings
  int _quality = 85;
  OutputFormat _format = OutputFormat.jpeg;
  bool _resizeEnabled = false;
  final TextEditingController _widthController =
      TextEditingController(text: '1920');
  final TextEditingController _heightController =
      TextEditingController(text: '1920');
  double _resizePercentage = 50;
  bool _lockAspectRatio = true;
  CompressionMode _compressionMode = CompressionMode.quality;
  int _targetSizeKB = 500;
  bool _enableAISmartCompress = false;
  bool _preserveFaces = true;
  bool _preserveText = true;

  // UI state
  bool _isLoading = false;
  String? _estimatedSize;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final defaults = ref.read(defaultSettingsProvider);
      setState(() {
        _quality = defaults.quality;
        _format = defaults.outputFormat;
        _resizeEnabled = defaults.resizeEnabled;
        _lockAspectRatio = defaults.lockAspectRatio;
      });
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _widthController.dispose();
    _heightController.dispose();
    super.dispose();
  }

  // ─── Image picking ───────────────────────────────────────────────

  Future<void> _pickImage() async {
    try {
      setState(() => _isLoading = true);
      final XFile? image = await _picker.pickImage(source: ImageSource.gallery);
      if (image != null) {
        final size = await File(image.path).length();
        setState(() {
          _selectedImage = ImageItem(
            id: DateTime.now().toString(),
            path: image.path,
            name: image.name,
            size: size,
          );
          _isImageSelected = true;
        });
        _updateEstimatedSize();
      }
    } catch (e) {
      _showError('Failed to pick image: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _pickMultipleImages() async {
    try {
      setState(() => _isLoading = true);
      final List<XFile> images = await _picker.pickMultiImage();
      if (images.isNotEmpty) {
        final List<ImageItem> items = [];
        for (final image in images) {
          final size = await File(image.path).length();
          items.add(ImageItem(
            id: DateTime.now().toString() + image.path,
            path: image.path,
            name: image.name,
            size: size,
          ));
        }
        setState(() {
          _selectedImages = items;
          _isImageSelected = true;
        });
        _updateEstimatedSize();
      }
    } catch (e) {
      _showError('Failed to pick images: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  // ─── File picking via MethodChannel ─────────────────────────────

  Future<void> _pickFile() async {
    try {
      setState(() => _isLoading = true);

      // ✅ Call native Android file picker via MethodChannel
      final result = await _filePickerChannel.invokeMethod<Map>('pickFile');

      if (result != null) {
        final filePath = result['path'] as String;
        final fileName = result['name'] as String;
        final fileSize = result['size'] as int;

        setState(() {
          _selectedFilePath = filePath;
          _selectedFileName = fileName;
          _selectedFileSize = fileSize;
        });
      }
    } on PlatformException catch (e) {
      if (e.code != 'CANCELLED') {
        _showError('Failed to pick file: ${e.message}');
      }
    } catch (e) {
      _showError('Failed to pick file: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  // ─── Compression ─────────────────────────────────────────────────

  void _updateEstimatedSize() {
    if (!_isImageSelected) return;
    final originalSize = widget.mode == CompressMode.single
        ? _selectedImage!.size
        : _selectedImages.fold<int>(0, (sum, img) => sum + img.size);
    double reductionFactor = _quality / 100.0;
    if (_format == OutputFormat.webp) reductionFactor *= 0.7;
    if (_resizeEnabled) reductionFactor *= 0.5;
    setState(() {
      _estimatedSize = CompressionService.formatFileSize(
          (originalSize * reductionFactor).toInt());
    });
  }

  Future<void> _compressImage() async {
    if (!_isImageSelected) {
      _showError('Please select an image first');
      return;
    }

    final settings = CompressSettings(
      quality: _quality,
      outputFormat: _format,
      resizeEnabled: _resizeEnabled,
      maxWidth: int.tryParse(_widthController.text) ?? 1920,
      maxHeight: int.tryParse(_heightController.text) ?? 1920,
      resizePercentage: _resizePercentage,
      lockAspectRatio: _lockAspectRatio,
      compressionMode: _compressionMode,
      targetSizeKB: _targetSizeKB,
      enableAISmartCompress: _enableAISmartCompress,
      preserveFaces: _preserveFaces,
      preserveText: _preserveText,
    );

    setState(() => _isLoading = true);

    try {
      final compressionService = CompressionService();

      if (widget.mode == CompressMode.single && _selectedImage != null) {
        final result = await compressionService.compressImage(
          image: _selectedImage!,
          settings: settings,
        );
        if (mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (_) => CompressionResultScreen(
                results: [result],
                settings: settings,
              ),
            ),
          );
        }
      } else if (widget.mode == CompressMode.batch &&
          _selectedImages.isNotEmpty) {
        final results = await compressionService.compressMultipleImages(
          images: _selectedImages,
          settings: settings,
        );
        if (mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (_) => CompressionResultScreen(
                results: results,
                settings: settings,
              ),
            ),
          );
        }
      }
    } catch (e) {
      _showError('Compression failed: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _compressFile() async {
    if (_selectedFilePath == null) {
      _showError('Please select a file first');
      return;
    }
    setState(() => _isLoading = true);
    try {
      final result = await CompressionService().compressFile(
        filePath: _selectedFilePath!,
        onProgress: (_) {},
      );
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => CompressionResultScreen(
              results: const [],
              settings: CompressSettings(),
              fileResult: result,
            ),
          ),
        );
      }
    } catch (e) {
      _showError('File compression failed: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ─── Build ───────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.mode == CompressMode.single
            ? 'Compress Image'
            : 'Batch Compress'),
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.image), text: 'Image'),
            Tab(icon: Icon(Icons.insert_drive_file), text: 'File'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Compressing...'),
                ],
              ),
            )
          : TabBarView(
              controller: _tabController,
              children: [
                _buildImageTab(),
                _buildFileTab(),
              ],
            ),
    );
  }

  // ─── Image Tab ───────────────────────────────────────────────────

  Widget _buildImageTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildImageSelectionSection(),
          const SizedBox(height: 24),
          if (_isImageSelected) ...[
            _buildCompressionModeSelector(),
            const SizedBox(height: 16),
            _buildQualitySection(),
            const SizedBox(height: 16),
            _buildFormatSelector(),
            const SizedBox(height: 16),
            _buildResizeSection(),
            const SizedBox(height: 16),
            _buildEstimatedOutputSection(),
            const SizedBox(height: 24),
            _buildCompressImageButton(),
          ],
        ],
      ),
    );
  }

  // ─── File Tab ────────────────────────────────────────────────────

  Widget _buildFileTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Compress Any File',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(
            'Supports PDF, DOCX, TXT, CSV, JSON and more. '
            'Uses GZip compression to reduce file size.',
            style: TextStyle(fontSize: 13, color: Colors.grey[600]),
          ),
          const SizedBox(height: 16),
          _buildSupportedFormatsCard(),
          const SizedBox(height: 20),

          // File picker area
          if (_selectedFilePath == null)
            GestureDetector(
              onTap: _pickFile,
              child: Container(
                height: 180,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.purple.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                      color: Colors.purple.withOpacity(0.3), width: 2),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.upload_file,
                        size: 56, color: Colors.purple[300]),
                    const SizedBox(height: 12),
                    const Text('Tap to pick a file',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text('Any file type supported',
                        style:
                            TextStyle(fontSize: 12, color: Colors.grey[500])),
                  ],
                ),
              ),
            ),

          // Selected file card
          if (_selectedFilePath != null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.purple.withOpacity(0.05),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.purple.withOpacity(0.3)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.purple.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      _getFileIcon(_selectedFileName ?? ''),
                      size: 36,
                      color: Colors.purple,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _selectedFileName ?? '',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 14),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          CompressionService.formatFileSize(_selectedFileSize),
                          style:
                              TextStyle(color: Colors.grey[600], fontSize: 13),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          CompressionService.getFileTypeLabel(
                              _selectedFilePath!),
                          style: TextStyle(
                              color: Colors.purple[400], fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.red),
                    onPressed: () => setState(() {
                      _selectedFilePath = null;
                      _selectedFileName = null;
                      _selectedFileSize = 0;
                    }),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Already compressed warning
            if (_isAlreadyCompressedFormat(_selectedFileName ?? ''))
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded,
                        color: Colors.orange, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'This file type is already compressed. '
                        'GZip may not reduce its size further.',
                        style: TextStyle(
                            fontSize: 12, color: Colors.orange.shade800),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),

            OutlinedButton.icon(
              onPressed: _pickFile,
              icon: const Icon(Icons.swap_horiz),
              label: const Text('Change File'),
            ),
            const SizedBox(height: 20),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _compressFile,
                icon: const Icon(Icons.compress),
                label: const Text('Compress File',
                    style: TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  backgroundColor: Colors.purple,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSupportedFormatsCard() {
    final formats = [
      {'icon': Icons.picture_as_pdf, 'label': 'PDF', 'color': Colors.red},
      {'icon': Icons.description, 'label': 'DOCX', 'color': Colors.blue},
      {'icon': Icons.text_snippet, 'label': 'TXT', 'color': Colors.grey},
      {'icon': Icons.table_chart, 'label': 'CSV', 'color': Colors.green},
      {'icon': Icons.archive, 'label': 'ZIP*', 'color': Colors.orange},
      {'icon': Icons.code, 'label': 'JSON', 'color': Colors.teal},
    ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue.shade100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Best results with:',
              style:
                  TextStyle(fontWeight: FontWeight.bold, color: Colors.blue)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: formats.map((f) {
              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.blue.shade100),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(f['icon'] as IconData,
                        size: 16, color: f['color'] as Color),
                    const SizedBox(width: 4),
                    Text(f['label'] as String,
                        style: const TextStyle(fontSize: 12)),
                  ],
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 8),
          Text(
            '* ZIP, MP4, MP3 are already compressed — minimal gains expected.',
            style: TextStyle(fontSize: 11, color: Colors.blue.shade400),
          ),
        ],
      ),
    );
  }

  IconData _getFileIcon(String fileName) {
    final ext = fileName.split('.').last.toLowerCase();
    switch (ext) {
      case 'pdf': return Icons.picture_as_pdf;
      case 'doc': case 'docx': return Icons.description;
      case 'xls': case 'xlsx': return Icons.table_chart;
      case 'zip': case 'rar': case 'tar': case 'gz': return Icons.archive;
      case 'mp4': case 'mov': case 'avi': return Icons.videocam;
      case 'mp3': case 'aac': case 'wav': return Icons.music_note;
      case 'jpg': case 'jpeg': case 'png': case 'webp': return Icons.image;
      case 'txt': case 'csv': case 'json': return Icons.text_snippet;
      default: return Icons.insert_drive_file;
    }
  }

  bool _isAlreadyCompressedFormat(String fileName) {
    final ext = fileName.split('.').last.toLowerCase();
    return ['zip', 'rar', 'gz', 'mp4', 'mp3', 'aac', 'mov', 'avi', 'jpg', 'jpeg']
        .contains(ext);
  }

  // ─── Image section widgets ───────────────────────────────────────

  Widget _buildImageSelectionSection() {
    if (widget.mode == CompressMode.single) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Select Image',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          if (_selectedImage != null)
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Column(
                children: [
                  ClipRRect(
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(12)),
                    child: Image.file(File(_selectedImage!.path),
                        height: 200,
                        width: double.infinity,
                        fit: BoxFit.cover),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(_selectedImage!.name,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w500),
                              overflow: TextOverflow.ellipsis),
                        ),
                        Text(_selectedImage!.formattedSize,
                            style: TextStyle(color: Colors.grey[600])),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _pickImage,
                    icon: const Icon(Icons.swap_horiz),
                    label: const Text('Change Image'),
                  ),
                ],
              ),
            ),
          if (_selectedImage == null)
            GestureDetector(
              onTap: _pickImage,
              child: Container(
                height: 200,
                decoration: BoxDecoration(
                  color: Colors.grey[200],
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey[300]!),
                ),
                child: const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_photo_alternate, size: 48),
                      SizedBox(height: 8),
                      Text('Tap to select image from gallery'),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    } else {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Select Images',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          if (_selectedImages.isNotEmpty)
            SizedBox(
              height: 120,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: _selectedImages.length,
                itemBuilder: (context, index) {
                  final image = _selectedImages[index];
                  return Container(
                    width: 100,
                    margin: const EdgeInsets.only(right: 12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.grey[300]!),
                    ),
                    child: Column(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(8)),
                            child: Image.file(File(image.path),
                                fit: BoxFit.cover, width: double.infinity),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.all(4),
                          color: Colors.black54,
                          child: Text(image.formattedSize,
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 10)),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          if (_selectedImages.isEmpty)
            GestureDetector(
              onTap: _pickMultipleImages,
              child: Container(
                height: 150,
                decoration: BoxDecoration(
                  color: Colors.grey[200],
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey[300]!),
                ),
                child: const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.grid_view, size: 48),
                      SizedBox(height: 8),
                      Text('Tap to select multiple images'),
                    ],
                  ),
                ),
              ),
            ),
          if (_selectedImages.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('${_selectedImages.length} images selected'),
                  Row(
                    children: [
                      TextButton(
                          onPressed: _pickMultipleImages,
                          child: const Text('Add More')),
                      TextButton(
                        onPressed: () => setState(() {
                          _selectedImages.clear();
                          _isImageSelected = false;
                        }),
                        child: const Text('Clear All',
                            style: TextStyle(color: Colors.red)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      );
    }
  }

  Widget _buildCompressionModeSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Compression Mode',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 8),
        SegmentedButton<CompressionMode>(
          segments: const [
            ButtonSegment(
                value: CompressionMode.quality,
                label: Text('Quality'),
                icon: Icon(Icons.high_quality)),
            ButtonSegment(
                value: CompressionMode.targetSize,
                label: Text('Target Size'),
                icon: Icon(Icons.straighten)),
          ],
          selected: {_compressionMode},
          onSelectionChanged: (s) =>
              setState(() => _compressionMode = s.first),
        ),
        if (_compressionMode == CompressionMode.targetSize)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: TextField(
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Target File Size (KB)',
                border: OutlineInputBorder(),
                suffixText: 'KB',
                helperText: 'App will auto-find best quality',
                prefixIcon: Icon(Icons.straighten),
              ),
              onChanged: (v) {
                if (v.isNotEmpty)
                  setState(() => _targetSizeKB = int.tryParse(v) ?? 500);
              },
            ),
          ),
      ],
    );
  }

  Widget _buildQualitySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Quality (1-100)',
            style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Row(
          children: [
            const Icon(Icons.photo_size_select_small, size: 20),
            Expanded(
              child: Slider(
                value: _quality.toDouble(),
                min: 1,
                max: 100,
                divisions: 99,
                label: '$_quality%',
                onChanged: (v) => setState(() {
                  _quality = v.toInt();
                  _updateEstimatedSize();
                }),
              ),
            ),
            const Icon(Icons.photo_size_select_large, size: 20),
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Smaller file',
                style: TextStyle(fontSize: 12, color: Colors.grey[600])),
            Text('$_quality%',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            Text('Better quality',
                style: TextStyle(fontSize: 12, color: Colors.grey[600])),
          ],
        ),
      ],
    );
  }

  Widget _buildFormatSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Output Format',
            style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        SegmentedButton<OutputFormat>(
          segments: const [
            ButtonSegment(
                value: OutputFormat.jpeg,
                label: Text('JPEG'),
                icon: Icon(Icons.image)),
            ButtonSegment(
                value: OutputFormat.png,
                label: Text('PNG'),
                icon: Icon(Icons.filter)),
            ButtonSegment(
                value: OutputFormat.webp,
                label: Text('WebP'),
                icon: Icon(Icons.web)),
          ],
          selected: {_format},
          onSelectionChanged: (s) => setState(() {
            _format = s.first;
            _updateEstimatedSize();
          }),
        ),
      ],
    );
  }

  Widget _buildResizeSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Resize Image',
                style: TextStyle(fontWeight: FontWeight.bold)),
            Switch(
              value: _resizeEnabled,
              onChanged: (v) => setState(() {
                _resizeEnabled = v;
                _updateEstimatedSize();
              }),
            ),
          ],
        ),
        if (_resizeEnabled) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _widthController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'Width',
                      border: OutlineInputBorder(),
                      suffixText: 'px'),
                  onChanged: (_) => _updateEstimatedSize(),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _heightController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'Height',
                      border: OutlineInputBorder(),
                      suffixText: 'px'),
                  onChanged: (_) => _updateEstimatedSize(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Checkbox(
                value: _lockAspectRatio,
                onChanged: (v) =>
                    setState(() => _lockAspectRatio = v ?? true),
              ),
              const Text('Lock aspect ratio'),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildEstimatedOutputSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.green[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.green[200]!),
      ),
      child: Column(
        children: [
          const Text('Estimated Output Size',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(
            _estimatedSize ?? '---',
            style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: Colors.green),
          ),
        ],
      ),
    );
  }

  Widget _buildCompressImageButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: _compressImage,
        icon: const Icon(Icons.compress),
        label: Text(
          'Compress ${widget.mode == CompressMode.batch ? 'All Images' : 'Image'}',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 16),
          backgroundColor: Colors.blue,
          foregroundColor: Colors.white,
        ),
      ),
    );
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }
}