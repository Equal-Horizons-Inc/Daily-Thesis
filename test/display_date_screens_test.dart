import 'dart:convert';

import 'package:daily_thesis/models/paper.dart';
import 'package:daily_thesis/screens/history_screen.dart';
import 'package:daily_thesis/screens/library_screen.dart';
import 'package:daily_thesis/services/paper_history_storage.dart';
import 'package:daily_thesis/services/saved_papers_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Library and History display dates in the same format', (
    tester,
  ) async {
    const paper = Paper(
      title: 'Example paper',
      abstract: 'Abstract',
      authors: 'Author',
      journal: '',
      url: 'https://example.com',
      source: 'arxiv',
    );
    final date = DateTime(2026, 1, 5);
    SharedPreferences.setMockInitialValues({
      'saved_papers_v1': jsonEncode([
        SavedPaperEntry(paper: paper, savedAt: date).toJson(),
      ]),
      'paper_history_v1': jsonEncode([
        PaperHistoryEntry(paper: paper, viewedAt: date).toJson(),
      ]),
    });
    await tester.pumpWidget(const MaterialApp(home: LibraryScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Saved 01/05/2026'), findsOneWidget);

    await tester.pumpWidget(const MaterialApp(home: HistoryScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Recommended 01/05/2026'), findsOneWidget);
  });
}
