import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../services/storage_service.dart';
import '../../services/compression_service.dart';
import '../../widgets/savings_badge.dart';
import '../../models/compress_result.dart';
import '../compress/compress_screen.dart';
import '../batch/batch_screen.dart';
import '../history/history_screen.dart';
import '../settings/settings_screen.dart';

final storageServiceProvider = Provider((ref) => StorageService());

final totalSavingsProvider = FutureProvider<int>((ref) async {
  final storage = ref.read(storageServiceProvider);
  return storage.getTotalSavings();
});

final recentCompressionsProvider = FutureProvider<List<CompressResult>>((
  ref,
) async {
  final storage = ref.read(storageServiceProvider);
  final history = await storage.getCompressionHistory();
  return history.take(5).toList();
});

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _currentIndex = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
     
      body: [
        const HomeContent(),
        const HistoryScreen(),
        const SettingsScreen(),
      ][_currentIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (index) {
       
          if (index == 0) {
            ref.invalidate(totalSavingsProvider);
            ref.invalidate(recentCompressionsProvider);
          }
          setState(() {
            _currentIndex = index;
          });
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.history), label: 'History'),
          NavigationDestination(icon: Icon(Icons.settings), label: 'Settings'),
        ],
      ),
    );
  }
}

class HomeContent extends ConsumerStatefulWidget {
  const HomeContent({super.key});

  @override
  ConsumerState<HomeContent> createState() => _HomeContentState();
}

class _HomeContentState extends ConsumerState<HomeContent> with RouteAware {
  @override
  void initState() {
    super.initState();
    // ✅ Refresh on first load too
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.invalidate(totalSavingsProvider);
      ref.invalidate(recentCompressionsProvider);
    });
  }

  @override
  Widget build(BuildContext context) {
    final totalSavingsAsync = ref.watch(totalSavingsProvider);
    final recentCompressionsAsync = ref.watch(recentCompressionsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Image Compressor'),
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Total Savings Card
            Card(
              elevation: 4,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    const Text(
                      'Total Space Saved',
                      style: TextStyle(fontSize: 14, color: Colors.grey),
                    ),
                    const SizedBox(height: 8),
                    totalSavingsAsync.when(
                      data: (savings) => Text(
                        CompressionService.formatFileSize(savings),
                        style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: Colors.green,
                        ),
                      ),
                      loading: () => const CircularProgressIndicator(),
                      error: (_, __) => const Text('0 B'),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Lifetime savings from all compressions',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 24),

            // Two Big Action Buttons
            Row(
              children: [
                Expanded(
                  child: _buildActionCard(
                    context,
                    title: 'Compress Single',
                    icon: Icons.image,
                    color: Colors.blue,
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) =>
                              const CompressScreen(mode: CompressMode.single),
                        ),
                      );
                      // ✅ Refresh after returning from compress screen
                      ref.invalidate(totalSavingsProvider);
                      ref.invalidate(recentCompressionsProvider);
                    },
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _buildActionCard(
                    context,
                    title: 'Batch Compress',
                    icon: Icons.grid_view,
                    color: Colors.green,
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const BatchScreen(),
                        ),
                      );
                      // ✅ Refresh after returning from batch screen
                      ref.invalidate(totalSavingsProvider);
                      ref.invalidate(recentCompressionsProvider);
                    },
                  ),
                ),
              ],
            ),

            const SizedBox(height: 32),

            // Recent Compressions
            const Text(
              'Recent Compressions',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),

            recentCompressionsAsync.when(
              data: (compressions) {
                if (compressions.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        children: [
                          Icon(
                            Icons.history,
                            size: 64,
                            color: Colors.grey[400],
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No compressions yet',
                            style: TextStyle(color: Colors.grey[600]),
                          ),
                          const SizedBox(height: 8),
                          ElevatedButton(
                            onPressed: () async {
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => const CompressScreen(
                                    mode: CompressMode.single,
                                  ),
                                ),
                              );
                              ref.invalidate(totalSavingsProvider);
                              ref.invalidate(recentCompressionsProvider);
                            },
                            child: const Text('Compress your first image'),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: compressions.length,
                  itemBuilder: (context, index) {
                    final compression = compressions[index];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: ListTile(
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.file(
                            File(compression.originalImage!.path),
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
                        ),
                        title: Text(
                          compression.originalImage!.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          'Saved ${compression.savedSpace} • ${_formatDate(compression.createdAt)}',
                        ),
                        trailing: SavingsBadge(
                          savingsPercent: compression.savingsPercent,
                          size: 45,
                          showText: false,
                        ),
                      ),
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, __) =>
                  const Center(child: Text('Failed to load history')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionCard(
    BuildContext context, {
    required String title,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 48, color: color),
              ),
              const SizedBox(height: 12),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final difference = now.difference(date);
    if (difference.inDays > 7) return '${date.day}/${date.month}/${date.year}';
    if (difference.inDays > 0) return '${difference.inDays}d ago';
    if (difference.inHours > 0) return '${difference.inHours}h ago';
    return '${difference.inMinutes}m ago';
  }
}
