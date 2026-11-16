import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/widgets/user_widgets.dart';
import '../../../domain/enums.dart';
import '../../../services/repository_providers.dart';

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _bio = TextEditingController();
  final _location = TextEditingController();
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
      final picked = await ImagePicker()
          .pickImage(source: ImageSource.gallery, imageQuality: 85);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      setState(() => _uploadingAvatar = true);
      await ref
          .read(userRepositoryProvider)
          .uploadAvatar(uid, bytes, picked.name);
      if (mounted) showAppMessage(context, 'Profile picture updated!');
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  @override
  void dispose() {
    _bio.dispose();
    _location.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final uid = ref.read(currentUidProvider);
    if (uid == null || _saving) return;
    setState(() => _saving = true);
    try {
      await ref.read(userRepositoryProvider).updateProfile(
            uid,
            bio: _bio.text,
            location: _location.text,
            availabilityStatus: _status,
            showEmailOnProfile: _showEmail,
            preferredDays: _preferredDays,
            preferredTimes: _preferredTimes,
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
    if (me == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (!_initialized) {
      _initialized = true;
      _bio.text = me.bio;
      _location.text = me.location;
      _status = me.availabilityStatus;
      _showEmail = me.showEmailOnProfile;
      _preferredDays = List<int>.of(me.preferredDays);
      _preferredTimes = List<String>.of(me.preferredTimes);
    }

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
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    child: IconButton(
                      icon: const Icon(Icons.photo_camera, size: 18, color: Colors.white),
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
          TextFormField(
            controller: _bio,
            maxLines: 4,
            maxLength: 300,
            decoration: const InputDecoration(
              labelText: 'Bio',
              alignLabelWithHint: true,
              helperText: 'Up to 300 characters',
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _location,
            maxLength: 120,
            decoration: const InputDecoration(
              labelText: 'Location',
              prefixIcon: Icon(Icons.place_outlined),
            ),
          ),
          const SizedBox(height: 12),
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
          const SizedBox(height: 12),
          SwitchListTile(
            title: const Text('Show email on profile'),
            subtitle: const Text('Otherwise only you and admins can see it.'),
            value: _showEmail ?? false,
            onChanged: (v) => setState(() => _showEmail = v),
          ),
          const SizedBox(height: 16),
          Card(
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
        ],
      ),
    );
  }
}
