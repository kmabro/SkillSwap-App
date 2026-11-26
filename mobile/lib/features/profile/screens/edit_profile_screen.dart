import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/widgets/user_widgets.dart';
import '../../../domain/enums.dart';
import '../../../domain/logic/attachment_util.dart';
import '../../../services/repository_providers.dart';

const List<String> kCommonLanguages = [
  'Arabic',
  'Bengali',
  'Czech',
  'Dutch',
  'English',
  'French',
  'German',
  'Greek',
  'Gujarati',
  'Hebrew',
  'Hindi',
  'Indonesian',
  'Italian',
  'Japanese',
  'Korean',
  'Malay',
  'Mandarin Chinese',
  'Marathi',
  'Pashto',
  'Persian (Farsi)',
  'Polish',
  'Portuguese',
  'Punjabi',
  'Romanian',
  'Russian',
  'Sindhi',
  'Spanish',
  'Swahili',
  'Swedish',
  'Tagalog (Filipino)',
  'Tamil',
  'Telugu',
  'Thai',
  'Turkish',
  'Ukrainian',
  'Urdu',
  'Vietnamese',
];

const List<String> kLanguageProficiencies = [
  'Basic',
  'Conversational',
  'Fluent',
  'Native/Bilingual',
];

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _name = TextEditingController();
  final _bio = TextEditingController();
  final _location = TextEditingController();
  final _portfolio = TextEditingController();
  final _linkedin = TextEditingController();
  final _github = TextEditingController();
  final _twitter = TextEditingController();

  Map<String, String> _languages = {};
  AvailabilityStatus? _status;
  bool? _showEmail;
  List<int> _preferredDays = const <int>[];
  List<String> _preferredTimes = const <String>[];
  bool _initialized = false;
  bool _saving = false;
  bool _uploadingAvatar = false;

  Future<void> _pickAvatar() async {
    if (_uploadingAvatar) return;
    final uid = ref.read(currentUidProvider);
    if (uid == null) return;
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.isEmpty) return;
      if (!mounted) return;
      setState(() => _uploadingAvatar = true);
      final fileName = picked.name.isNotEmpty
          ? picked.name
          : 'avatar.${AttachmentUtil.detectImageExtension(bytes)}';
      await ref
          .read(userRepositoryProvider)
          .uploadAvatar(uid, bytes, fileName);
      if (mounted) showAppMessage(context, 'Profile picture updated!');
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    _location.dispose();
    _portfolio.dispose();
    _linkedin.dispose();
    _github.dispose();
    _twitter.dispose();
    super.dispose();
  }

  Future<void> _showAddLanguageDialog() async {
    String selectedLang = 'English';
    String selectedProf = kLanguageProficiencies[1]; // default Conversational

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Add language'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Language',
                        style: TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      initialValue: selectedLang,
                      isExpanded: true,
                      decoration: InputDecoration(
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      items: kCommonLanguages.map((l) {
                        return DropdownMenuItem(value: l, child: Text(l));
                      }).toList(),
                      onChanged: (v) {
                        if (v != null) setDialogState(() => selectedLang = v);
                      },
                    ),
                    const SizedBox(height: 16),
                    const Text('Proficiency',
                        style: TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: kLanguageProficiencies.map((prof) {
                        final selected = selectedProf == prof;
                        return ChoiceChip(
                          label: Text(prof, style: const TextStyle(fontSize: 12)),
                          selected: selected,
                          onSelected: (on) {
                            if (on) setDialogState(() => selectedProf = prof);
                          },
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    setState(() {
                      _languages = Map<String, String>.from(_languages)
                        ..[selectedLang] = selectedProf;
                    });
                    Navigator.pop(ctx);
                  },
                  child: const Text('Add'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _save() async {
    final uid = ref.read(currentUidProvider);
    if (uid == null || _saving) return;

    final trimmedName = _name.text.trim();
    if (trimmedName.isEmpty) {
      showAppError(context, 'Name cannot be empty.');
      return;
    }

    setState(() => _saving = true);
    try {
      final socialMap = <String, String>{};
      if (_portfolio.text.trim().isNotEmpty) {
        socialMap['portfolio'] = _portfolio.text.trim();
      }
      if (_linkedin.text.trim().isNotEmpty) {
        socialMap['linkedin'] = _linkedin.text.trim();
      }
      if (_github.text.trim().isNotEmpty) {
        socialMap['github'] = _github.text.trim();
      }
      if (_twitter.text.trim().isNotEmpty) {
        socialMap['twitter'] = _twitter.text.trim();
      }

      await ref.read(userRepositoryProvider).updateProfile(
            uid,
            name: trimmedName,
            bio: _bio.text,
            location: _location.text,
            availabilityStatus: _status,
            showEmailOnProfile: _showEmail,
            preferredDays: _preferredDays,
            preferredTimes: _preferredTimes,
            languages: _languages,
            socialLinks: socialMap,
          );
      if (mounted) {
        showAppMessage(context, 'Profile updated.');
        context.go('/profile');
      }
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(meProvider).value;
    if (me == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!_initialized) {
      _initialized = true;
      _name.text = me.name;
      _bio.text = me.bio;
      _location.text = me.location;
      _portfolio.text = me.socialLinks['portfolio'] ?? '';
      _linkedin.text = me.socialLinks['linkedin'] ?? '';
      _github.text = me.socialLinks['github'] ?? '';
      _twitter.text = me.socialLinks['twitter'] ?? '';
      _languages = Map<String, String>.from(me.languages);
      _status = me.availabilityStatus;
      _showEmail = me.showEmailOnProfile;
      _preferredDays = List<int>.of(me.preferredDays);
      _preferredTimes = List<String>.of(me.preferredTimes);
    }

    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit profile'),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Text('Save'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: Stack(
              children: [
                UserAvatar(profile: me, radius: 52),
                if (_uploadingAvatar)
                  const SizedBox(
                    height: 104,
                    width: 104,
                    child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                  ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: CircleAvatar(
                    radius: 18,
                    backgroundColor: theme.colorScheme.primary,
                    child: IconButton(
                      icon: const Icon(Icons.photo_camera,
                          size: 18, color: Colors.white),
                      onPressed: _uploadingAvatar ? null : _pickAvatar,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Center(
            child: TextButton.icon(
              onPressed: _uploadingAvatar ? null : _pickAvatar,
              icon: const Icon(Icons.photo_camera_outlined, size: 16),
              label: Text(_uploadingAvatar
                  ? 'Uploading…'
                  : me.hasPhoto
                      ? 'Change profile picture'
                      : 'Add profile picture'),
            ),
          ),
          const SizedBox(height: 8),

          // Username (locked handle)
          TextFormField(
            initialValue: '@${me.username}',
            enabled: false,
            decoration: InputDecoration(
              labelText: 'Username',
              prefixIcon: const Icon(Icons.alternate_email_rounded),
              suffixIcon: const Icon(Icons.lock_outline_rounded, size: 18),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              filled: true,
              fillColor: theme.colorScheme.onSurface.withValues(alpha: 0.04),
            ),
          ),
          const SizedBox(height: 14),

          // Display Name
          TextFormField(
            controller: _name,
            maxLength: 50,
            decoration: InputDecoration(
              labelText: 'Full name',
              prefixIcon: const Icon(Icons.person_outline_rounded),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          const SizedBox(height: 8),

          // Bio
          TextFormField(
            controller: _bio,
            maxLines: 4,
            maxLength: 300,
            decoration: InputDecoration(
              labelText: 'Bio',
              alignLabelWithHint: true,
              hintText: 'Tell peers what you love to share and what you want to learn...',
              helperText: 'Up to 300 characters',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          const SizedBox(height: 12),

          // Location
          TextFormField(
            controller: _location,
            maxLength: 120,
            decoration: InputDecoration(
              labelText: 'Location',
              prefixIcon: const Icon(Icons.place_outlined),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          const SizedBox(height: 12),

          // Availability Status
          SegmentedButton<AvailabilityStatus>(
            segments: const [
              ButtonSegment(
                  value: AvailabilityStatus.available, label: Text('Available')),
              ButtonSegment(value: AvailabilityStatus.busy, label: Text('Busy')),
              ButtonSegment(
                  value: AvailabilityStatus.unavailable,
                  label: Text('Unavailable')),
            ],
            selected: {_status ?? AvailabilityStatus.available},
            onSelectionChanged: (selection) =>
                setState(() => _status = selection.first),
          ),
          const SizedBox(height: 16),

          // Languages Spoken Card
          Card(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.translate_rounded,
                          size: 18, color: theme.colorScheme.primary),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Languages spoken',
                          style: TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 14),
                        ),
                      ),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: _showAddLanguageDialog,
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text('Add', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  if (_languages.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'No languages added yet. Add languages so peers know how to communicate.',
                        style: TextStyle(
                            fontSize: 12.5,
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.55)),
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _languages.entries.map((entry) {
                          return Chip(
                            avatar: const Icon(Icons.language_rounded, size: 16),
                            label: Text(
                              '${entry.key} (${entry.value})',
                              style: const TextStyle(fontSize: 12),
                            ),
                            deleteIcon: const Icon(Icons.close_rounded, size: 16),
                            onDeleted: () {
                              setState(() {
                                _languages = Map<String, String>.from(_languages)
                                  ..remove(entry.key);
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Social & Portfolio Links Card
          Card(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.link_rounded,
                          size: 18, color: theme.colorScheme.primary),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Social & Portfolio links (optional)',
                          style: TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 14),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _portfolio,
                    decoration: InputDecoration(
                      labelText: 'Portfolio / Website',
                      hintText: 'https://yourportfolio.com',
                      prefixIcon: const Icon(Icons.language_rounded, size: 18),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _linkedin,
                    decoration: InputDecoration(
                      labelText: 'LinkedIn',
                      hintText: 'https://linkedin.com/in/username',
                      prefixIcon: const Icon(Icons.work_outline_rounded, size: 18),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _github,
                    decoration: InputDecoration(
                      labelText: 'GitHub',
                      hintText: 'https://github.com/username',
                      prefixIcon: const Icon(Icons.code_rounded, size: 18),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _twitter,
                    decoration: InputDecoration(
                      labelText: 'Twitter / X',
                      hintText: 'https://x.com/username',
                      prefixIcon: const Icon(Icons.alternate_email_rounded, size: 18),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Show email on profile
          SwitchListTile(
            title: const Text('Show email on profile'),
            subtitle: const Text('Otherwise only you and admins can see it.'),
            value: _showEmail ?? false,
            onChanged: (v) => setState(() => _showEmail = v),
          ),
          const SizedBox(height: 14),

          // Session preferences
          Card(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.schedule_outlined, size: 17),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text('Session preferences',
                            style: TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 14)),
                      ),
                      Text('soft hints for scheduling',
                          style: TextStyle(
                              fontSize: 11, color: Colors.grey.shade500)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text('Preferred days',
                      style: TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final entry in const [
                        (DateTime.monday, 'Mon'),
                        (DateTime.tuesday, 'Tue'),
                        (DateTime.wednesday, 'Wed'),
                        (DateTime.thursday, 'Thu'),
                        (DateTime.friday, 'Fri'),
                        (DateTime.saturday, 'Sat'),
                        (DateTime.sunday, 'Sun'),
                      ])
                        FilterChip(
                          label: Text(entry.$2),
                          selected: _preferredDays.contains(entry.$1),
                          visualDensity: VisualDensity.compact,
                          onSelected: (on) => setState(() {
                            on
                                ? _preferredDays.add(entry.$1)
                                : _preferredDays.remove(entry.$1);
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text('Preferred times',
                      style: TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final window in const [
                        'Morning',
                        'Afternoon',
                        'Evening',
                      ])
                        FilterChip(
                          label: Text(window),
                          selected:
                              _preferredTimes.contains(window.toLowerCase()),
                          visualDensity: VisualDensity.compact,
                          onSelected: (on) => setState(() {
                            on
                                ? _preferredTimes.add(window.toLowerCase())
                                : _preferredTimes.remove(window.toLowerCase());
                          }),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
