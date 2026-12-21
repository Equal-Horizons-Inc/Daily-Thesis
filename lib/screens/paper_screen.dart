import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/paper.dart';
import '../models/streak_data.dart';
import '../models/user_profile.dart';
import '../services/clock_skew.dart';
import '../services/dismissed_papers_storage.dart';
import '../services/feedback_storage.dart';
import '../services/interest_matcher.dart';
import '../services/ios_speech_voice.dart';
import '../services/liked_papers_storage.dart';
import '../services/local_recommendation_service.dart';
import '../services/paper_buffer_storage.dart';
import '../services/paper_history_storage.dart';
import '../services/paper_speech_text.dart';
import '../services/paper_service.dart';
import '../services/profile_storage.dart';
import '../services/saved_papers_storage.dart';
import '../services/streak_service.dart';
import '../theme/app_theme.dart';
import '../widgets/math_text.dart';
import '../widgets/paper_header.dart';
import '../widgets/preprint_disclaimer.dart';
import '../widgets/press_button.dart';
import '../widgets/reveal.dart';
import '../widgets/shimmer_loader.dart';
import '../widgets/streak_badge.dart';
import '../widgets/streak_celebration.dart';
import 'history_screen.dart';
import 'library_screen.dart';
import 'settings_screen.dart';

class PaperScreen extends StatefulWidget {
  const PaperScreen({super.key});

  @override
  State<PaperScreen> createState() => _PaperScreenState();
}

class _PaperScreenState extends State<PaperScreen> with WidgetsBindingObserver {
  final _service = PaperService();
  final _recommendationService = LocalRecommendationService();
  final _profileStorage = ProfileStorage();
  final _historyStorage = PaperHistoryStorage();
  final _feedbackStorage = FeedbackStorage();
  final _likedStorage = LikedPapersStorage();
  final _savedPapersStorage = SavedPapersStorage();
  final _dismissedStorage = DismissedPapersStorage();
  final _bufferStorage = PaperBufferStorage();
  final _streakService = StreakService();
  final _speech = FlutterTts();
  bool _isSpeaking = false;
  int _speechSession = 0;

  UserProfile? _profile;
  List<String>? _selectedSubjects;
  Paper? _paper;
  bool _isLoading = true;
  bool _hasError = false;
  String _errorTitle = '';
  String _errorMessage = '';
  bool _isOffline = false;

  DateTime? _lastLoadedDay;
  Map<String, int> _dislikeCounts = {};
  String? _currentSubject;
  int _subjectRotationIndex = 0;
  int _attempt = 0;
  bool _isFetchingPaper = false;
  final Set<String> _shownUrlsToday = {};

  Set<String> _likedUrls = {};
  Set<String> _savedUrls = {};

  bool get _isCurrentLiked =>
      _paper != null && _likedUrls.contains(_paper!.url);
  bool get _isCurrentSaved =>
      _paper != null && _savedUrls.contains(_paper!.url);

  StreakData _streakData = const StreakData();
  Timer? _sessionTimer;
  bool _streakLoggedToday = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadSavedFlags());
    unawaited(_loadProfileAndFetch());
    unawaited(_initStreak());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sessionTimer?.cancel();
    if (_isSpeaking) unawaited(_stopSpeaking(updateUi: false));
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkForNewDay();
      unawaited(_initStreak());
    } else {
      if (_isSpeaking) unawaited(_stopSpeaking());
      _sessionTimer?.cancel();
      _sessionTimer = null;
    }
  }

  // ─── Streak Lifecycle ───────────────────────────────────────────────────────

  Future<void> _initStreak() async {
    final result = await _streakService.evaluateOnOpen();
    final data = await _streakService.getStreakData();
    if (!mounted) return;

    setState(() => _streakData = data);

    if (result.freezeConsumed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          showFreezeUsedPopup(context, currentStreak: result.currentStreak);
        }
      });
    } else if (result.streakBroken) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          showStreakBrokenPopup(context, previousStreak: result.previousStreak);
        }
      });
    }

    _streakLoggedToday = await _streakService.hasLoggedToday();
    if (!mounted) return;

    _sessionTimer?.cancel();
    if (!_streakLoggedToday) {
      _sessionTimer = Timer(
        const Duration(minutes: 1),
        _onSessionThresholdReached,
      );
    }
  }

  Future<void> _onSessionThresholdReached() async {
    _sessionTimer = null;
    final result = await _streakService.recordActivity();
    final data = await _streakService.getStreakData();
    if (!mounted) return;

    _streakLoggedToday = true;
    setState(() => _streakData = data);

    await showStreakIncreasedPopup(
      context,
      oldStreak: result.previousStreak,
      newStreak: result.currentStreak,
    );
    if (result.milestoneHit != null && mounted) {
      await showMilestonePopup(context, milestoneDays: result.milestoneHit!);
    }
  }

  // ─── Feed & Storage ─────────────────────────────────────────────────────────

  Future<void> _loadSavedFlags() async {
    final results = await Future.wait([
      _likedStorage.load(),
      _savedPapersStorage.loadUrls(),
    ]);
    if (!mounted) return;
    setState(() {
      _likedUrls = results[0];
      _savedUrls = results[1];
    });
  }

  void _markLoadedToday() => _lastLoadedDay = DateTime.now();

  void _checkForNewDay() {
    if (_lastLoadedDay == null || _isLoading) return;
    final now = DateTime.now();
    final sameDay =
        _lastLoadedDay!.year == now.year &&
        _lastLoadedDay!.month == now.month &&
        _lastLoadedDay!.day == now.day;
    if (!sameDay) {
      unawaited(fetchDailyPaper());
    }
  }

  Future<void> _loadProfileAndFetch() async {
    final profile = await _profileStorage.load();
    if (!mounted) return;

    setState(() {
      _profile = profile;
      _selectedSubjects = profile?.matchedSubjects;
    });

    final history = await _historyStorage.load();
    final now = DateTime.now();
    final todayEntry = history.cast<PaperHistoryEntry?>().firstWhere((entry) {
      if (entry == null) return false;
      final viewedAt = entry.viewedAt;
      final isToday =
          viewedAt.year == now.year &&
          viewedAt.month == now.month &&
          viewedAt.day == now.day;
      return isToday && entry.status != PaperFeedbackStatus.disliked;
    }, orElse: () => null);

    if (todayEntry != null) {
      _dislikeCounts = await _feedbackStorage.loadDislikeCounts();
      final subjects = _selectedSubjects ?? const [];
      _currentSubject = subjects.isEmpty
          ? null
          : InterestMatcher.subjectForToday(
              subjects,
              dislikeCounts: _dislikeCounts,
            );
      if (!mounted) return;
      setState(() {
        _paper = todayEntry.paper;
        _isLoading = false;
        _hasError = false;
        _isOffline = false;
      });
      _markLoadedToday();
      unawaited(_refillBuffer());
      return;
    }

    await fetchDailyPaper();
  }

  Future<bool> _hasConnection() async {
    final result = await Connectivity().checkConnectivity();
    return !result.contains(ConnectivityResult.none);
  }

  Future<Set<String>> _excludedUrls() async {
    final results = await Future.wait([
      _historyStorage.load(),
      _dismissedStorage.load(),
    ]);
    final history = results[0] as List<PaperHistoryEntry>;
    final dismissed = results[1] as Set<String>;
    return {
      ..._shownUrlsToday,
      ...dismissed,
      ...history.map((e) => e.paper.url),
    };
  }

  Future<void> _refillBuffer() async {
    try {
      if (await _bufferStorage.count() >= PaperBufferStorage.targetSize) {
        return;
      }

      final excludeUrls = await _excludedUrls();
      final subjects = (_selectedSubjects == null || _selectedSubjects!.isEmpty)
          ? const ['all']
          : _selectedSubjects!;

      for (final subject in subjects) {
        if (await _bufferStorage.count() >= PaperBufferStorage.targetSize) {
          break;
        }
        final candidates = await _service.fetchCandidates(
          subject: subject == 'all' ? null : subject,
          excludeUrls: excludeUrls,
        );
        final ranked = await _recommendationService.rank(
          candidates,
          interests: _profile?.interests ?? const [],
        );
        await _bufferStorage.addIfRoom(ranked, excludeUrls: excludeUrls);
      }
    } catch (_) {
      // Best-effort offline queue refill.
    }
  }

  Future<bool> _tryServeFromBuffer() async {
    final buffered = await _bufferStorage.popNext();
    if (buffered == null) return false;

    await _historyStorage.saveDailyRecommendation(buffered);
    if (!mounted) return true;
    setState(() {
      _paper = buffered;
      _isOffline = true;
      _hasError = false;
      _isLoading = false;
    });
    _markLoadedToday();
    return true;
  }

  Future<void> fetchDailyPaper() async {
    if (_isFetchingPaper) return;
    _isFetchingPaper = true;
    if (_isSpeaking) unawaited(_stopSpeaking());

    setState(() {
      _isLoading = true;
      _hasError = false;
      _isOffline = false;
    });

    _shownUrlsToday.clear();
    _attempt = 0;
    _subjectRotationIndex = 0;

    try {
      _dislikeCounts = await _feedbackStorage.loadDislikeCounts();
      final subjects = _selectedSubjects ?? const [];
      _currentSubject = subjects.isEmpty
          ? null
          : InterestMatcher.subjectForToday(
              subjects,
              dislikeCounts: _dislikeCounts,
            );

      final selected = await _resolvePaper(subject: _currentSubject);
      await _historyStorage.saveDailyRecommendation(selected);
      if (!mounted) return;

      setState(() {
        _paper = selected;
        _isOffline = false;
        _isLoading = false;
      });
      _markLoadedToday();
      unawaited(_refillBuffer());
    } on _OfflineQueueEmptyException catch (e) {
      if (await _tryServeFromBuffer()) return;
      _setErrorState('Offline', e.message);
    } on ClockSkewException {
      if (await _tryServeFromBuffer()) return;
      _setErrorState(
        'Date & Time Incorrect',
        'Your device date and time appear to be set incorrectly, which is '
            'blocking secure connections. Turn on automatic date & time in '
            'your device Settings, then try again.',
      );
    } on Exception catch (e) {
      if (await _tryServeFromBuffer()) return;
      _setErrorState('Connection Error', e.toString());
    } finally {
      _isFetchingPaper = false;
    }
  }

  Future<void> _getAnotherPaper() async {
    if (_isFetchingPaper) return;
    _isFetchingPaper = true;
    if (_isSpeaking) unawaited(_stopSpeaking());

    setState(() {
      _isLoading = true;
      _hasError = false;
    });

    try {
      if (_paper != null) _shownUrlsToday.add(_paper!.url);

      final subjects = _selectedSubjects ?? const [];
      final nextSubject = subjects.length > 1
          ? subjects[(_subjectRotationIndex =
                (_subjectRotationIndex + 1) % subjects.length)]
          : (_currentSubject ?? 'all');

      final selected = await _resolvePaper(
        subject: nextSubject == 'all' ? null : nextSubject,
        fallbackSubject: nextSubject,
        isRotation: true,
      );

      await _historyStorage.saveDailyRecommendation(selected);
      if (!mounted) return;

      setState(() {
        _paper = selected;
        _currentSubject = nextSubject;
        _isOffline = false;
        _isLoading = false;
      });
      _markLoadedToday();
      unawaited(_refillBuffer());
    } on _OfflineQueueEmptyException catch (e) {
      if (await _tryServeFromBuffer()) return;
      _setErrorState('Offline', e.message);
    } on ClockSkewException {
      if (await _tryServeFromBuffer()) return;
      _setErrorState(
        'Date & Time Incorrect',
        'Your device date and time appear to be set incorrectly, which is '
            'blocking secure connections. Turn on automatic date & time in '
            'your device Settings, then try again.',
      );
    } on Exception catch (e) {
      if (await _tryServeFromBuffer()) return;
      _setErrorState('Connection Error', e.toString());
    } finally {
      _isFetchingPaper = false;
    }
  }

  Future<Paper> _resolvePaper({
    required String? subject,
    String fallbackSubject = 'all',
    bool isRotation = false,
  }) async {
    if (!await _hasConnection()) {
      throw const _OfflineQueueEmptyException(
        "You're offline and don't have any saved papers queued. Connect once "
        'to build up an offline reading buffer.',
      );
    }

    final excludeUrls = await _excludedUrls();
    final candidates = await _service.fetchCandidates(
      subject: subject,
      excludeUrls: excludeUrls,
    );
    final ranked = await _recommendationService.choose(
      candidates,
      interests: _profile?.interests ?? const [],
    );

    if (ranked != null) return ranked;

    if (isRotation) {
      return _service.fetchAnotherPaper(
        subject: fallbackSubject,
        attempt: _attempt++,
        excludeUrls: excludeUrls,
      );
    }

    return _service.fetchDailyPaper(
      matchedSubjects: _selectedSubjects,
      dislikeCounts: _dislikeCounts,
      excludeUrls: excludeUrls,
    );
  }

  void _setErrorState(String title, String message) {
    if (!mounted) return;
    setState(() {
      _errorTitle = title;
      _errorMessage = message;
      _hasError = true;
      _isLoading = false;
    });
  }

  // ─── Feedback & External Actions ────────────────────────────────────────────

  Future<void> _stopSpeaking({bool updateUi = true}) async {
    _speechSession++;
    if (_isSpeaking && mounted && updateUi) setState(() => _isSpeaking = false);
    try {
      await _speech.stop();
    } on Exception {
      // The speech engine may be unavailable on this platform.
    }
  }

  Future<void> _toggleSpeaking() async {
    if (_isSpeaking) {
      await _stopSpeaking();
      return;
    }
    final paper = _paper;
    if (paper == null || _hasError || _isLoading) return;
    final session = ++_speechSession;
    setState(() => _isSpeaking = true);
    try {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        await configureIosSpeechVoice(_speech);
      }
      await _speech.awaitSpeakCompletion(true);
      for (final chunk in paperSpeechChunks(paper.title, paper.abstract)) {
        if (session != _speechSession) break;
        final result = await _speech.speak(chunk);
        if (result != 1) throw StateError('Speech could not start');
      }
    } on Object {
      if (mounted && session == _speechSession) {
        _showSnack('Could not play audio on this device');
      }
    } finally {
      if (mounted && session == _speechSession) {
        setState(() => _isSpeaking = false);
      }
    }
  }

  Future<void> _notForMe() async {
    final paper = _paper;
    if (paper == null || _hasError || _isLoading) return;

    if (_currentSubject != null) {
      await _feedbackStorage.recordNotForMe(_currentSubject!);
      _dislikeCounts[_currentSubject!] =
          (_dislikeCounts[_currentSubject!] ?? 0) + 1;
    }

    await _dismissedStorage.add(paper.url);
    await _historyStorage.updateStatus(paper.url, PaperFeedbackStatus.disliked);
    await _recommendationService.recordDismissal(paper);
    await _getAnotherPaper();
  }

  Future<void> _toggleLike() async {
    final paper = _paper;
    if (paper == null || _hasError) return;

    final liked = !_likedUrls.contains(paper.url);
    setState(() {
      if (liked) {
        _likedUrls.add(paper.url);
      } else {
        _likedUrls.remove(paper.url);
      }
    });

    await _likedStorage.setLiked(paper.url, liked);
    if (liked) {
      await _recommendationService.recordLike(paper);
    } else {
      await _recommendationService.removeLike(paper);
    }
    await _historyStorage.updateStatus(
      paper.url,
      liked ? PaperFeedbackStatus.liked : PaperFeedbackStatus.none,
    );
  }

  Future<void> _toggleSavedPaper() async {
    final paper = _paper;
    if (paper == null || _hasError || paper.url.isEmpty) return;

    final saved = !_savedUrls.contains(paper.url);
    setState(() {
      if (saved) {
        _savedUrls.add(paper.url);
      } else {
        _savedUrls.remove(paper.url);
      }
    });

    if (saved) {
      await _savedPapersStorage.save(paper);
    } else {
      await _savedPapersStorage.remove(paper.url);
    }
    if (!mounted) return;
    _showSnack(saved ? 'Saved to Library' : 'Removed from Library');
  }

  Future<void> _openPaperLink() async {
    final url = _paper?.url;
    if (url == null || url.isEmpty) return;

    final uri = Uri.parse(url);
    final launchUri = uri.hasScheme ? uri : Uri.parse('https://$url');
    final opened = await launchUrl(
      launchUri,
      mode: LaunchMode.externalApplication,
    );
    if (!opened && mounted) {
      _showSnack('Could not open the publication link');
    }
  }

  Future<void> _copyCitation() async {
    final paper = _paper;
    if (paper == null || _hasError) return;
    await Clipboard.setData(ClipboardData(text: paper.citation()));
    if (!mounted) return;
    _showSnack('Citation copied to clipboard');
  }

  Future<void> _sharePaper() async {
    final paper = _paper;
    if (paper == null || _hasError) return;

    final shareText = [
      paper.title,
      if (paper.authors.isNotEmpty) paper.authors,
      if (paper.journal.isNotEmpty)
        paper.publishYear != null
            ? '${paper.journal}, ${paper.publishYear}'
            : paper.journal,
      paper.url,
    ].where((line) => line.isNotEmpty).join('\n');

    final size = MediaQuery.sizeOf(context);
    await Share.share(
      shareText,
      subject: paper.title,
      sharePositionOrigin: Rect.fromLTWH(0, 0, size.width, size.height),
    );
  }

  Future<void> _discussWithChatGPT() async {
    final paper = _paper;
    if (paper == null || _hasError) return;

    const maxAbstractChars = 1200;
    final abstract = paper.abstract.length > maxAbstractChars
        ? '${paper.abstract.substring(0, maxAbstractChars)}...'
        : paper.abstract;

    final prompt = StringBuffer()
      ..writeln(
        'Can you explain this paper in plain language and walk me through its key contributions?',
      )
      ..writeln()
      ..writeln('Title: ${paper.title}');
    if (paper.authors.isNotEmpty) {
      prompt.writeln('Authors: ${paper.authors}');
    }
    prompt
      ..writeln('Abstract: $abstract')
      ..write('Link: ${paper.url}');

    final uri = Uri.https('chatgpt.com', '/', {'q': prompt.toString()});
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      _showSnack('Could not open ChatGPT');
    }
  }

  void _showSnack(String message) {
    final palette = AppPalette.of(context);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: palette.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: palette.border),
          ),
          content: Text(
            message,
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      );
  }

  // ─── Navigation & Sheet ─────────────────────────────────────────────────────

  Future<void> _openSettings() async {
    if (_profile == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            SettingsScreen(profile: _profile!, onSaved: _loadProfileAndFetch),
      ),
    );
  }

  Future<void> _openHistory() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const HistoryScreen()));
  }

  Future<void> _openLibrary() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const LibraryScreen()));
    await _loadSavedFlags();
  }

  Future<void> _openActionsMenu() async {
    final palette = AppPalette.of(context);

    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 240),
        reverseDuration: Duration(milliseconds: 200),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 28),
        child: Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: palette.border.withValues(alpha: 0.6)),
            boxShadow: [
              BoxShadow(
                color: palette.shadow,
                blurRadius: 22,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: palette.border,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(height: 16),
              _MenuAction(
                icon: Icons.refresh_rounded,
                label: 'Reload Recommendation',
                onTap: () => Navigator.of(context).pop('reload'),
              ),
              const SizedBox(height: 8),
              _MenuAction(
                icon: Icons.history_rounded,
                label: 'Reading History',
                onTap: () => Navigator.of(context).pop('history'),
              ),
              const SizedBox(height: 8),
              _MenuAction(
                icon: Icons.bookmarks_outlined,
                label: 'Library',
                onTap: () => Navigator.of(context).pop('library'),
              ),
              const SizedBox(height: 8),
              _MenuAction(
                icon: Icons.tune_rounded,
                label: 'Preferences & Feeds',
                onTap: () => Navigator.of(context).pop('settings'),
              ),
            ],
          ),
        ),
      ),
    );

    if (!mounted || action == null) return;
    switch (action) {
      case 'reload':
        if (!_isLoading) await fetchDailyPaper();
        break;
      case 'history':
        await _openHistory();
        break;
      case 'library':
        await _openLibrary();
        break;
      case 'settings':
        await _openSettings();
        break;
    }
  }

  // ─── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leadingWidth: 112,
        leading: Padding(
          padding: const EdgeInsets.only(left: 16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: StreakBadge(streakData: _streakData),
          ),
        ),
        title: Text(
          'DAILY THESIS',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            letterSpacing: 2.5,
            fontSize: 11,
            color: palette.textPrimary,
          ),
        ),
        actions: [
          if (!_isLoading && !_hasError && _paper != null)
            IconButton(
              tooltip: _isSpeaking ? 'Stop listening' : 'Listen to paper',
              icon: Icon(
                _isSpeaking
                    ? Icons.stop_circle_outlined
                    : Icons.volume_up_outlined,
                size: 22,
                color: palette.textPrimary,
              ),
              onPressed: _toggleSpeaking,
            ),
          IconButton(
            icon: Icon(
              Icons.menu_rounded,
              size: 22,
              color: palette.textPrimary,
            ),
            onPressed: _openActionsMenu,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          color: palette.textPrimary,
          backgroundColor: palette.surface,
          onRefresh: fetchDailyPaper,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(28, 12, 28, 40),
                  child: AnimatedSwitcher(
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 240),
                    reverseDuration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeIn,
                    child: _isLoading
                        ? const RepaintBoundary(
                            key: ValueKey('shimmer'),
                            child: SizedBox(
                              width: double.infinity,
                              height: 500,
                              child: ShimmerLoader(),
                            ),
                          )
                        : RepaintBoundary(
                            key: const ValueKey('content'),
                            child: _buildContent(palette),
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

  Widget _buildContent(AppPalette palette) {
    final paper = _paper;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PaperHeader(
          hasError: _hasError,
          errorTitle: _errorTitle,
          profile: _profile,
          isOffline: _isOffline,
          paper: paper,
        ),
        Reveal(
          delay: const Duration(milliseconds: 120),
          child: MathText(
            _hasError ? _errorMessage : (paper?.abstract ?? ''),
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 16,
              height: 1.68,
              fontWeight: FontWeight.w400,
            ),
          ),
        ),
        if (!_hasError && paper != null && paper.isPreprint) ...[
          const SizedBox(height: 20),
          Reveal(
            delay: const Duration(milliseconds: 160),
            child: PreprintDisclaimer(sourceName: paper.sourceDisplayName),
          ),
        ],
        const SizedBox(height: 36),
        if (!_hasError && paper != null) ...[
          if (paper.url.isNotEmpty)
            Reveal(
              delay: const Duration(milliseconds: 200),
              child: PressButton(
                onPressed: _openPaperLink,
                child: Container(
                  width: double.infinity,
                  height: 52,
                  decoration: BoxDecoration(
                    color: palette.buttonPrimary,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'Read Full Publication',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: palette.buttonPrimaryText,
                          letterSpacing: 0.2,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 16,
                        color: palette.buttonPrimaryText.withValues(alpha: 0.8),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              _ToggleActionButton(
                icon: _isCurrentSaved
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_border_rounded,
                label: 'Save',
                active: _isCurrentSaved,
                palette: palette,
                hapticFeedback: HapticFeedback.mediumImpact,
                onPressed: _toggleSavedPaper,
              ),
              const SizedBox(width: 8),
              _ToggleActionButton(
                icon: _isCurrentLiked
                    ? Icons.thumb_up_rounded
                    : Icons.thumb_up_outlined,
                label: 'Like',
                active: _isCurrentLiked,
                palette: palette,
                hapticFeedback: HapticFeedback.mediumImpact,
                onPressed: _toggleLike,
              ),
              const SizedBox(width: 8),
              _ToggleActionButton(
                icon: Icons.skip_next_rounded,
                label: 'Skip',
                active: false,
                palette: palette,
                onPressed: _notForMe,
              ),
            ],
          ),
          const SizedBox(height: 24),
          Divider(height: 1, color: palette.border.withValues(alpha: 0.65)),
          const SizedBox(height: 12),
          Row(
            children: [
              _UtilityButton(
                icon: Icons.format_quote_rounded,
                label: 'Cite',
                onPressed: _copyCitation,
                palette: palette,
              ),
              const SizedBox(width: 8),
              _UtilityButton(
                icon: Icons.ios_share_rounded,
                label: 'Share',
                onPressed: _sharePaper,
                palette: palette,
              ),
              const SizedBox(width: 8),
              _UtilityButton(
                icon: Icons.chat_bubble_outline_rounded,
                label: 'Discuss',
                onPressed: _discussWithChatGPT,
                palette: palette,
              ),
            ],
          ),
        ],
        if (_hasError)
          Reveal(
            delay: const Duration(milliseconds: 120),
            child: PressButton(
              onPressed: () {
                unawaited(fetchDailyPaper());
              },
              child: Container(
                width: double.infinity,
                height: 52,
                decoration: BoxDecoration(
                  border: Border.all(color: palette.textPrimary, width: 1.25),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Text(
                  'Try Again',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _OfflineQueueEmptyException implements Exception {
  final String message;
  const _OfflineQueueEmptyException(this.message);

  @override
  String toString() => message;
}

class _ToggleActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final AppPalette palette;
  final VoidCallback onPressed;
  final Future<void> Function()? hapticFeedback;

  const _ToggleActionButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.palette,
    required this.onPressed,
    this.hapticFeedback = HapticFeedback.lightImpact,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: PressButton(
        onPressed: onPressed,
        hapticFeedback: hapticFeedback,
        child: Container(
          height: 46,
          decoration: BoxDecoration(
            color: active
                ? palette.textPrimary.withValues(alpha: 0.08)
                : palette.buttonSecondary,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active
                  ? palette.textPrimary
                  : palette.buttonSecondaryBorder,
              width: active ? 1.4 : 1.0,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: active
                    ? palette.textPrimary
                    : palette.buttonSecondaryText,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: active
                      ? palette.textPrimary
                      : palette.buttonSecondaryText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UtilityButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final AppPalette palette;

  const _UtilityButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: PressButton(
        onPressed: onPressed,
        child: Container(
          height: 42,
          decoration: BoxDecoration(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: palette.textSecondary),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: palette.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _MenuAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Material(
      color: palette.buttonSecondary,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(icon, size: 18, color: palette.buttonSecondaryText),
              const SizedBox(width: 12),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: palette.buttonSecondaryText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
