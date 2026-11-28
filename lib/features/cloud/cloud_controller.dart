import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/db/app_database.dart';
import '../../core/theme/theme_config.dart';
import '../categories/models/category.dart';
import '../projects/models/focus_session.dart';
import '../projects/models/project.dart';
import '../tasks/models/completion_event.dart';
import '../tasks/models/task.dart';
import 'cloud_config.dart';
import 'sync/kinds/file_kinds.dart';
import 'sync/kinds/isar_kinds.dart';
import 'sync/supabase_remote.dart';
import 'sync/sync_engine.dart';
import 'sync/sync_state.dart';

class CloudState {
  /// Config has been read from disk (even if there is none).
  final bool loaded;

  /// Startup is complete: config read, project connected and any saved
  /// sign-in restored. Until then the UI should show a splash, not a login.
  final bool ready;
  final CloudConfig? config;
  final String? email;
  final SyncStatus sync;

  /// A sign-in / sign-up / connect call is in flight.
  final bool busy;
  final String? message;
  final bool messageIsError;

  const CloudState({
    this.loaded = false,
    this.ready = false,
    this.config,
    this.email,
    this.sync = const SyncStatus(SyncPhase.signedOut),
    this.busy = false,
    this.message,
    this.messageIsError = false,
  });

  bool get configured => config != null;
  bool get signedIn => email != null;

  CloudState copyWith({
    bool? loaded,
    bool? ready,
    CloudConfig? config,
    bool clearConfig = false,
    String? email,
    bool clearEmail = false,
    SyncStatus? sync,
    bool? busy,
    String? message,
    bool clearMessage = false,
    bool messageIsError = false,
  }) =>
      CloudState(
        loaded: loaded ?? this.loaded,
        ready: ready ?? this.ready,
        config: clearConfig ? null : (config ?? this.config),
        email: clearEmail ? null : (email ?? this.email),
        sync: sync ?? this.sync,
        busy: busy ?? this.busy,
        message: clearMessage ? null : (message ?? this.message),
        messageIsError: clearMessage ? false : messageIsError,
      );
}

final cloudProvider = StateNotifierProvider<CloudController, CloudState>((ref) => CloudController(ref));

class CloudController extends StateNotifier<CloudState> with WidgetsBindingObserver {
  CloudController(this._ref) : super(const CloudState());

  final Ref _ref;

  SyncEngine? _engine;
  StreamSubscription<AuthState>? _authSub;
  final List<StreamSubscription<void>> _watchers = [];
  RealtimeChannel? _channel;
  Timer? _debounce;
  Timer? _periodic;
  bool _started = false;
  bool _foreground = true;
  String? _connectedWith; // "url|key" Supabase was initialised with

  // ---------------------------------------------------------------------------
  // Startup
  // ---------------------------------------------------------------------------

  /// Safe to call repeatedly. Never throws: cloud problems must not stop the
  /// app from working offline.
  Future<void> start() async {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    try {
      final config = await CloudConfigStorage.load();
      state = state.copyWith(loaded: true, config: config);
      if (config != null) await _connect(config);
    } catch (e) {
      debugPrint('Flow cloud start failed: $e');
      state = state.copyWith(loaded: true);
    } finally {
      if (mounted) state = state.copyWith(ready: true);
    }
  }

  void clearMessage() => state = state.copyWith(clearMessage: true);

  Future<void> _connect(CloudConfig config) async {
    final url = CloudConfig.normalizeUrl(config.url)!;
    final fingerprint = '$url|${config.anonKey}';
    if (_connectedWith != null && _connectedWith != fingerprint) {
      await _teardownSession();
      await Supabase.instance.dispose();
      _connectedWith = null;
    }
    if (_connectedWith == null) {
      await Supabase.initialize(url: url, publishableKey: config.anonKey.trim());
      _connectedWith = fingerprint;
    }
    _engine ??= _buildEngine();
    _authSub?.cancel();
    _authSub = Supabase.instance.client.auth.onAuthStateChange.listen(_onAuth, onError: (_) {});
    _applyUser(Supabase.instance.client.auth.currentUser);
  }

  SyncEngine _buildEngine() {
    final engine = SyncEngine(
      remote: SupabaseRemoteStore(),
      media: SupabaseMediaStore(),
      stateStore: FileSyncStateStore(),
      localReady: () async => AppDatabase.isReady,
      kinds: [
        TaskKind(_ref),
        CategoryKind(_ref),
        ProjectKind(_ref),
        FocusSessionKind(_ref),
        CompletionKind(_ref),
        ThemeKind(_ref),
        ProfileKind(_ref),
        PracticeKind(_ref),
        CodingKind(_ref),
        AiSessionKind(_ref),
      ],
    );
    engine.status.addListener(() {
      if (mounted) state = state.copyWith(sync: engine.status.value);
    });
    return engine;
  }

  void _onAuth(AuthState s) => _applyUser(s.session?.user);

  void _applyUser(User? user) {
    if (!mounted) return;
    if (user == null) {
      _stopTriggers();
      state = state.copyWith(clearEmail: true, sync: const SyncStatus(SyncPhase.signedOut));
      return;
    }
    final wasSignedIn = state.signedIn;
    state = state.copyWith(email: user.email ?? 'signed in');
    if (!wasSignedIn) {
      _startTriggers(user.id);
      unawaited(syncNow());
    }
  }

  // ---------------------------------------------------------------------------
  // Settings actions
  // ---------------------------------------------------------------------------

  Future<void> saveConfig(String url, String anonKey) async {
    final cleanUrl = CloudConfig.normalizeUrl(url);
    if (cleanUrl == null) {
      _fail('That does not look like a Supabase project URL (https://xxxx.supabase.co).');
      return;
    }
    if (anonKey.trim().length <= 20) {
      _fail('The key looks too short. Copy the "anon public" key from Project Settings -> API.');
      return;
    }
    state = state.copyWith(busy: true, clearMessage: true);
    try {
      final config = CloudConfig(url: cleanUrl, anonKey: anonKey.trim());
      await CloudConfigStorage.save(config);
      state = state.copyWith(config: config);
      await _connect(config);
      state = state.copyWith(busy: false, message: 'Connected. Now sign in or create an account.');
    } catch (e) {
      state = state.copyWith(busy: false);
      _fail('Could not connect: ${_clean(e)}');
    }
  }

  Future<void> removeConfig() async {
    await signOut();
    await _teardownSession();
    if (_connectedWith != null) {
      await Supabase.instance.dispose();
      _connectedWith = null;
    }
    await CloudConfigStorage.clear();
    state = state.copyWith(clearConfig: true, clearEmail: true, clearMessage: true);
  }

  Future<void> signIn(String email, String password) async {
    if (!_validCredentials(email, password)) return;
    state = state.copyWith(busy: true, clearMessage: true);
    try {
      await Supabase.instance.client.auth.signInWithPassword(email: email.trim(), password: password);
      state = state.copyWith(busy: false);
    } on AuthException catch (e) {
      state = state.copyWith(busy: false);
      _fail(_authMessage(e));
    } catch (e) {
      state = state.copyWith(busy: false);
      _fail(_clean(e));
    }
  }

  Future<void> signUp(String email, String password) async {
    if (!_validCredentials(email, password)) return;
    state = state.copyWith(busy: true, clearMessage: true);
    try {
      final res = await Supabase.instance.client.auth.signUp(email: email.trim(), password: password);
      state = state.copyWith(busy: false);
      if (res.session == null) {
        state = state.copyWith(
          message: 'Account created. Check your inbox and confirm your email, then sign in.',
        );
      }
    } on AuthException catch (e) {
      state = state.copyWith(busy: false);
      _fail(_authMessage(e));
    } catch (e) {
      state = state.copyWith(busy: false);
      _fail(_clean(e));
    }
  }

  /// Local data stays on the device; only the connection is dropped.
  Future<void> signOut() async {
    try {
      if (_connectedWith != null) await Supabase.instance.client.auth.signOut();
    } catch (e) {
      debugPrint('Flow sign out failed: $e');
    }
    _applyUser(null);
  }

  bool _validCredentials(String email, String password) {
    if (!email.contains('@') || email.trim().length < 5) {
      _fail('Enter a valid email address.');
      return false;
    }
    if (password.length < 6) {
      _fail('The password needs at least 6 characters.');
      return false;
    }
    return true;
  }

  void _fail(String message) =>
      state = state.copyWith(message: message, messageIsError: true);

  static String _authMessage(AuthException e) {
    final m = e.message.toLowerCase();
    if (m.contains('invalid login')) return 'Wrong email or password.';
    if (m.contains('email not confirmed')) return 'Confirm your email first (check your inbox), then sign in.';
    if (m.contains('already registered') || m.contains('already been registered')) {
      return 'That email already has an account. Use Sign in.';
    }
    if (m.contains('rate limit')) return 'Too many attempts. Wait a minute and try again.';
    return e.message;
  }

  static String _clean(Object e) {
    final s = e.toString();
    if (s.contains('SocketException') || s.contains('Failed host lookup') || s.contains('ClientException')) {
      return 'No connection to Supabase. Check the URL and your internet.';
    }
    return s.replaceFirst('Exception: ', '');
  }

  // ---------------------------------------------------------------------------
  // Sync control
  // ---------------------------------------------------------------------------

  Future<void> syncNow() async {
    final engine = _engine;
    if (engine == null || !state.signedIn) return;
    await engine.sync();
  }

  Future<void> confirmMassDelete() async => _engine?.confirmMassDelete();
  Future<void> restoreMissingFromCloud() async => _engine?.restoreMissingFromCloud();

  /// Coalesces bursts of local edits into one sync.
  void requestSync([Duration delay = const Duration(seconds: 3)]) {
    if (!state.signedIn) return;
    _debounce?.cancel();
    _debounce = Timer(delay, () => unawaited(syncNow()));
  }

  void _startTriggers(String uid) {
    _stopTriggers();

    // Local edits (the database tells us; no provider needs to know about sync).
    final db = AppDatabase.instanceOrNull;
    if (db != null) {
      for (final s in [
        db.tasks.watchLazy(),
        db.categorys.watchLazy(),
        db.projects.watchLazy(),
        db.focusSessions.watchLazy(),
        db.completionEvents.watchLazy(),
        db.themeConfigs.watchLazy(),
      ]) {
        _watchers.add(s.listen((_) {
          if (_engine?.isRunning == true) return;
          requestSync();
        }));
      }
    }

    // JSON-file data (profile, coding, AI chats) has no change stream.
    _periodic = Timer.periodic(const Duration(seconds: 45), (_) {
      if (_foreground) unawaited(syncNow());
    });

    // Changes made on the other device.
    try {
      _channel = Supabase.instance.client
          .channel('flow-records-$uid')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'records',
            filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'user_id', value: uid),
            callback: (_) => requestSync(const Duration(milliseconds: 800)),
          )
          .subscribe();
    } catch (e) {
      debugPrint('Flow realtime subscribe failed (falling back to polling): $e');
    }
  }

  void _stopTriggers() {
    for (final w in _watchers) {
      w.cancel();
    }
    _watchers.clear();
    _periodic?.cancel();
    _debounce?.cancel();
    final ch = _channel;
    _channel = null;
    if (ch != null && _connectedWith != null) {
      try {
        unawaited(Supabase.instance.client.removeChannel(ch));
      } catch (_) {}
    }
  }

  Future<void> _teardownSession() async {
    _stopTriggers();
    await _authSub?.cancel();
    _authSub = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) requestSync(const Duration(milliseconds: 500));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopTriggers();
    _authSub?.cancel();
    super.dispose();
  }
}
