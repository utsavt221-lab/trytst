import 'dart:io';

import 'package:flutter/services.dart' show PlatformException;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';

import '../checks/basic_checks.dart' show rupeeAmount;
import 'types.dart';

Future<OcrDoc> runOcr(Prepared p) async {
  final cache = await getTemporaryDirectory();
  final dir = await cache.createTemp('upi-ocr-');
  try {
    final file = File('${dir.path}/frame.jpg');
    await file.writeAsBytes(p.jpeg);
    final input = InputImage.fromFilePath(file.path);
    final doc = await _recognize(input, p, TextRecognitionScript.latin);
    if (!Platform.isAndroid || rupeeAmount.hasMatch(doc.text)) return doc;

    // Latin OCR can drop the ₹ glyph. Keep its transcription and supplement
    // it only with explicit currency amounts from the Devanagari recognizer.
    try {
      final retry = await _recognize(
        input,
        p,
        TextRecognitionScript.devanagiri,
      );
      return OcrDoc([
        ...doc.lines,
        for (final line in retry.lines)
          for (final amount in rupeeAmount.allMatches(line.text))
            OcrLine(amount[0]!, line.x, line.y, line.w, line.h),
      ]);
    } on PlatformException {
      return doc;
    }
  } finally {
    await dir.delete(recursive: true);
  }
}

Future<OcrDoc> _recognize(
  InputImage input,
  Prepared p,
  TextRecognitionScript script,
) async {
  final recognizer = TextRecognizer(script: script);
  try {
    final result = await recognizer.processImage(input);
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
    await recognizer.close();
  }
}
