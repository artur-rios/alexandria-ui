import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:material_ui/material_ui.dart';

/// The heading of a section of a page: Home's favourites and statistics, a
/// search's group of results.
///
/// The title style in the text colour, never the accent: the accent marks
/// what can be acted on or is selected, and a heading is neither.
class SectionHeading extends StatelessWidget {
  /// Creates the heading reading [title].
  const SectionHeading(this.title, {super.key});

  /// What the section is.
  final String title;

  @override
  Widget build(BuildContext context) => Text(
    title,
    style: Theme.of(
      context,
    ).textTheme.titleMedium?.copyWith(color: BifrostColors.of(context).text),
  );
}
