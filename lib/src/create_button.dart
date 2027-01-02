import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:numberinbox_docs/src/docs_brand.dart';

/// Starts something new: Mail's pencil and its name. Not [extended], it is the
/// pencil alone.
class CreateButton extends StatelessWidget {
  const CreateButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.extended = true,
  });

  static const height = 60.0;

  final String label;
  final VoidCallback onPressed;
  final bool extended;

  @override
  Widget build(BuildContext context) => FloatingActionButton.extended(
    // One for each page: the same tag would fly between them.
    heroTag: null,
    tooltip: label,
    onPressed: onPressed,
    backgroundColor: Colors.transparent,
    foregroundColor: Colors.white,
    extendedPadding: EdgeInsets.zero,
    extendedTextStyle: Theme.of(context).textTheme.labelLarge
        ?.copyWith(fontSize: 16, fontWeight: FontWeight.w500),
    clipBehavior: Clip.antiAlias,
    shape: const StadiumBorder(),
    label: Ink(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        gradient: NumberInboxDocsBrand.newGradient,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SvgPicture.asset(
            'assets/compose.svg',
            package: 'numberinbox_docs',
            width: 28,
            height: 28,
          ),
          // As long as Mail's takes.
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeInOut,
            child: extended
                ? Padding(
                    padding: const EdgeInsetsDirectional.only(start: 10),
                    child: Text(label),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    ),
  );
}
