import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'checks/basic_checks.dart';
import 'classify/app_classifier.dart';
import 'pipeline/ocr_stage.dart';
import 'pipeline/pipeline.dart';
import 'pipeline/prep.dart';
import 'pipeline/types.dart';

void main() => runApp(const MyApp());

final _pipeline = Pipeline(
  prepare: prepare,
  ocr: runOcr,
  classify: classifyApp,
  checks: runBasicChecks,
);

Future<Uint8List?> _pickScreenshot() async {
  const images = XTypeGroup(
    label: 'Screenshots',
    extensions: ['png', 'jpg', 'jpeg', 'webp'],
    mimeTypes: ['image/png', 'image/jpeg', 'image/webp'],
    uniformTypeIdentifiers: [
      'public.png',
      'public.jpeg',
      'org.webmproject.webp',
    ],
  );
  final file = await openFile(acceptedTypeGroups: [images]);
  return file?.readAsBytes();
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      title: 'UPI Screenshot Detector',
      debugShowCheckedModeBanner: false,
      home: ScreenshotDetectorPage(),
    );
  }
}

class ScreenshotDetectorPage extends StatefulWidget {
  const ScreenshotDetectorPage({
    super.key,
    this.pickScreenshot = _pickScreenshot,
    this.pipeline,
  });

  final Future<Uint8List?> Function() pickScreenshot;
  final Pipeline? pipeline;

  @override
  State<ScreenshotDetectorPage> createState() => _ScreenshotDetectorPageState();
}

class _ScreenshotDetectorPageState extends State<ScreenshotDetectorPage> {
  bool _busy = false;
  String? _error;
  Verdict? _verdict;

  Future<void> _scanSample(String assetPath) => _scan(() async {
    final data = await rootBundle.load(assetPath);
    return Uint8List.sublistView(data);
  });

  Future<void> _scan(Future<Uint8List?> Function() load) async {
    if (_busy) return;
    setState(() => _busy = true);

    try {
      final bytes = await load();
      if (bytes == null || !mounted) return;

      final verdict = await (widget.pipeline ?? _pipeline).run(bytes);
      if (!mounted) return;
      setState(() {
        _verdict = verdict;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _verdict = null;
        _error = error is FormatException
            ? 'This image could not be read. Choose a PNG, JPEG, or WebP screenshot.'
            : 'Could not check this screenshot. Please try again.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canScan =
        widget.pipeline != null ||
        (!kIsWeb &&
            (defaultTargetPlatform == TargetPlatform.android ||
                defaultTargetPlatform == TargetPlatform.iOS));
    return Scaffold(
      appBar: AppBar(title: const Text('UPI Screenshot Detector')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: canScan
              ? [
                  const Text(
                    'Choose a payment screenshot to check its app, amount, and completion status.',
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      FilledButton(
                        onPressed: _busy
                            ? null
                            : () => _scan(widget.pickScreenshot),
                        child: const Text('Choose screenshot'),
                      ),
                      for (final (name, asset) in const [
                        ('Google Pay', 'test_images/gpay_sample.jpeg'),
                        ('Paytm', 'test_images/paytm_sample.jpeg'),
                        ('PhonePe', 'test_images/phonepe_sample.jpeg'),
                      ])
                        OutlinedButton(
                          onPressed: _busy ? null : () => _scanSample(asset),
                          child: Text('Try $name sample'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  if (_busy)
                    const LinearProgressIndicator(
                      semanticsLabel: 'Checking screenshot',
                    )
                  else if (_error case final message?)
                    Semantics(liveRegion: true, child: Text(message))
                  else if (_verdict case final verdict?)
                    _VerdictDetails(verdict: verdict),
                ]
              : const [
                  Text('Open the Android or iOS app to scan a screenshot.'),
                ],
        ),
      ),
    );
  }
}

class _VerdictDetails extends StatelessWidget {
  const _VerdictDetails({required this.verdict});

  final Verdict verdict;

  @override
  Widget build(BuildContext context) {
    final title = switch (verdict.label) {
      Label.real => 'Basic checks passed',
      Label.suspicious => 'Suspicious screenshot',
      Label.retake => 'Retake the screenshot',
    };
    final appName = switch (verdict.app) {
      'gpay' => 'Google Pay',
      'phonepe' => 'PhonePe',
      'paytm' => 'Paytm',
      _ => null,
    };
    final details = {
      ...verdict.reasons,
      for (final check in verdict.checks) check.reason,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          liveRegion: true,
          child: Text(title, style: Theme.of(context).textTheme.headlineSmall),
        ),
        if (appName != null) Text('Detected app · $appName'),
        const SizedBox(height: 12),
        for (final reason in details) Text(reason),
        if (verdict.label == Label.real)
          const Text('Confirm receipt in your bank or payment app.'),
        if (verdict.extractedText.trim().isNotEmpty)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Extracted text'),
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: SelectableText(verdict.extractedText),
              ),
            ],
          ),
      ],
    );
  }
}
