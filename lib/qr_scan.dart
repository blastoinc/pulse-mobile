import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'labels.dart';

const qrScanChannel = MethodChannel('dev.blasto.pulse_mobile/qr');

typedef ScanQr = Future<String?> Function(BuildContext context);

bool get _nativeScanner =>
    !kIsWeb && (Platform.isIOS || Platform.isAndroid);

/// Opens the camera scanner when the device can, then the paste fallback.
Future<String?> scanQrCode(BuildContext context) async {
  if (_nativeScanner) {
    try {
      final scanned = await qrScanChannel.invokeMethod<String>('scan');
      if (scanned != null && scanned.trim().isNotEmpty) return scanned.trim();
    } on MissingPluginException {
      // Tests and desktops paste the URI instead of opening a camera.
    } on PlatformException {
      // A denied or missing camera still leaves the paste field.
    }
  }
  if (!context.mounted) return null;
  return pasteQrCode(context);
}

Future<String?> pasteQrCode(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => const _PasteQrSheet(),
  );
}

class _PasteQrSheet extends StatefulWidget {
  const _PasteQrSheet();
  @override
  State<_PasteQrSheet> createState() => _PasteQrSheetState();
}

class _PasteQrSheetState extends State<_PasteQrSheet> {
  final controller = TextEditingController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l.scanQrCode, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(l.scanQrHint),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('qrUri'),
            controller: controller,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: InputDecoration(labelText: l.qrUri),
          ),
          const SizedBox(height: 12),
          FilledButton(
            key: const ValueKey('qrPasteSubmit'),
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: Text(l.qrContinue),
          ),
        ],
      ),
    );
  }
}

Future<bool> confirmQrApprove(BuildContext context, String host) async {
  final l = context.l10n;
  final approved = await showModalBottomSheet<bool>(
    context: context,
    builder: (sheet) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l.qrApproveTitle, style: Theme.of(sheet).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(l.qrApproveBody(host)),
          const SizedBox(height: 16),
          FilledButton(
            key: const ValueKey('qrApprove'),
            onPressed: () => Navigator.pop(sheet, true),
            child: Text(l.qrApprove),
          ),
          TextButton(
            onPressed: () => Navigator.pop(sheet, false),
            child: Text(l.cancel),
          ),
        ],
      ),
    ),
  );
  return approved == true;
}
