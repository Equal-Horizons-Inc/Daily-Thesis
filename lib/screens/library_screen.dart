import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/saved_papers_storage.dart';
import '../theme/app_theme.dart';
import '../utils/display_date.dart';
import '../widgets/math_text.dart';

/// A searchable collection of papers the reader explicitly saved to revisit.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final _storage = SavedPapersStorage();
  final _searchController = TextEditingController();
  List<SavedPaperEntry> _entries = const [];
  bool _isLoading = true;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _loadEntries();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadEntries() async {
    try {
      final entries = await _storage.load();
      if (!mounted) return;
      setState(() {
        _entries = entries;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not load your Library')),
      );
    }
  }

  Future<void> _refresh() async {
    try {
      final entries = await _storage.load();
      if (mounted) setState(() => _entries = entries);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not refresh your Library')),
        );
      }
    }
  }

  Future<void> _remove(SavedPaperEntry entry) async {
    HapticFeedback.lightImpact();
    setState(() {
      _entries = _entries
          .where((item) => item.paper.url != entry.paper.url)
          .toList();
    });
    try {
      await _storage.remove(entry.paper.url);
    } catch (_) {
      if (!mounted) return;
      _insertEntry(entry);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not remove this paper')),
      );
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Removed from Library'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => _restore(entry),
          ),
        ),
      );
  }

  void _insertEntry(SavedPaperEntry entry) {
    setState(() {
      _entries = [
        ..._entries.where((item) => item.paper.url != entry.paper.url),
        entry,
      ]..sort((a, b) => b.savedAt.compareTo(a.savedAt));
    });
  }

  Future<void> _restore(SavedPaperEntry entry) async {
    HapticFeedback.selectionClick();
    try {
      await _storage.restore(entry);
      if (mounted) _insertEntry(entry);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not restore this paper')),
        );
      }
    }
  }

  Future<void> _openPaper(String url) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return;
    final uri = Uri.tryParse(trimmed);
    final launchUri = (uri != null &&
            uri.hasScheme &&
            (uri.scheme == 'http' || uri.scheme == 'https'))
        ? uri
        : Uri.tryParse('https://$trimmed');
    if (launchUri == null) return;

    if (!await launchUrl(launchUri, mode: LaunchMode.externalApplication) &&
        mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the publication link')),
      );
    }
  }

  bool _matches(SavedPaperEntry entry) {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return true;
    final paper = entry.paper;
    return '${paper.title} ${paper.authors} ${paper.journal} ${paper.sourceDisplayName}'
        .toLowerCase()
        .contains(query);
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final entries = _entries.where(_matches).toList();
    final hasQuery = _query.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'LIBRARY',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            letterSpacing: 2.0,
            fontSize: 13,
            color: palette.textPrimary,
          ),
        ),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (value) => setState(() => _query = value),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Search saved papers',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: hasQuery
                          ? IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: palette.surfaceRaised,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: palette.borderSoft),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: palette.borderSoft),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: entries.isEmpty
                      ? _EmptyLibrary(hasSearch: hasQuery)
                      : RefreshIndicator(
                          onRefresh: _refresh,
                          child: ListView.separated(
                            padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                            itemCount: entries.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, index) => _LibraryCard(
                              entry: entries[index],
                              onOpen: () =>
                                  _openPaper(entries[index].paper.url),
                              onRemove: () => _remove(entries[index]),
                            ),
                          ),
                        ),
                ),
              ],
            ),
    );
  }
}

class _EmptyLibrary extends StatelessWidget {
  final bool hasSearch;

  const _EmptyLibrary({required this.hasSearch});

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.bookmark_border_rounded,
              size: 40,
              color: palette.textTertiary,
            ),
            const SizedBox(height: 14),
            Text(
              hasSearch
                  ? 'No saved papers match that search.'
                  : 'Your Library is ready for the papers you want to revisit.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                color: palette.textSecondary,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LibraryCard extends StatelessWidget {
  final SavedPaperEntry entry;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  const _LibraryCard({
    required this.entry,
    required this.onOpen,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final textTheme = Theme.of(context).textTheme;
    final paper = entry.paper;
    final date = formatDisplayDate(entry.savedAt);

    return Material(
      color: palette.surfaceRaised,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: paper.url.isEmpty ? null : onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MathText(
                      paper.title,
                      style: (textTheme.titleMedium ?? const TextStyle()).copyWith(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                        color: palette.textPrimary,
                      ),
                    ),
                    if (paper.authors.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        paper.authors,
                        style: TextStyle(
                          fontSize: 14,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Text(
                      'Saved $date${paper.journal.isEmpty ? '' : ' · ${paper.journal}'}',
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.textTertiary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Remove from Library',
                enableFeedback: false,
                icon: Icon(
                  Icons.bookmark_remove_outlined,
                  color: palette.textSecondary,
                ),
                onPressed: onRemove,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
