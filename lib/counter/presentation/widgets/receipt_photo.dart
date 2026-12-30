import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wallet/counter/infrastructure/receipt_image_store.dart';

/// The receipt photo stored as [name]; tapping it opens it full screen.
/// Nothing when the photo isn't on this phone (e.g. a restored backup).
class ReceiptPhoto extends StatefulWidget {
  const ReceiptPhoto({required this.name, this.height = 220, super.key});

  final String name;
  final double height;

  @override
  State<ReceiptPhoto> createState() => _ReceiptPhotoState();
}

class _ReceiptPhotoState extends State<ReceiptPhoto> {
  late final Future<File?> _file =
      context.read<ReceiptImageStore>().find(widget.name);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<File?>(
      future: _file,
      builder: (context, snapshot) {
        final file = snapshot.data;
        if (file == null) return const SizedBox.shrink();
        return ReceiptThumbnail(image: FileImage(file), height: widget.height);
      },
    );
  }
}

/// A receipt [image] that opens full screen, zoomable, when tapped.
class ReceiptThumbnail extends StatelessWidget {
  const ReceiptThumbnail({
    required this.image,
    this.height = 220,
    super.key,
  });

  final ImageProvider image;
  final double height;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (context) => Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              backgroundColor: Colors.black,
              foregroundColor: Colors.white,
            ),
            body: InteractiveViewer(
              maxScale: 6,
              child: Center(child: Image(image: image)),
            ),
          ),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image(
          image: ResizeImage(
            image,
            height: (height * MediaQuery.devicePixelRatioOf(context)).round(),
          ),
          height: height,
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        ),
      ),
    );
  }
}
