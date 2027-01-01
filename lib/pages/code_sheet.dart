// Connecting when search can't find the other device: a QR code, a pasted
// code or an address.

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../app.dart';
import '../scan.dart';
import '../theme.dart';
import '../ui.dart';

Future<void> showCodeSheet(BuildContext context, App app) async {
  // A ticket works once, for five minutes, so take a new one each time.
  final ticket = app.model.run('ticket')?['ticket'] as String?;
  final theirs = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Palette.of(context).surface,
    constraints: const BoxConstraints(maxWidth: 460),
    builder: (_) => _CodeSheet(app, ticket),
  );
  if (theirs == null || theirs.trim().isEmpty) return;
  if (!theirs.trim().startsWith('nearwire://')) {
    app.say('That is not a NearWire code');
    return;
  }
  if (app.model.picked.isEmpty) await app.addFiles();
  app.model.sendWithTicket(theirs);
}

class _CodeSheet extends StatefulWidget {
  const _CodeSheet(this.app, this.ticket);
  final App app;
  final String? ticket;

  @override
  State<_CodeSheet> createState() => _CodeSheetState();
}

class _CodeSheetState extends State<_CodeSheet> {
  final _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _use() {
    final text = _input.text.trim();
    if (text.startsWith('nearwire://')) {
      Navigator.pop(context, text);
    } else if (text.isNotEmpty) {
      // Anything else is taken as an address.
      widget.app.model.pairByAddress(text);
      Navigator.pop(context);
    }
  }

  Future<void> _scan() async {
    final text = await Navigator.of(
      context,
    ).push<String>(CupertinoPageRoute(builder: (_) => const Scanner()));
    if (text != null && mounted) Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final address = widget.app.model.address;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        22,
        24,
        22,
        22 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Connect with a code', style: type(22, p.text, 700)),
          const SizedBox(height: 4),
          Text(
            'Both devices still need the same Wi-Fi or hotspot. Show this '
            'only to devices you trust.',
            style: type(13, p.muted),
          ),
          const SizedBox(height: 18),
          Center(
            child: Container(
              width: 220,
              height: 220,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
              ),
              child: widget.ticket == null
                  ? Center(
                      child: Text(
                        'Connect to a network first.',
                        textAlign: TextAlign.center,
                        style: type(13, Colors.black),
                      ),
                    )
                  : QrImageView(data: widget.ticket!, padding: EdgeInsets.zero),
            ),
          ),
          const SizedBox(height: 10),
          if (address != null)
            Text(
              'Your address: $address',
              textAlign: TextAlign.center,
              style: type(12, p.muted),
            ),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            children: [
              if (widget.app.services.canScan)
                Button(
                  'Scan their code',
                  icon: Icons.qr_code_scanner,
                  onTap: _scan,
                ),
              Button(
                'Copy mine',
                tone: Tone.tonal,
                onTap: widget.ticket == null
                    ? null
                    : () {
                        Clipboard.setData(ClipboardData(text: widget.ticket!));
                        widget.app.say('Code copied');
                      },
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _input,
            style: type(15, p.text),
            onSubmitted: (_) => _use(),
            decoration: InputDecoration(
              hintText: 'Paste their code, or type IP:port',
              hintStyle: type(14, p.muted),
              filled: true,
              fillColor: p.soft,
              suffixIcon: IconButton(
                icon: Icon(Icons.arrow_circle_right, color: p.accent),
                onPressed: _use,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
