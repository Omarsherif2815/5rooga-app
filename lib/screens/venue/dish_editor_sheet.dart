import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../logic/money.dart';
import '../../models/models.dart';
import '../../providers/venues_provider.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/dish_photo.dart';

/// What the venue did in the editor.
class DishEditResult {
  const DishEditResult.saved(MenuItem this.item) : remove = false;
  const DishEditResult.removed() : item = null, remove = true;

  final MenuItem? item;
  final bool remove;
}

/// Opens the dish editor. With [initial] it edits that dish (and offers
/// "Remove dish"); without, it adds a new one. Returns null if cancelled.
Future<DishEditResult?> showDishEditor(
  BuildContext context, {
  MenuItem? initial,
}) {
  return showModalBottomSheet<DishEditResult>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (context) => _DishEditor(initial: initial),
  );
}

class _DishEditor extends StatefulWidget {
  const _DishEditor({this.initial});

  final MenuItem? initial;

  @override
  State<_DishEditor> createState() => _DishEditorState();
}

class _DishEditorState extends State<_DishEditor> {
  late final _name = TextEditingController(text: widget.initial?.name);
  late final _price = TextEditingController(
    text: widget.initial == null
        ? ''
        : '${widget.initial!.price.piastres ~/ 100}',
  );
  late final _description = TextEditingController(
    text: widget.initial?.description,
  );
  late MenuSection _section = widget.initial?.section ?? MenuSection.mains;
  late final Set<DishTag> _tags = {...?widget.initial?.tags};
  late bool _available = widget.initial?.available ?? true;
  late String? _photoPath = widget.initial?.photoPath;

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _description.dispose();
    super.dispose();
  }

  int? get _pounds => int.tryParse(_price.text);

  bool get _valid => _name.text.trim().isNotEmpty && (_pounds ?? 0) > 0;

  MenuItem get _draft => MenuItem(
    id: widget.initial?.id ?? 'draft',
    name: _name.text.trim(),
    price: Money.egp(_pounds ?? 0),
    section: _section,
    description: _description.text.trim(),
    tags: _tags,
    available: _available,
    photoPath: _photoPath,
  );

  Future<void> _choosePhoto() async {
    final source = await showModalBottomSheet<_PhotoChoice>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, _PhotoChoice.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(context, _PhotoChoice.gallery),
            ),
            if (_photoPath != null)
              ListTile(
                leading: const Icon(Icons.hide_image_outlined),
                title: const Text('Remove photo'),
                onTap: () => Navigator.pop(context, _PhotoChoice.remove),
              ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    if (source == _PhotoChoice.remove) {
      setState(() => _photoPath = null);
      return;
    }
    try {
      final picked = await ImagePicker().pickImage(
        source: source == _PhotoChoice.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 80,
      );
      if (picked != null && mounted) {
        setState(() => _photoPath = picked.path);
      }
    } on PlatformException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Couldn\'t open the camera or gallery. Check the app\'s '
            'permissions in your phone settings.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;
    // In a live build without Cloudinary a picked photo couldn't be saved,
    // so the photo button is hidden (any saved photo still shows).
    final canAddPhotos = context.read<VenuesProvider>().canAddPhotos;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      // A plain scrolling column: the form is short, and this way every
      // field (and the buttons at the bottom) always exists.
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          0,
          AppSpacing.screen,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              editing ? 'Edit dish' : 'Add a dish',
              style: context.text.titleLarge,
            ),
            const SizedBox(height: AppSpacing.md),
            if (canAddPhotos)
              _PhotoBox(draft: _draft, onTap: _choosePhoto)
            else ...[
              if (_photoPath != null) ...[
                DishPhoto(
                  item: _draft,
                  height: 180,
                  width: double.infinity,
                  radius: AppRadius.card,
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              Text(
                "Dish photos aren't set up yet.",
                style: context.text.bodySmall,
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Name'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _price,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Price',
                suffixText: 'EGP',
                helperText: 'Whole pounds',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _description,
              textCapitalization: TextCapitalization.sentences,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Description',
                hintText: 'What\'s in it, how it\'s served',
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Section', style: context.text.titleSmall),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final s in MenuSection.values)
                  ChoiceChip(
                    label: Text(s.label),
                    selected: _section == s,
                    onSelected: (_) => setState(() => _section = s),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Labels', style: context.text.titleSmall),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final t in DishTag.values)
                  FilterChip(
                    label: Text(t.label),
                    selected: _tags.contains(t),
                    onSelected: (on) => setState(() {
                      on ? _tags.add(t) : _tags.remove(t);
                    }),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Available today'),
              subtitle: Text(
                _available
                    ? 'Guests can order it'
                    : 'Shown as sold out; guests can\'t order it',
              ),
              value: _available,
              onChanged: (v) => setState(() => _available = v),
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
              ),
              onPressed: _valid
                  ? () => Navigator.pop(context, DishEditResult.saved(_draft))
                  : null,
              child: Text(
                _valid
                    ? 'Save dish'
                    : (_name.text.trim().isEmpty
                          ? 'Add a name'
                          : 'Add a price'),
              ),
            ),
            if (editing) ...[
              const SizedBox(height: AppSpacing.sm),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: context.colors.error,
                ),
                onPressed: () =>
                    Navigator.pop(context, const DishEditResult.removed()),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Remove dish'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

enum _PhotoChoice { camera, gallery, remove }

/// The big photo area at the top: the photo, or an invitation to add one.
class _PhotoBox extends StatelessWidget {
  const _PhotoBox({required this.draft, required this.onTap});

  final MenuItem draft;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hasPhoto = draft.photoPath != null;
    return Semantics(
      button: true,
      label: hasPhoto ? 'Change photo' : 'Add a photo',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: hasPhoto
            ? Stack(
                children: [
                  DishPhoto(
                    item: draft,
                    height: 180,
                    width: double.infinity,
                    radius: AppRadius.card,
                  ),
                  Positioned(
                    right: AppSpacing.sm,
                    bottom: AppSpacing.sm,
                    child: Chip(
                      avatar: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Change photo'),
                      backgroundColor: context.colors.surface,
                    ),
                  ),
                ],
              )
            : Container(
                height: 140,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  border: Border.all(color: context.colors.outline),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.add_a_photo_outlined,
                      size: 32,
                      color: context.colors.primary,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text('Add a photo', style: context.text.titleSmall),
                    Text(
                      'Guests see it when they order',
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
