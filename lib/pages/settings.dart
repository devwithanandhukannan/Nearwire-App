// Settings: you, saving, alerts, speed, and the devices you have paired.

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart' hide Card;

import '../app.dart';
import '../folder.dart';
import '../icons.dart';
import '../model.dart';
import '../settings.dart';
import '../theme.dart';
import '../ui.dart';
import 'page.dart';
import 'sheets.dart';

/// The name field. It saves when the user leaves it or presses return.
class NameField extends StatefulWidget {
  const NameField(this.app, {super.key, this.center = false});
  final App app;
  final bool center;

  @override
  State<NameField> createState() => _NameFieldState();
}

class _NameFieldState extends State<NameField> {
  late final _name = TextEditingController(text: widget.app.model.name);
  late final FocusNode _focus = FocusNode()
    ..addListener(() {
      if (!_focus.hasFocus) _save();
    });

  void _save() {
    final app = widget.app;
    if (!app.setProfile(name: _name.text)) _name.text = app.model.name ?? '';
  }

  @override
  void didUpdateWidget(NameField old) {
    super.didUpdateWidget(old);
    final name = widget.app.model.name ?? '';
    if (!_focus.hasFocus && _name.text != name) _name.text = name;
  }

  @override
  void dispose() {
    _name.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Field(
    controller: _name,
    focusNode: _focus,
    label: 'Your device name',
    maxLength: 28,
    center: widget.center,
    onSubmitted: (_) => _save(),
  );
}

/// The sixteen icons.
class AvatarGrid extends StatelessWidget {
  const AvatarGrid(this.app, {super.key, required this.ground});
  final App app;

  /// What is behind, for the gap inside the ring.
  final Color ground;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 9.0;
        final cell = ((box.maxWidth - 7 * gap - 12) / 8).clamp(24.0, 76.0);
        return Center(
          child: SizedBox(
            width: cell * 8 + gap * 7 + 12,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Wrap(
                spacing: gap,
                runSpacing: gap + 3,
                children: [
                  for (var i = 0; i < avatars.length; i++)
                    Press(
                      label: avatarNames[i],
                      selected: app.avatar == i,
                      onTap: () => app.setProfile(avatar: i),
                      scale: .86,
                      child: AnimatedContainer(
                        duration: motion(context, quick),
                        width: cell,
                        height: cell,
                        decoration: BoxDecoration(
                          color: p.fill,
                          shape: BoxShape.circle,
                          boxShadow: app.avatar == i
                              ? [
                                  const BoxShadow(color: blue, spreadRadius: 6),
                                  BoxShadow(color: ground, spreadRadius: 3),
                                ]
                              : const [],
                        ),
                        child: Center(child: Emoji(avatars[i], cell * .55)),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Device types as circles, four to a row.
class KindGrid extends StatelessWidget {
  const KindGrid(this.app, {super.key, required this.ground});
  final App app;
  final Color ground;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Column(
      children: [
        for (var row = 0; row < 2; row++)
          Padding(
            padding: EdgeInsets.only(top: row == 0 ? 6 : 12, bottom: 2),
            child: Row(
              children: [
                for (final kind in DeviceKind.values.skip(row * 4).take(4))
                  Expanded(
                    child: Press(
                      label: kind.label,
                      selected: app.kind == kind,
                      onTap: () => app.setProfile(kind: kind),
                      scale: .92,
                      radius: 14,
                      child: Column(
                        children: [
                          AnimatedContainer(
                            duration: motion(context, quick),
                            width: 50,
                            height: 50,
                            decoration: BoxDecoration(
                              color: app.kind == kind ? p.ink : p.fill,
                              shape: BoxShape.circle,
                              boxShadow: app.kind == kind
                                  ? [
                                      const BoxShadow(
                                        color: blue,
                                        spreadRadius: 5,
                                      ),
                                      BoxShadow(color: ground, spreadRadius: 3),
                                    ]
                                  : const [],
                            ),
                            child: Center(
                              child: Ic(
                                glyphFor(kind),
                                size: 21,
                                color: app.kind == kind ? p.onInk : p.ink,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            kind.label,
                            style: type(
                              12,
                              p.ink,
                              app.kind == kind ? 600 : 500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A line with a switch.
class SwitchRow extends StatelessWidget {
  const SwitchRow(this.title, this.note, this.on, this.onChanged, {super.key});
  final String title, note;
  final bool on;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      toggled: on,
      child: Press(
        onTap: () => onChanged(!on),
        scale: .99,
        radius: 14,
        child: Line(title, note, trailing: Toggle(on)),
      ),
    ),
  );
}

class Line extends StatelessWidget {
  const Line(this.title, this.note, {super.key, this.trailing, this.leading});
  final String title, note;
  final Widget? trailing, leading;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 58),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: type(14, p.ink, 600)),
                  if (note.isNotEmpty) Text(note, style: type(12, p.sub)),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 12), trailing!],
          ],
        ),
      ),
    );
  }
}

/// Alerts, vibration and sound, also shown during setup.
class AlertSwitches extends StatelessWidget {
  const AlertSwitches(this.app, {super.key});
  final App app;

  @override
  Widget build(BuildContext context) {
    final s = app.settings;
    return Column(
      children: [
        SwitchRow('Finished alerts', 'Requests always show', s.notify, (
          v,
        ) async {
          app.change((s) => s.notify = v);
          if (v && !await app.services.requestNotifications()) {
            app.say(
              'Notifications are off',
              'Allow them for NearWire in your system settings.',
            );
          }
        }),
        // Only phones can vibrate.
        if (app.services.canVibrate)
          SwitchRow(
            'Vibrate',
            'For requests and finished transfers',
            s.vibrate,
            (v) {
              app.change((s) => s.vibrate = v);
              if (v) unawaited(app.services.vibrate());
            },
          ),
        SwitchRow('Sound', 'A short, soft tone', s.sound, (v) {
          app.change((s) => s.sound = v);
          if (v) unawaited(app.services.chime());
        }),
      ],
    );
  }
}

/// What happens to transfers when the app is not on screen, said plainly.
String backgroundNote() {
  if (Platform.isIOS) {
    return 'iPhone and iPad pause NearWire when you leave it. Keep it open '
        'while files move.';
  }
  if (Platform.isWindows || Platform.isLinux) {
    return 'Transfers carry on while NearWire is minimised. Closing the window '
        'stops them.';
  }
  if (Platform.isMacOS) {
    return 'Transfers carry on while NearWire is minimised or its window is '
        'closed. Quitting stops them.';
  }
  return '';
}

class SettingsPage extends StatelessWidget {
  const SettingsPage(this.app, {super.key});
  final App app;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = app.settings;
    final paired = app.model.paired;
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 22, 4, 8),
      child: Semantics(
        header: true,
        child: Text(text, style: type(13, p.sub, 600)),
      ),
    );
    final note = backgroundNote();
    return PageFrame(
      width: 680,
      children: [
        const TopBar('Settings'),
        Align(
          alignment: Alignment.center,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                heading('You'),
                Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Line(
                        'Name',
                        'How others see you',
                        trailing: SizedBox(width: 180, child: NameField(app)),
                      ),
                      const SizedBox(height: 4),
                      Text('Icon', style: type(14, p.ink, 600)),
                      const SizedBox(height: 6),
                      AvatarGrid(app, ground: p.card),
                      const SizedBox(height: 12),
                      Text('Device type', style: type(14, p.ink, 600)),
                      const SizedBox(height: 6),
                      KindGrid(app, ground: p.card),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
                heading('Saving'),
                Card(
                  child: Column(
                    children: [
                      Press(
                        onTap: () => pickSaveFolder(context, app),
                        scale: .99,
                        radius: 14,
                        child: Line(
                          'Save received files to',
                          app.root,
                          leading: const GlassFolder(
                            width: 45,
                            papers: [Color(0xFF3F7BF6), Color(0xFFD92D26)],
                          ),
                          trailing: Ic(Glyph.chevron, color: p.sub),
                        ),
                      ),
                      SwitchRow(
                        'Sort by type',
                        'Photos, videos and sounds go to their own folders',
                        s.sort,
                        (v) => app.change((s) => s.sort = v),
                      ),
                    ],
                  ),
                ),
                heading('Alerts'),
                Card(
                  child: Column(
                    children: [
                      AlertSwitches(app),
                      if (Platform.isAndroid)
                        SwitchRow(
                          'Stay ready in the background',
                          'Keeps a quiet notice while NearWire listens',
                          s.background,
                          (v) {
                            app.change((s) => s.background = v);
                            unawaited(app.services.setBackground(v));
                          },
                        ),
                      if (note.isNotEmpty) Line('In the background', note),
                    ],
                  ),
                ),
                heading('Speed'),
                Card(
                  child: SwitchRow(
                    'Show speed in Mbps',
                    'Off shows MB/s, which matches file sizes',
                    s.bits,
                    (v) => app.change((s) => s.bits = v),
                  ),
                ),
                if (paired.isNotEmpty) ...[
                  heading('Paired devices'),
                  Card(
                    child: Column(
                      children: [for (final d in paired) _Paired(app, d)],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Paired extends StatelessWidget {
  const _Paired(this.app, this.device);
  final App app;
  final Device device;

  @override
  Widget build(BuildContext context) => Line(
    app.model.displayName(device.name),
    'Connects without asking for a number',
    trailing: Btn(
      'Forget',
      tone: Tone.red,
      onTap: () {
        if (app.link == device.fingerprint) app.link = null;
        app.model.forget(device);
      },
    ),
  );
}
