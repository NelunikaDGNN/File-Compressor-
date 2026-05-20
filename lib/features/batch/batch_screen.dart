import 'package:flutter/material.dart';
import '../compress/compress_screen.dart';

class BatchScreen extends StatelessWidget {
  const BatchScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const CompressScreen(mode: CompressMode.batch);
  }
}