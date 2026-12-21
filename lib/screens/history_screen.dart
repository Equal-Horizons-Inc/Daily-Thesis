import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/paper_history_storage.dart';
import '../theme/app_theme.dart';
import '../utils/display_date.dart';
import '../widgets/math_text.dart';

class _StatusBadge extends StatelessWidget {
  final PaperFeedbackStatus status;
  final AppPalette palette;

  const _StatusBadge({required this.status, required this.palette});

  @override
  Widget build(BuildContext context) {
    final liked = status == PaperFeedbackStatus.liked;
    final color = liked ? const Color(0xffe64b87) : palette.textSecondary;
    final icon = liked ? Icons.favorite_rounded : Icons.thumb_down_rounded;
    final label = liked ? 'Liked' : 'Not for me';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: liked ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: liked ? 0.28 : 0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final _storage = PaperHistoryStorage();
  late Future<List<PaperHistoryEntry>> _entriesFuture;

  @override
  void initState() {
    super.initState();
    _entriesFuture = _storage.load();
  }

  Future<void> _refresh() async {
    setState(() {
      _entriesFuture = _storage.load();
    });
  }

  Future<void> _openPaper(String url) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return;

    final uri = Uri.tryParse(trimmed);
    final launchUri =
        (uri != null &&
            uri.hasScheme &&
            (uri.scheme == 'http' || uri.scheme == 'https'))
        ? uri
        : Uri.tryParse('https://$trimmed');

    if (launchUri == null) return;

    final opened = await launchUrl(
      launchUri,
      mode: LaunchMode.externalApplication,
    );
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the publication link')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'HISTORY',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            letterSpacing: 2.0,
            fontSize: 13,
            color: palette.textPrimary,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(
              Icons.refresh_rounded,
              size: 20,
              color: palette.textPrimary,
            ),
            onPressed: _refresh,
          ),
        ],
      ),
      body: FutureBuilder<List<PaperHistoryEntry>>(
        future: _entriesFuture,
        builder: (context, snapshot) {
          final entries = snapshot.data ?? const [];

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (entries.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  'No history yet. Papers you open will appear here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    color: palette.textSecondary,
                    height: 1.5,
                  ),
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(20),
            itemCount: entries.length,
            separatorBuilder: (context, _) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final entry = entries[index];
              final paper = entry.paper;

              return Material(
                color: palette.surfaceRaised,
                borderRadius: BorderRadius.circular(16),
                shadowColor: palette.shadow,
                elevation: 1,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: paper.url.isEmpty ? null : () => _openPaper(paper.url),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: MathText(
                                paper.title,
                                style:
                                    (textTheme.titleMedium ?? const TextStyle())
                                        .copyWith(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w600,
                                          height: 1.3,
                                          color: palette.textPrimary,
                                        ),
                              ),
                            ),
                            if (entry.status != PaperFeedbackStatus.none) ...[
                              const SizedBox(width: 8),
                              _StatusBadge(
                                status: entry.status,
                                palette: palette,
                              ),
                            ],
                          ],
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
                          'Recommended ${formatDisplayDate(entry.viewedAt)}',
                          style: TextStyle(
                            fontSize: 12,
                            color: palette.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
