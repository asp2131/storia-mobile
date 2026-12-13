import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import 'package:flutter/services.dart' show SystemUiOverlayStyle;

import '../../core/theme/loratone_entry_colors.dart';
import '../../core/theme/loratone_library_colors.dart';
import '../../core/theme/storia_spacing.dart';
import '../../core/widgets/aqua.dart';
import '../../data/models.dart';
import '../sharing/book_links.dart';
import '../sharing/book_sharing.dart';

typedef _C = LoratoneEntryColors;

class ReaderToolbar extends StatelessWidget {
  const ReaderToolbar({
    super.key,
    required this.book,
    required this.activePageNumber,
    required this.onClose,
    required this.onReaderSettingsTap,
    required this.likeButton,
    required this.onSelectPage,
  });
  final Book book;
  final int activePageNumber;
  final VoidCallback onClose, onReaderSettingsTap;
  final Widget likeButton;
  final ValueChanged<int> onSelectPage;
  static const height = 56.0;

  Future<void> _pickPage(BuildContext context) async {
    final shade = LibraryShade.of(context);
    final dark = identical(shade, LibraryShade.dark);
    final index = await showModalBottomSheet<int>(
      context: context,
      useSafeArea: true,
      backgroundColor: dark ? shade.paper : _C.paper,
      builder: (context) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AquaPaper(
              color: shade.surface,
              child: AquaTitle('Choose page', color: shade.ink),
            ),
            Flexible(
              child: GridView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.all(StoriaSpacing.lg),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 94,
                  mainAxisExtent: 60,
                  crossAxisSpacing: StoriaSpacing.sm,
                  mainAxisSpacing: StoriaSpacing.sm,
                ),
                itemCount: book.pages.length,
                itemBuilder: (context, i) {
                  final number = book.pages[i].pageNumber;
                  final active = number == activePageNumber;
                  return Semantics(
                    selected: active,
                    label: 'Page $number',
                    child: Material(
                      color: active ? _C.butter : shade.surface,
                      borderRadius: BorderRadius.circular(12),
                      child: TextButton(
                        onPressed: () => Navigator.pop(context, i),
                        child: Text(
                          '$number',
                          style: aquaText(
                            weight: FontWeight.bold,
                            color: active ? _C.ink : shade.ink,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
    if (context.mounted && index != null) onSelectPage(index);
  }

  @override
  Widget build(BuildContext context) {
    final shade = LibraryShade.of(context);
    final dark = identical(shade, LibraryShade.dark);
    return Align(
      alignment: Alignment.topCenter,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        child: AquaPaper(
          color: shade.surface,
          child: DefaultTextStyle.merge(
            style: TextStyle(color: shade.ink),
            child: SafeArea(
              bottom: false,
              child: Material(
                type: MaterialType.transparency,
                child: IconButtonTheme(
                  data: IconButtonThemeData(
                    style: IconButton.styleFrom(
                      foregroundColor: shade.ink,
                      iconSize: 23,
                    ),
                  ),
                  child: SizedBox(
                    height: height,
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final share = BookLinks.isValidId(book.id);
                        final wide = box.maxWidth >= 540;
                        final side = wide ? 180.0 : 96.0;
                        return Row(
                          children: [
                            SizedBox(
                              width: side,
                              child: Row(
                                children: [
                                  if (wide)
                                    Flexible(
                                      child: TextButton.icon(
                                        onPressed: onClose,
                                        icon: Icon(
                                          CupertinoIcons.chevron_left,
                                          color: shade.ink,
                                          size: 18,
                                        ),
                                        label: Text(
                                          'Library',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: aquaText(
                                            size: 15,
                                            weight: FontWeight.bold,
                                            color: shade.ink,
                                          ),
                                        ),
                                      ),
                                    )
                                  else
                                    IconButton(
                                      tooltip: 'Back to library',
                                      icon: const Icon(
                                        CupertinoIcons.chevron_left,
                                      ),
                                      onPressed: onClose,
                                    ),
                                  if (share)
                                    IconButton(
                                      tooltip: 'Copy book link',
                                      icon: const Icon(CupertinoIcons.link),
                                      onPressed: () =>
                                          copyBookLink(context, book.id),
                                    ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: InkWell(
                                onTap: () => _pickPage(context),
                                child: Center(
                                  child: MediaQuery.withClampedTextScaling(
                                    maxScaleFactor: 1.35,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          book.title,
                                          style: aquaText(
                                            size: wide ? 18 : 16,
                                            weight: FontWeight.bold,
                                            height: 1.2,
                                            color: shade.ink,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text(
                                          'Page $activePageNumber of ${book.pages.length}',
                                          style: aquaText(
                                            size: 12,
                                            color: shade.inkMuted,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(
                              width: side,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  likeButton,
                                  IconButton(
                                    tooltip: 'Reader settings',
                                    icon: const Icon(
                                      CupertinoIcons.slider_horizontal_3,
                                    ),
                                    onPressed: onReaderSettingsTap,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
