import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../models/image_item.dart';
import '../../models/compress_settings.dart';
import '../../services/compression_service.dart';
import '../../features/settings/settings_screen.dart';
import 'compress_result_screen.dart';

enum CompressMode { single, batch }

class CompressScreen extends ConsumerStatefulWidget {
  final CompressMode mode;

  const CompressScreen({
    super.key,
    required this.mode,
  });

  @override
  ConsumerState<CompressScreen> createState() => _CompressScreenState();
}

class _CompressScreenState extends ConsumerState<CompressScreen> {
  final ImagePicker _picker = ImagePicker();

  // Image selection
  ImageItem? _selectedImage;
  List<ImageItem> _selectedImages = [];
  bool _isImageSelected = false;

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
    // ✅ Load default settings saved by user in Settings screen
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
    _widthController.dispose();
    _heightController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    try {
      setState(() => _isLoading = true);

      final XFile? image = await _picker.pickImage(source: ImageSource.gallery);

      if (image != null) {
        final file = File(image.path);
        final size = await file.length();
        final imageItem = ImageItem(
          id: DateTime.now().toString(),
          path: image.path,
          name: image.name,
          size: size,
        );

        setState(() {
          _selectedImage = imageItem;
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
          final file = File(image.path);
          final size = await file.length();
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

  void _updateEstimatedSize() {
    if (!_isImageSelected) return;

    final originalSize = widget.mode == CompressMode.single
        ? _selectedImage!.size
        : _selectedImages.fold<int>(0, (sum, img) => sum + img.size);

    double reductionFactor = _quality / 100.0;
    if (_format == OutputFormat.webp) reductionFactor *= 0.7;
    if (_resizeEnabled) reductionFactor *= 0.5;

    final estimatedBytes = originalSize * reductionFactor;

    setState(() {
      _estimatedSize = CompressionService.formatFileSize(estimatedBytes.toInt());
    });
  }

  Future<void> _compress() async {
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

    final compressionService = CompressionService();

    setState(() => _isLoading = true);

    try {
      if (widget.mode == CompressMode.single && _selectedImage != null) {
        final result = await compressionService.compressImage(
          image: _selectedImage!,
          settings: settings,
        );

        if (mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) => CompressionResultScreen(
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
              builder: (context) => CompressionResultScreen(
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.mode == CompressMode.single
            ? 'Compress Image'
            : 'Batch Compress'),
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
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
                    _buildCompressButton(),
                  ],
                ],
              ),
            ),
    );
  }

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
                        Text(_selectedImage!.name,
                            style:
                                const TextStyle(fontWeight: FontWeight.w500)),
                        Text(_selectedImage!.formattedSize,
                            style: TextStyle(color: Colors.grey[600])),
                      ],
                    ),
                  ),
                  // ✅ Allow re-picking image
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
                        child: const Text('Add More'),
                      ),
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _selectedImages.clear();
                            _isImageSelected = false;
                          });
                        },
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
          onSelectionChanged: (Set<CompressionMode> selection) {
            setState(() {
              _compressionMode = selection.first;
            });
          },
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
                prefixIcon: Icon(Icons.tab_rounded),
              ),
              onChanged: (value) {
                if (value.isNotEmpty) {
                  setState(() {
                    _targetSizeKB = int.tryParse(value) ?? 500;
                  });
                }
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
                onChanged: (value) {
                  setState(() {
                    _quality = value.toInt();
                    _updateEstimatedSize();
                  });
                },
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
          onSelectionChanged: (Set<OutputFormat> selection) {
            setState(() {
              _format = selection.first;
              _updateEstimatedSize();
            });
          },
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
              onChanged: (value) {
                setState(() {
                  _resizeEnabled = value;
                  _updateEstimatedSize();
                });
              },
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
                    suffixText: 'px',
                  ),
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
                    suffixText: 'px',
                  ),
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
                onChanged: (value) {
                  setState(() {
                    _lockAspectRatio = value ?? true;
                  });
                },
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

  Widget _buildCompressButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: _compress,
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 16),
          backgroundColor: Colors.blue,
          foregroundColor: Colors.white,
        ),
        child: Text(
          'Compress ${widget.mode == CompressMode.batch ? 'All' : 'Image'}',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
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