import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../services/storage_service.dart';
import '../../services/compression_service.dart';
import '../../models/compress_result.dart';
import '../../widgets/savings_badge.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  List<CompressResult> _history = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() => _isLoading = true);
    final history = await StorageService().getCompressionHistory();
    setState(() {
      _history = history;
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Compression History'),
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
        actions: [
          if (_history.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep),
              onPressed: _confirmClearAll,
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _history.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.history, size: 64, color: Colors.grey),
                      SizedBox(height: 16),
                      Text('No compression history yet'),
                      SizedBox(height: 8),
                      Text('Compress an image or file to see it here'),
                    ],
                  ),
                )
              : ListView.builder(
                  itemCount: _history.length,
                  itemBuilder: (context, index) {
                    final item = _history[index];
                    return Dismissible(
                      key: Key(item.id),
                      background: Container(
                        color: Colors.red,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        child: const Icon(Icons.delete, color: Colors.white),
                      ),
                      direction: DismissDirection.endToStart,
                      onDismissed: (_) => _deleteItem(index),
                      child: Card(
                        margin: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        child: ListTile(
                          // ✅ File icon OR image thumbnail
                          leading: item.isFileCompression
                              ? _buildFileIcon(item)
                              : _buildImageThumbnail(item),
                          title: Text(
                            item.originalImage?.name ?? 'Unknown',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Row(
                            children: [
                              // ✅ File badge for file compressions
                              if (item.isFileCompression)
                                Container(
                                  margin: const EdgeInsets.only(right: 6),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.purple.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text('FILE',
                                      style: TextStyle(
                                          fontSize: 10,
                                          color: Colors.purple,
                                          fontWeight: FontWeight.bold)),
                                ),
                              Expanded(
                                child: Text(
                                  '${item.savedSpace} saved • ${_formatDate(item.createdAt)}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          trailing: SavingsBadge(
                            savingsPercent: item.savingsPercent,
                            size: 45,
                            showText: false,
                          ),
                          onTap: () => _showDetailsDialog(item),
                        ),
                      ),
                    );
                  },
                ),
    );
  }

  // ✅ File icon widget
  Widget _buildFileIcon(CompressResult item) {
    final ext = (item.originalImage?.name ?? '').split('.').last.toLowerCase();
    IconData icon;
    Color color;

    switch (ext) {
      case 'pdf':
        icon = Icons.picture_as_pdf;
        color = Colors.red;
        break;
      case 'doc':
      case 'docx':
        icon = Icons.description;
        color = Colors.blue;
        break;
      case 'xls':
      case 'xlsx':
        icon = Icons.table_chart;
        color = Colors.green;
        break;
      case 'zip':
      case 'rar':
      case 'gz':
        icon = Icons.archive;
        color = Colors.orange;
        break;
      case 'mp4':
      case 'mov':
        icon = Icons.videocam;
        color = Colors.purple;
        break;
      case 'mp3':
      case 'aac':
        icon = Icons.music_note;
        color = Colors.pink;
        break;
      default:
        icon = Icons.insert_drive_file;
        color = Colors.grey;
    }

    return Container(
      width: 50,
      height: 50,
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, color: color, size: 28),
    );
  }

  // ✅ Image thumbnail widget
  Widget _buildImageThumbnail(CompressResult item) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.file(
        File(item.originalImage?.path ?? ''),
        width: 50,
        height: 50,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          return Container(
            width: 50,
            height: 50,
            color: Colors.grey[300],
            child: const Icon(Icons.broken_image, size: 30),
          );
        },
      ),
    );
  }

  Future<void> _deleteItem(int index) async {
    await StorageService().deleteResult(index);
    await _loadHistory();
    _showSnackBar('Deleted from history');
  }

  Future<void> _confirmClearAll() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear History'),
        content: const Text(
            'Are you sure you want to delete all compression history?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await StorageService().clearAllHistory();
      await _loadHistory();
      _showSnackBar('History cleared');
    }
  }

  void _showDetailsDialog(CompressResult result) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            if (result.isFileCompression)
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: Icon(Icons.insert_drive_file, color: Colors.purple),
              ),
            Expanded(
              child: Text(
                result.originalImage?.name ?? 'Unknown',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Type: ${result.isFileCompression ? 'File (GZip)' : 'Image'}'),
            const SizedBox(height: 8),
            Text('Original: ${CompressionService.formatFileSize(result.originalSize)}'),
            const SizedBox(height: 8),
            Text('Compressed: ${CompressionService.formatFileSize(result.compressedSize)}'),
            const SizedBox(height: 8),
            Text('Saved: ${result.savedSpace} (${result.savingsPercent.toStringAsFixed(1)}%)'),
            const SizedBox(height: 8),
            Text('Date: ${_formatDateFull(result.createdAt)}'),
            if (!result.isFileCompression) ...[
              const SizedBox(height: 8),
              Text('Quality: ${result.settings.quality}%'),
              Text('Format: ${result.settings.outputFormat.toString().split('.').last.toUpperCase()}'),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);
    if (diff.inDays > 7) return '${date.day}/${date.month}/${date.year}';
    if (diff.inDays > 0) return '${diff.inDays}d ago';
    if (diff.inHours > 0) return '${diff.inHours}h ago';
    return '${diff.inMinutes}m ago';
  }

  String _formatDateFull(DateTime date) {
    return '${date.day}/${date.month}/${date.year} '
        '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 1)),
    );
  }
}