import 'dart:async';

import 'package:daily_thesis/services/context_window_service.dart';
import 'package:daily_thesis/widgets/context_window.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _DeferredContextService extends ContextWindowService {
  final requests = <String, Completer<PaperContext>>{};

  @override
  Future<PaperContext> fetchContext({
    required String paperId,
    required String title,
    required String abstract,
    String? field,
  }) => (requests[paperId] = Completer<PaperContext>()).future;
}

void main() {
  testWidgets('ignores results from a previous paper', (tester) async {
    final service = _DeferredContextService();
    Widget screen(String id) => MaterialApp(
      home: Scaffold(
        body: ContextWindow(
          paperId: id,
          title: id,
          abstract: id,
          startExpanded: true,
          service: service,
        ),
      ),
    );

    await tester.pumpWidget(screen('first'));
    await tester.pumpWidget(screen('second'));
    service.requests['first']!.complete(
      const PaperContext(summary: 'Old summary', keyTerms: [], cached: false),
    );
    await tester.pump();
    expect(find.text('Old summary'), findsNothing);
    service.requests['second']!.complete(
      const PaperContext(summary: 'New summary', keyTerms: [], cached: false),
    );
    await tester.pumpAndSettle();
    expect(find.text('New summary'), findsOneWidget);
  });
}
