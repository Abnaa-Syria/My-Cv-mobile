import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api.dart';
import 'token_store.dart';

enum AgencyType { supply, demand }

class Agency {
  Agency({required this.id, required this.name, required this.type, this.reference, this.country, this.city});

  final int id;
  final String name;
  final AgencyType type;
  final String? reference;
  final String? country;
  final String? city;

  String get location => [city, country].whereType<String>().where((s) => s.isNotEmpty).join(', ');
  String get typeLabel => type == AgencyType.supply ? 'Supply agency' : 'Receiving agency';

  factory Agency.fromJson(Map<String, dynamic> j) => Agency(
    id: j['id'] as int,
    name: '${j['name']}',
    type: j['type'] == 'DEMAND' ? AgencyType.demand : AgencyType.supply,
    reference: j['reference'] as String?,
    country: j['country'] as String?,
    city: j['city'] as String?,
  );
}

class AppUser {
  AppUser({required this.id, required this.fullName, required this.email, required this.status, required this.mustChangePassword, required this.agency, this.phone, this.username});

  final int id;
  final String fullName;
  final String email;
  final String status;
  final bool mustChangePassword;
  final Agency agency;
  final String? phone;
  final String? username;

  bool get isSupply => agency.type == AgencyType.supply;
  String get firstName => fullName.split(' ').first;

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
    id: j['id'] as int,
    fullName: '${j['fullName']}',
    email: '${j['email']}',
    status: '${j['status']}',
    mustChangePassword: j['mustChangePassword'] == true,
    agency: Agency.fromJson(Map<String, dynamic>.from(j['agency'] as Map)),
    phone: j['phone'] as String?,
    username: j['username'] as String?,
  );
}

enum SessionStatus { restoring, signedOut, mustChangePassword, signedIn }

class SessionState {
  const SessionState(this.status, [this.user]);
  final SessionStatus status;
  final AppUser? user;
}

final tokenStoreProvider = Provider<TokenStore>((ref) => TokenStore());

final apiProvider = Provider<Api>((ref) {
  final api = Api(ref.watch(tokenStoreProvider));
  api.onSessionExpired = () => ref.read(sessionProvider.notifier).expired();
  return api;
});

final sessionProvider = NotifierProvider<SessionNotifier, SessionState>(SessionNotifier.new);

class SessionNotifier extends Notifier<SessionState> {
  Api get _api => ref.read(apiProvider);
  TokenStore get _tokens => ref.read(tokenStoreProvider);

  @override
  SessionState build() {
    Future.microtask(_restore);
    return const SessionState(SessionStatus.restoring);
  }

  /// On launch: a remembered refresh token signs the user back in without the login screen.
  Future<void> _restore() async {
    final started = DateTime.now();
    await _tokens.load();
    SessionState next = const SessionState(SessionStatus.signedOut);
    if (_tokens.refresh != null) {
      try {
        final r = await _api.post<Map<String, dynamic>>('/auth/refresh', {'refreshToken': _tokens.refresh});
        await _tokens.save(access: r['accessToken'], refresh: r['refreshToken']);
        next = _stateFor(AppUser.fromJson(await _api.get<Map<String, dynamic>>('/auth/me')));
      } catch (_) {
        await _tokens.clear();
      }
    }
    // Keep the splash on screen long enough to be read, not as a flash.
    final shown = DateTime.now().difference(started);
    if (shown < const Duration(milliseconds: 900)) await Future.delayed(const Duration(milliseconds: 900) - shown);
    state = next;
  }

  SessionState _stateFor(AppUser u) => SessionState(u.mustChangePassword ? SessionStatus.mustChangePassword : SessionStatus.signedIn, u);

  Future<void> login({required String identifier, required String password, required bool remember}) async {
    final r = await _api.post<Map<String, dynamic>>('/auth/login', {'identifier': identifier.trim(), 'password': password, 'rememberMe': remember});
    await _tokens.save(access: r['accessToken'], refresh: r['refreshToken'], remember: remember);
    state = _stateFor(AppUser.fromJson(Map<String, dynamic>.from(r['user'] as Map)));
  }

  /// Used for the first-login temporary password and from the profile.
  Future<void> changePassword({required String current, required String next, required String confirm}) async {
    final r = await _api.post<Map<String, dynamic>>('/auth/change-password', {'currentPassword': current, 'newPassword': next, 'confirmPassword': confirm});
    if (r['accessToken'] != null) await _tokens.save(access: r['accessToken'], refresh: r['refreshToken']);
    await reloadUser();
  }

  Future<void> reloadUser() async {
    final me = AppUser.fromJson(await _api.get<Map<String, dynamic>>('/auth/me'));
    state = _stateFor(me);
  }

  Future<void> logout() async {
    final refresh = _tokens.refresh;
    if (refresh != null) {
      try {
        await _api.post('/auth/logout', {'refreshToken': refresh});
      } catch (_) {}
    }
    await _tokens.clear();
    state = const SessionState(SessionStatus.signedOut);
  }

  void expired() {
    if (state.status == SessionStatus.signedOut) return;
    _tokens.clear();
    state = const SessionState(SessionStatus.signedOut);
  }
}
