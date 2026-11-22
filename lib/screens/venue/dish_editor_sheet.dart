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
import 'my_venue.dart';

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
    useSafeArea: true,
    clipBehavior: Clip.antiAlias,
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

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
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
    final md = context.matchDay;
    // In a live build without Cloudinary a picked photo couldn't be saved,
    // so the photo buttons are hidden (any saved photo still shows).
    final canAddPhotos = context.read<VenuesProvider>().canAddPhotos;
    final showPhoto = canAddPhotos || _photoPath != null;

    final save = FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: md.amber,
        foregroundColor: MatchDayColors.ink,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16),
      ),
      onPressed: _valid
          ? () => Navigator.pop(context, DishEditResult.saved(_draft))
          : null,
      child: Text(
        _valid
            ? 'Save dish'
            : (_name.text.trim().isEmpty ? 'Add a name' : 'Add a price'),
      ),
    );
    final close = IconButton(
      tooltip: 'Close',
      style: IconButton.styleFrom(
        // Light circle over the photo, as in the design.
        backgroundColor: Colors.white.withValues(alpha: .92),
        foregroundColor: MatchDayColors.ink,
      ),
      onPressed: () => Navigator.pop(context),
      icon: const Icon(Icons.close),
    );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      // A plain scrolling column: the form is short, and this way every
      // field (and the buttons at the bottom) always exists.
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showPhoto)
              _PhotoHeader(
                draft: _draft,
                close: close,
                save: save,
                canAddPhotos: canAddPhotos,
                onPick: _pickPhoto,
                onRemove: () => setState(() => _photoPath = null),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
                child: Row(children: [close, const Spacer(), save]),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, AppSpacing.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  VenueTitle(editing ? 'Edit dish' : 'Add a dish', size: 30),
                  if (!canAddPhotos) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      "Dish photos aren't set up yet.",
                      style: context.text.bodySmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: _name,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(labelText: 'Name'),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _price,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          style: context.amountStyle(
                            16,
                            weight: FontWeight.w600,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Price · whole EGP',
                            suffixText: 'EGP',
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<MenuSection>(
                          initialValue: _section,
                          decoration: const InputDecoration(
                            labelText: 'Section',
                          ),
                          items: [
                            for (final s in MenuSection.values)
                              DropdownMenuItem(value: s, child: Text(s.label)),
                          ],
                          onChanged: (s) {
                            if (s != null) setState(() => _section = s);
                          },
                        ),
                      ),
                    ],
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
                  const SizedBox(height: AppSpacing.md),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      for (final t in DishTag.values)
                        _TagChip(
                          tag: t,
                          selected: _tags.contains(t),
                          onTap: () => setState(() {
                            _tags.contains(t) ? _tags.remove(t) : _tags.add(t);
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Card(
                    margin: EdgeInsets.zero,
                    child: SwitchListTile(
                      contentPadding: const EdgeInsetsDirectional.only(
                        start: 14,
                        end: 10,
                      ),
                      title: const Text('Available today'),
                      subtitle: const Text('Off shows "Sold out" to guests'),
                      value: _available,
                      onChanged: (v) => setState(() => _available = v),
                    ),
                  ),
                  if (editing) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: context.colors.error,
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: () => Navigator.pop(
                          context,
                          const DishEditResult.removed(),
                        ),
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Remove dish'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The photo across the top, with Close and Save over it, and Camera /
/// Gallery (and Remove photo) at the bottom when photos can be added.
class _PhotoHeader extends StatelessWidget {
  const _PhotoHeader({
    required this.draft,
    required this.close,
    required this.save,
    required this.canAddPhotos,
    required this.onPick,
    required this.onRemove,
  });

  final MenuItem draft;
  final Widget close;
  final Widget save;
  final bool canAddPhotos;
  final ValueChanged<ImageSource> onPick;
  final VoidCallback onRemove;

  // The design's dark glass buttons over the photo, in both themes.
  static const _glass = Color(0x990A0F14);

  @override
  Widget build(BuildContext context) {
    final hasPhoto = draft.photoPath != null;
    final glassStyle = FilledButton.styleFrom(
      backgroundColor: _glass,
      foregroundColor: Colors.white,
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      textStyle: context.amountStyle(15),
    );
    return SizedBox(
      height: 200,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DishPhoto(item: draft, radius: 0),
          // Darker towards the bottom so the buttons read on any photo.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [.35, 1],
                colors: [Color(0x000A0F14), Color(0xC70A0F14)],
              ),
            ),
          ),
          if (!hasPhoto && canAddPhotos)
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Add a photo',
                    style: context.text.titleMedium?.copyWith(
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    'Guests see it when they order',
                    style: context.text.bodySmall?.copyWith(
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          PositionedDirectional(
            top: 10,
            start: 10,
            end: 10,
            child: Row(children: [close, const Spacer(), save]),
          ),
          if (canAddPhotos)
            PositionedDirectional(
              start: 16,
              end: 16,
              bottom: 16,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    style: glassStyle,
                    onPressed: () => onPick(ImageSource.camera),
                    icon: const Icon(Icons.photo_camera_outlined, size: 20),
                    label: const Text('Camera'),
                  ),
                  FilledButton.icon(
                    style: glassStyle,
                    onPressed: () => onPick(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined, size: 20),
                    label: const Text('Gallery'),
                  ),
                  if (hasPhoto)
                    IconButton(
                      tooltip: 'Remove photo',
                      style: IconButton.styleFrom(
                        backgroundColor: _glass,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: onRemove,
                      icon: const Icon(Icons.hide_image_outlined),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// A dish label to switch on or off (the design's `.fc` with an icon).
class _TagChip extends StatelessWidget {
  const _TagChip({
    required this.tag,
    required this.selected,
    required this.onTap,
  });

  final DishTag tag;
  final bool selected;
  final VoidCallback onTap;

  static IconData _icon(DishTag tag) => switch (tag) {
    DishTag.spicy => Icons.local_fire_department_outlined,
    DishTag.vegetarian => Icons.eco_outlined,
    DishTag.goodToShare => Icons.group_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final color = selected ? md.amber : context.colors.onSurface;
    return Semantics(
      button: true,
      toggled: selected,
      label: tag.label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          height: 48,
          child: Center(
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: selected
                    ? md.scoreboard
                    : context.colors.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: selected ? md.scoreboard : md.line,
                  width: 1.5,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(_icon(tag), size: 20, color: color),
                  const SizedBox(width: 6),
                  Text(
                    tag.label.toUpperCase(),
                    style: context.amountStyle(
                      14,
                      weight: FontWeight.w600,
                      color: color,
                    ),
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
