import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:app_projekt/features/songs/data/providers/song_providers.dart';

/// Search banner with live filtering: every keystroke is written to
/// [searchQueryProvider] so the song list filters instantly. The X button
/// clears the query and the results.
class SongSearchBar extends ConsumerStatefulWidget {
  const SongSearchBar({super.key});

  @override
  ConsumerState<SongSearchBar> createState() => _SongSearchBarState();
}

class _SongSearchBarState extends ConsumerState<SongSearchBar> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: ref.read(searchQueryProvider));
    _controller.addListener(_onChanged);
  }

  void _onChanged() {
    ref.read(searchQueryProvider.notifier).setQuery(_controller.text);
  }

  void _clear() {
    _controller.clear();
    ref.read(searchQueryProvider.notifier).clear();
    FocusScope.of(context).unfocus();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Keep the controller in sync if the query is cleared from elsewhere.
    ref.listen(searchQueryProvider, (previous, next) {
      if (next != _controller.text) {
        _controller.text = next;
      }
    });

    return Padding(
      padding: const EdgeInsets.all(8.0),
      child: TextField(
        controller: _controller,
        decoration: InputDecoration(
          hintText: 'Szukaj utworów...',
          prefixIcon: const Icon(Icons.search),
          border: OutlineInputBorder(),
          suffixIcon: ValueListenableBuilder<TextEditingValue>(
            valueListenable: _controller,
            builder: (context, value, child) {
              if (value.text.isNotEmpty) {
                return IconButton(
                  tooltip: 'Wyczyść',
                  icon: const Icon(Icons.clear),
                  onPressed: _clear,
                );
              }
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
  }
}
