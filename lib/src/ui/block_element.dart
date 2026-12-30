import 'package:material_ui/material_ui.dart';
import 'package:porelo_block/porelo_block.dart';

import '../app/window_blocks.dart';
import 'tokens.dart';

/// One element of a building block: a page, a panel, a decoration.
///
/// An error while it is built shows one line with the block's name and *Again* in its place, and leaves what stands
/// beside it. An error below its own builder is drawn by [blockErrorWidget], which [containBlockErrors] installs; one
/// in layout or paint is not contained.
class BlockElement extends StatefulWidget {
  /// Takes whose element it is, what the log calls it, and how it is built.
  const BlockElement({required this.blocks, required this.block, required this.what, required this.builder, super.key});

  /// The window's blocks, which log its errors.
  final WindowBlocks blocks;

  /// Whose element it is.
  final Block block;

  /// What the log calls the element.
  final String what;

  /// Builds it.
  final WidgetBuilder builder;

  @override
  State<BlockElement> createState() => _BlockElementState();
}

class _BlockElementState extends State<BlockElement> {
  int _attempt = 0;

  void _again() {
    if (mounted) setState(() => _attempt++);
  }

  @override
  Widget build(BuildContext context) => FocusTraversalGroup(
    child: _BlockScope(
      name: widget.blocks.ask(widget.block, 'name', widget.block.id, () => widget.block.name),
      again: _again,
      failed: (error) => widget.blocks.failed(widget.block, widget.what, error),
      // A new key builds the element anew, so nothing of the failed one is kept.
      child: KeyedSubtree(
        key: ValueKey<int>(_attempt),
        child: Builder(
          builder: (context) {
            try {
              return widget.builder(context);
            } on Object catch (error) {
              widget.blocks.failed(widget.block, widget.what, error);
              return _FailedElement(scope: _BlockScope.of(context)!);
            }
          },
        ),
      ),
    ),
  );
}

class _BlockScope extends InheritedWidget {
  const _BlockScope({required this.name, required this.again, required this.failed, required super.child});

  final String name;
  final VoidCallback again;
  final void Function(Object error) failed;

  static _BlockScope? of(BuildContext context) => context.getInheritedWidgetOfExactType<_BlockScope>();

  @override
  bool updateShouldNotify(_BlockScope old) => old.name != name;
}

class _FailedElement extends StatelessWidget {
  const _FailedElement({required this.scope});

  final _BlockScope scope;

  @override
  Widget build(BuildContext context) => Padding(
    key: const Key('block-failed'),
    padding: const EdgeInsets.all(Space.small),
    child: Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Space.small,
      children: [
        Text('${scope.name} could not show this.'),
        TextButton(key: const Key('block-again'), onPressed: scope.again, child: const Text('Again')),
      ],
    ),
  );
}

/// Draws a build error: inside a [BlockElement] as its one line, elsewhere as [otherwise] draws it.
ErrorWidgetBuilder blockErrorWidget(ErrorWidgetBuilder otherwise) =>
    (details) => _ErrorPlace(details: details, otherwise: otherwise);

/// Makes every build error below a [BlockElement] that element's one line.
void containBlockErrors() => ErrorWidget.builder = blockErrorWidget(ErrorWidget.builder);

class _ErrorPlace extends StatefulWidget {
  const _ErrorPlace({required this.details, required this.otherwise});

  final FlutterErrorDetails details;
  final ErrorWidgetBuilder otherwise;

  @override
  State<_ErrorPlace> createState() => _ErrorPlaceState();
}

class _ErrorPlaceState extends State<_ErrorPlace> {
  @override
  void initState() {
    super.initState();
    _BlockScope.of(context)?.failed(widget.details.exception);
  }

  @override
  Widget build(BuildContext context) => switch (_BlockScope.of(context)) {
    final scope? => _FailedElement(scope: scope),
    null => widget.otherwise(widget.details),
  };
}
