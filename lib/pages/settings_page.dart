import 'package:flutter/material.dart';

import '../app.dart';
import '../motion.dart';
import '../settings.dart';
import '../theme.dart';
import '../ui.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage(this.app, {super.key, required this.wide});
  final App app;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = app.settings;
    final model = app.model;
    final side = wide ? 32.0 : 18.0;
    final paired = model.devices.where((d) => d.paired).toList();
    return ListView(
      padding: EdgeInsets.fromLTRB(side, wide ? 28 : 12, side, app.dockSpace),
      children: [
        const Heading('Settings'),
        const SizedBox(height: 18),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _group(context, 'You', [
                  ProfileEditor(app, key: ValueKey(model.name)),
                ]),
                _group(context, 'Save received files to', [FolderPicker(app)]),
                _group(context, 'Appearance', [
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final a in Appearance.values)
                        Choice(
                          switch (a) {
                            Appearance.system => 'Automatic',
                            Appearance.light => 'Light',
                            Appearance.dark => 'Matte black',
                          },
                          selected: s.appearance == a,
                          onTap: () => app.change((s) => s.appearance = a),
                        ),
                    ],
                  ),
                ]),
                _group(context, 'Alerts', [Toggles(app)]),
                _group(context, 'Paired devices', [
                  if (paired.isEmpty)
                    Text('None yet.', style: type(14, p.muted)),
                  for (final d in paired)
                    Row(
                      children: [
                        Avatar(d.avatar, name: d.name, size: 34),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(d.name, style: type(14, p.text, 500)),
                        ),
                        Button(
                          'Forget',
                          tone: Tone.danger,
                          small: true,
                          onTap: () => model.forget(d),
                        ),
                      ],
                    ),
                ]),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    'Files go directly between your devices, encrypted. '
                    'No account, no cloud, no tracking.',
                    textAlign: TextAlign.center,
                    style: type(12, p.muted),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _group(BuildContext context, String title, List<Widget> children) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: type(15, p.text, 700)),
            const SizedBox(height: 14),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Name and picture, used in setup and in settings.
class ProfileEditor extends StatefulWidget {
  const ProfileEditor(this.app, {super.key});
  final App app;

  @override
  State<ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<ProfileEditor> {
  late final _name = TextEditingController(text: widget.app.model.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save([int? Function(int?)? picture]) {
    final model = widget.app.model;
    final name = _name.text.trim();
    final avatar = picture == null ? model.avatar : picture(model.avatar);
    if (name.isEmpty || (name == model.name && avatar == model.avatar)) return;
    widget.app.setProfile(name, avatar);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final chosen = widget.app.model.avatar;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Focus(
          // Leaving the field saves it.
          onFocusChange: (focused) {
            if (!focused) _save();
          },
          child: TextField(
            controller: _name,
            maxLength: 32,
            textInputAction: TextInputAction.done,
            style: type(16, p.text, 600),
            onSubmitted: (_) => _save(),
            decoration: InputDecoration(
              hintText: 'Your name',
              hintStyle: type(16, p.muted),
              counterText: '',
              filled: true,
              fillColor: p.soft,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var i = 0; i < avatars.length; i++)
              Press(
                // Tapping the chosen one again removes it.
                onTap: () => _save((now) => now == i ? null : i),
                scale: 0.85,
                child: Avatar(i, size: 46, ring: chosen == i ? p.accent : null),
              ),
          ],
        ),
      ],
    );
  }
}

class FolderPicker extends StatefulWidget {
  const FolderPicker(this.app, {super.key});
  final App app;

  @override
  State<FolderPicker> createState() => _FolderPickerState();
}

class _FolderPickerState extends State<FolderPicker> {
  late final _choices = widget.app.services.saveChoices();

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final app = widget.app;
    final current = app.model.saveTo ?? '';
    return FutureBuilder<Map<String, String>>(
      future: _choices,
      builder: (context, snapshot) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.folder_rounded, color: p.accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  current.replaceFirst('/storage/emulated/0/', ''),
                  style: type(13, p.text, 500),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in (snapshot.data ?? const {}).entries)
                Choice(
                  entry.key,
                  selected: current == entry.value,
                  onTap: () => app.useFolder(entry.value),
                ),
              if (app.services.desktop)
                Button(
                  'Choose folder…',
                  tone: Tone.tonal,
                  small: true,
                  onTap: () async {
                    final folder = await app.services.pickFolder();
                    if (folder != null) await app.useFolder(folder);
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class Toggles extends StatelessWidget {
  const Toggles(this.app, {super.key});
  final App app;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = app.settings;
    Widget row(
      String title,
      String note,
      bool value,
      ValueChanged<bool> onChanged,
    ) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: type(14, p.text, 600)),
                Text(note, style: type(12, p.muted)),
              ],
            ),
          ),
          Switch.adaptive(value: value, onChanged: onChanged),
        ],
      ),
    );
    final phone = !app.services.desktop;
    return Column(
      children: [
        row('Notifications', 'For requests and finished transfers', s.notify, (
          v,
        ) {
          app.change((s) => s.notify = v);
          if (v) app.services.requestNotifications();
        }),
        if (phone)
          row('Vibrate', 'When a request arrives', s.vibrate, (v) {
            app.change((s) => s.vibrate = v);
            if (v) app.services.vibrate();
          }),
        if (phone && app.services.canScan)
          row(
            'Keep running in background',
            'Stay reachable while you use other apps',
            s.background,
            (v) {
              app.change((s) => s.background = v);
              app.services.setBackground(v);
            },
          ),
      ],
    );
  }
}
