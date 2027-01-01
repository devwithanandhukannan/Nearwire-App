// Shown once, the first time the app is opened.

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../app.dart';
import '../folder3d.dart';
import '../motion.dart';
import '../theme.dart';
import '../ui.dart';
import 'settings_page.dart';

class SetupPage extends StatefulWidget {
  const SetupPage(this.app, {super.key});
  final App app;

  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  int _step = 0;

  App get app => widget.app;

  Future<void> _next() async {
    // Leaving a text field saves it.
    FocusScope.of(context).unfocus();
    if (_step < 2) return setState(() => _step++);
    if (app.settings.notify) await app.services.requestNotifications();
    await app.services.setBackground(app.settings.background);
    app.change((s) => s.setupDone = true);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final (title, note) = switch (_step) {
      0 => (
        'Welcome to NearWire',
        'Send files straight to devices near you. Encrypted, with no account '
            'and no cloud.',
      ),
      1 => ('Who are you?', 'This is what people nearby will see.'),
      _ => ('Where should files go?', 'You can change all of this later.'),
    };
    final body = switch (_step) {
      0 => const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: Folder3d(open: true, width: 240)),
      ),
      1 => Panel(child: ProfileEditor(app, key: ValueKey(app.model.name))),
      _ => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Panel(child: FolderPicker(app)),
          const SizedBox(height: 12),
          Panel(child: Toggles(app)),
        ],
      ),
    };
    return ColoredBox(
      color: p.background,
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                children: [
                  Expanded(
                    child: Swap(
                      fill: true,
                      child: Center(
                        key: ValueKey(_step),
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Center(
                                child: Logo(size: 56),
                              ).animate().scaleXY(
                                begin: 0.7,
                                curve: spring,
                                duration: slow,
                              ),
                              const SizedBox(height: 18),
                              Text(
                                title,
                                textAlign: TextAlign.center,
                                style: type(28, p.text, 700),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                note,
                                textAlign: TextAlign.center,
                                style: type(15, p.muted),
                              ),
                              const SizedBox(height: 22),
                              body,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < 3; i++)
                        AnimatedContainer(
                          duration: gentle,
                          curve: spring,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: i == _step ? 22 : 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: i == _step ? p.accent : p.soft,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      if (_step > 0) ...[
                        Button(
                          'Back',
                          tone: Tone.tonal,
                          onTap: () => setState(() => _step--),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: Button(
                          _step == 2 ? 'Start using NearWire' : 'Continue',
                          onTap: app.model.name == null ? null : _next,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
