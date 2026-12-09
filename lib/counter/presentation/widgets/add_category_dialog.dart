import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wallet/counter/cubit/category_cubit.dart';
import 'package:wallet/counter/domain/category_colors.dart';
import 'package:wallet/counter/domain/category_display_name.dart';
import 'package:wallet/counter/domain/category_icons.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/presentation/widgets/category_icon_widget.dart';
import 'package:wallet/l10n/l10n.dart';

class AddCounterCategoryDialog extends StatefulWidget {
  const AddCounterCategoryDialog({
    required this.isMinus,
    this.value,
    this.parent,
    super.key,
  });
  final bool isMinus;

  /// The category to edit; null to add one.
  final CounterCategory? value;

  /// For a new category: the parent it starts under (its icon and colour
  /// are the starting ones too).
  final CounterCategory? parent;

  @override
  State<AddCounterCategoryDialog> createState() =>
      _AddCounterCategoryDialogState();
}

class _AddCounterCategoryDialogState extends State<AddCounterCategoryDialog> {
  final TextEditingController controller = TextEditingController();
  int? iconCode;
  int? colorCode;

  /// The parent picked; null for a top-level category.
  String? parentUuid;

  /// The name as the user saw it when the dialog opened (translated for an
  /// unedited default category).
  String? _shownName;

  @override
  void initState() {
    final start = widget.value ?? widget.parent;
    iconCode = start?.iconCode;
    colorCode = start?.colorCode;
    parentUuid = widget.value?.parentUuid ?? widget.parent?.uuid;
    super.initState();
  }

  CategoryType get _type =>
      widget.isMinus ? CategoryType.expense : CategoryType.income;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Localizations aren't reachable from initState.
    if (widget.value != null && _shownName == null) {
      _shownName = widget.value!.displayName(context.l10n);
      controller.text = _shownName!;
    }
  }

  void onSubmit() {
    final name = controller.text.trim();
    // A blank name is never saved: editing used to accept one, leaving a
    // category with no visible label.
    if (name.isEmpty) return;
    if (widget.value != null) {
      context.read<CounterCategoryCubit>().updateCategory(
            uuid: widget.value!.uuid,
            // An untouched name stays as is, so a default category keeps
            // following the app's language; only a real rename replaces it.
            name: name == _shownName ? null : name,
            colorCode: colorCode,
            iconCode: iconCode,
            parentUuid: parentUuid,
            clearParent: parentUuid == null,
          );
      Navigator.pop(
        context,
      );
    } else {
      context.read<CounterCategoryCubit>().addCategory(
            name: name,
            type: _type,
            colorCode: colorCode,
            iconCode: iconCode,
            parentUuid: parentUuid,
          );
      Navigator.pop(
        context,
      );
    }
  }

  Future<void> onPressedForIcon() async {
    final value = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return const IconSelectorBottomSheet();
      },
    );
    if (value != null) {
      setState(() {
        iconCode = value;
      });
    }
  }

  Future<void> onPressedForColor() async {
    final value = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) {
        return ColorSelectorBottomSheet(
          colorCode: colorCode,
        );
      },
    );
    if (value != null) {
      setState(() {
        colorCode = value;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final iconButtonText = Text(context.l10n.icon);
    final colorButtonText = Text(context.l10n.color);
    return Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(),
        resizeToAvoidBottomInset: false,
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextField(
              controller: controller,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.send,
              style: const TextStyle(
                fontSize: 20,
              ),
              decoration: InputDecoration(
                hintText: context.l10n.inputName,
                focusedBorder: OutlineInputBorder(
                  borderSide: BorderSide(
                    color: Theme.of(context).colorScheme.primary,
                    width: 3,
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderSide: BorderSide(
                    color: Theme.of(context).colorScheme.onPrimary,
                    width: 3,
                  ),
                ),
              ),
              // onSubmitted: () {},
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: iconCode != null
                      ? ElevatedButton.icon(
                          onPressed: onPressedForIcon,
                          icon: CategoryIcon(iconCode: iconCode!),
                          label: iconButtonText,
                        )
                      : ElevatedButton(
                          onPressed: onPressedForIcon,
                          child: iconButtonText,
                        ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: colorCode != null
                      ? ElevatedButton.icon(
                          onPressed: onPressedForColor,
                          icon: SizedBox(
                            height: 24,
                            width: 24,
                            child: ColoredBox(color: Color(colorCode!)),
                          ),
                          label: colorButtonText,
                        )
                      : ElevatedButton(
                          onPressed: onPressedForColor,
                          child: colorButtonText,
                        ),
                ),
              ],
            ),
            ..._parentPicker(context),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: onSubmit,
              child: Text(context.l10n.save),
            ),
          ],
        ),
      ),
    );
  }

  /// A dropdown of the top-level categories of this type, to nest the
  /// category under. Not offered for an "Other" fallback or a category with
  /// subcategories of its own (one level deep).
  List<Widget> _parentPicker(BuildContext context) {
    final cubit = context.read<CounterCategoryCubit>();
    final self = widget.value?.uuid;
    if (self != null &&
        (CounterCategoryCubit.isFallback(self) ||
            cubit.childrenOf(self).isNotEmpty)) {
      return const [];
    }
    final l10n = context.l10n;
    final parents = [
      for (final c in cubit.activeOf(_type))
        if (!c.isSubcategory && c.uuid != self) c,
    ];
    // The current parent stays listed even when it is archived.
    final current = cubit.byUuid(parentUuid);
    if (current != null && !parents.contains(current)) parents.add(current);
    if (parents.isEmpty) return const [];
    return [
      const SizedBox(height: 20),
      DropdownButtonFormField<String?>(
        key: const Key('parent-category'),
        initialValue: current?.uuid,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: l10n.parentCategory,
          border: const OutlineInputBorder(),
        ),
        items: [
          DropdownMenuItem(child: Text(l10n.noParentCategory)),
          for (final c in parents)
            DropdownMenuItem(
              value: c.uuid,
              child: Row(
                children: [
                  if (c.iconCode != null) ...[
                    CategoryIcon(iconCode: c.iconCode!, colorCode: c.colorCode),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Text(
                      c.displayName(l10n),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
        ],
        onChanged: (value) => setState(() => parentUuid = value),
      ),
    ];
  }
}

class IconSelectorBottomSheet extends StatelessWidget {
  const IconSelectorBottomSheet({super.key});

  @override
  Widget build(BuildContext context) {
    return GridView(
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 50,
      ),
      children: categoryIcons.map((icon) {
        return IconButton(
          onPressed: () {
            Navigator.pop(context, icon.codePoint);
          },
          icon: Icon(
            icon,
            size: 30,
          ),
        );
      }).toList(),
    );
  }
}

/// Picks a category colour: one tap on a preset ([kCategoryPalette]), or
/// mixed by hand under "Custom color".
class ColorSelectorBottomSheet extends StatefulWidget {
  const ColorSelectorBottomSheet({
    super.key,
    this.colorCode,
  });

  final int? colorCode;

  @override
  State<ColorSelectorBottomSheet> createState() =>
      _ColorSelectorBottomSheetState();
}

class _ColorSelectorBottomSheetState extends State<ColorSelectorBottomSheet> {
  int red = 0;

  int green = 0;

  int blue = 0;

  @override
  void initState() {
    if (widget.colorCode != null) {
      final color = Color(widget.colorCode!);
      red = (color.r * 255).round();
      green = (color.g * 255).round();
      blue = (color.b * 255).round();
    }
    super.initState();
  }

  Widget _slider(Color label, int value, ValueChanged<int> onChanged) {
    return Row(
      children: [
        SizedBox(
          height: 50,
          width: 50,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: ColoredBox(color: label),
          ),
        ),
        Expanded(
          child: Slider(
            value: value / 255,
            onChanged: (v) => setState(() => onChanged((v * 255).round())),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final current = widget.colorCode;
    final custom = current != null && !kCategoryPalette.contains(current);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: [
                  for (final code in kCategoryPalette)
                    InkWell(
                      key: ValueKey('palette-$code'),
                      customBorder: const CircleBorder(),
                      onTap: () => Navigator.pop(context, code),
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: Color(code),
                          shape: BoxShape.circle,
                          border: code == current
                              ? Border.all(color: scheme.onSurface, width: 3)
                              : null,
                        ),
                        child: code == current
                            ? const Icon(Icons.check, color: Colors.white)
                            : null,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            ExpansionTile(
              title: Text(context.l10n.customColor),
              initiallyExpanded: custom,
              childrenPadding: const EdgeInsets.symmetric(horizontal: 20),
              children: [
                SizedBox(
                  height: 50,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(15),
                      color: Color.fromARGB(255, red, green, blue),
                    ),
                  ),
                ),
                _slider(Colors.red, red, (v) => red = v),
                _slider(Colors.green, green, (v) => green = v),
                _slider(Colors.blue, blue, (v) => blue = v),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(
                      context,
                      Color.fromARGB(255, red, green, blue).toARGB32(),
                    );
                  },
                  child: Text(context.l10n.save),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
