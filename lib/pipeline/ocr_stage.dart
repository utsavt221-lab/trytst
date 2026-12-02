import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';

import 'types.dart';

Future<OcrDoc> runOcr(Prepared p) async {
  final cache = await getTemporaryDirectory();
  final dir = await cache.createTemp('upi-ocr-');
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final file = File('${dir.path}/frame.jpg');
    await file.writeAsBytes(p.jpeg);
    final result = await recognizer.processImage(
      InputImage.fromFilePath(file.path),
    );

    return OcrDoc([
      for (final block in result.blocks)
        for (final line in block.lines)
          OcrLine(
            line.text,
            line.boundingBox.left / p.width,
            line.boundingBox.top / p.height,
            line.boundingBox.width / p.width,
            line.boundingBox.height / p.height,
          ),
    ]);
  } finally {
    await Future.wait<void>([dir.delete(recursive: true), recognizer.close()]);
  }
}
