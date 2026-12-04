import 'dart:typed_data';

class PickedPdf {
  const PickedPdf({required this.name, required this.bytes});
  final String name;
  final Uint8List bytes;
}

Future<PickedPdf?> pickPdfFile() async => null;
