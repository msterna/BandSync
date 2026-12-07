import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:app_projekt/features/musician_profiles/data/providers/musician_profile_provider.dart';
import 'package:app_projekt/features/musician_profiles/presentation/view_models/profile_selection_view_model.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';

class ProfileSelectionScreen extends ConsumerStatefulWidget {
  const ProfileSelectionScreen({super.key, this.fromSettings = false});

  /// When `true` the screen was opened from the settings screen: after
  /// picking a profile it pops back to the settings instead of navigating
  /// to the songbook.
  final bool fromSettings;

  @override
  ConsumerState<ProfileSelectionScreen> createState() =>
      _ProfileSelectionScreenState();
}

class _ProfileSelectionScreenState
    extends ConsumerState<ProfileSelectionScreen> {
  @override
  void initState() {
    super.initState();
    // Load the profile list once, after the first frame. Triggering this
    // from build() would reschedule the callback on every rebuild and keep
    // the tree from ever settling.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(profileSelectionViewModelProvider.notifier).initialize(ref: ref);
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(profileSelectionViewModelProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Wybierz profil muzyka'),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            if (state.isLoading)
              const Expanded(child: Center(child: CircularProgressIndicator()))
            else if (state.error != null)
              Expanded(child: Center(child: Text('Błąd: ${state.error}')))
            else if (state.profiles.isEmpty)
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text('Brak profili. Dodaj pierwszy profil.'),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: () => _showProfileFormDialog(context, ref),
                        child: const Text('Utwórz nowy profil'),
                      ),
                    ],
                  ),
                ),
              )
            else
              Expanded(
                child: ListView.builder(
                  itemCount:
                      state.profiles.length + 1, // +1 for create new button
                  itemBuilder: (context, index) {
                    if (index == state.profiles.length) {
                      return _buildCreateNewProfileButton(context, ref);
                    }
                    return _buildProfileCard(
                      context,
                      state.profiles[index],
                      state.activeProfile,
                      ref,
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileCard(
    BuildContext context,
    MusicianProfileEntity profile,
    MusicianProfileEntity? activeProfile,
    WidgetRef ref,
  ) {
    final isActive = activeProfile?.profileId == profile.profileId;

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8.0),
      elevation: isActive ? 6.0 : 2.0,
      child: ListTile(
        leading: isActive
            ? const Icon(Icons.check_circle, color: Colors.green)
            : const Icon(Icons.person_outline),
        title: Text(profile.name),
        subtitle: Text(profile.role),
        onTap: () async {
          final viewModel = ref.read(
            profileSelectionViewModelProvider.notifier,
          );
          await viewModel.setActiveProfile(profile.profileId, ref: ref);
          ref.invalidate(activeMusicianProfileProvider);
          if (!context.mounted) return;
          if (widget.fromSettings) {
            context.pop();
          } else {
            context.go('/home');
          }
        },
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.edit),
              tooltip: 'Edytuj',
              onPressed: () =>
                  _showProfileFormDialog(context, ref, existing: profile),
            ),
            IconButton(
              icon: const Icon(Icons.delete),
              tooltip: 'Usuń',
              onPressed: () => _confirmDeleteProfile(context, ref, profile),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCreateNewProfileButton(BuildContext context, WidgetRef ref) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8.0),
      child: ListTile(
        title: const Text('Utwórz nowy profil'),
        leading: const Icon(Icons.add),
        onTap: () => _showProfileFormDialog(context, ref),
      ),
    );
  }

  /// Opens the create/edit profile dialog. After a successful creation the
  /// active provider is refreshed and the user is navigated to the songbook.
  void _showProfileFormDialog(
    BuildContext context,
    WidgetRef ref, {
    MusicianProfileEntity? existing,
  }) {
    final isEdit = existing != null;

    showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) =>
          _ProfileFormDialog(existing: isEdit ? existing : null),
    ).then((saved) {
      if (saved == true && !isEdit && context.mounted) {
        ref.invalidate(activeMusicianProfileProvider);
        if (widget.fromSettings) {
          context.pop();
        } else {
          context.go('/home');
        }
      }
    });
  }

  /// Asks for confirmation before deleting a profile.
  Future<void> _confirmDeleteProfile(
    BuildContext context,
    WidgetRef ref,
    MusicianProfileEntity profile,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Usun profil?'),
        content: Text(
          'Czy na pewno chcesz usunąć profil „${profile.name}" (${profile.role})?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Anuluj'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(
              'Usuń',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final viewModel = ref.read(profileSelectionViewModelProvider.notifier);
    final ok = await viewModel.deleteProfile(profile.profileId, ref: ref);
    if (!ok && context.mounted) {
      final error = ref.read(profileSelectionViewModelProvider).error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Nie udało się usunąć profilu: $error')),
      );
    }
  }
}

/// Dialog form for creating or editing a profile (role + name).
///
/// The [TextEditingController] lives in this state and is disposed in
/// [State.dispose], so the dialog can be popped at any time without a
/// use-after-dispose error. Pops with `true` when the profile was saved.
class _ProfileFormDialog extends ConsumerStatefulWidget {
  /// Profile to edit; `null` creates a new profile.
  final MusicianProfileEntity? existing;

  const _ProfileFormDialog({this.existing});

  @override
  ConsumerState<_ProfileFormDialog> createState() => _ProfileFormDialogState();
}

class _ProfileFormDialogState extends ConsumerState<_ProfileFormDialog> {
  late final TextEditingController _nameController;
  String? _selectedRole;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selectedRole = widget.existing?.role;
    _nameController = TextEditingController(text: widget.existing?.name ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  bool get _canSave =>
      !_saving &&
      _selectedRole != null &&
      _nameController.text.trim().length >= 2;

  Future<void> _save() async {
    if (!_canSave) return;
    setState(() => _saving = true);

    final name = _nameController.text.trim();
    final role = _selectedRole!;
    final notifier = ref.read(profileSelectionViewModelProvider.notifier);

    final existing = widget.existing;
    final ok = existing == null
        ? await notifier.createProfile(role, name, ref: ref)
        : await notifier.updateProfile(
            existing.copyWith(name: name, role: role),
            ref: ref,
          );

    if (!mounted) return;
    Navigator.of(context).pop(ok);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.existing == null ? 'Utwórz nowy profil' : 'Edytuj profil',
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButton<String>(
            value: _selectedRole,
            isExpanded: true,
            hint: const Text('Wybierz rolę'),
            items: const [
              DropdownMenuItem(value: 'Wokalista', child: Text('Wokalista')),
              DropdownMenuItem(
                value: 'Instrumentalista',
                child: Text('Instrumentalista'),
              ),
              DropdownMenuItem(value: 'Perkusista', child: Text('Perkusista')),
            ],
            onChanged: _saving
                ? null
                : (role) => setState(() => _selectedRole = role),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _nameController,
            autofocus: widget.existing == null,
            enabled: !_saving,
            decoration: const InputDecoration(
              labelText: 'Nazwa profilu',
              hintText: 'min. 2 litery',
            ),
            onChanged: (value) {
              setState(() {}); // Odświeża stan formularza przy każdej zmianie
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Anuluj'),
        ),
        TextButton(
          onPressed: _canSave ? _save : null,
          child: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(widget.existing == null ? 'Utwórz' : 'Zapisz'),
        ),
      ],
    );
  }
}
