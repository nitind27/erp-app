import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists authentication tokens and active employee profile.
/// API Base URL is managed exclusively in code.
class SessionStore extends ChangeNotifier {
  static const String apiBaseUrl = 'https://erp.codeatinfotech.com';

  static const _kToken = 'codeat_token';
  static const _kSessionToken = 'codeat_session_token';
  static const _kUser = 'codeat_user';

  SharedPreferences? _prefs;
  String? _token;
  String? _sessionToken;
  Map<String, dynamic>? _user;
  String? _sessionNotice;

  String get baseUrl => apiBaseUrl;
  String? get token => _token;
  String? get sessionToken => _sessionToken;
  Map<String, dynamic>? get user => _user;
  String? get sessionNotice => _sessionNotice;

  bool get isAuthenticated => _token != null && _token!.isNotEmpty && _user != null;

  Map<String, dynamic> get employee {
    final raw = _user?['employee'];
    if (raw is Map<String, dynamic>) return raw;
    return <String, dynamic>{};
  }

  int? get userId => _parseInt(_user?['id']);
  int? get employeeId => _parseInt(employee['id']);
  String get empCode => (employee['employeeId'] ?? employee['employee_id'] ?? '').toString();
  String get role => (_user?['role'] ?? 'employee').toString().toLowerCase();
  bool get isIntern => role == 'intern';
  bool get remoteAttendance =>
      employee['remoteAttendance'] == true || employee['remote_attendance'] == 1;
  String get email => (_user?['email'] ?? '').toString();
  String get department => (employee['department'] ?? '').toString();
  String get designation => (employee['designation'] ?? '').toString();
  String get avatar => (employee['avatar'] ?? '').toString();

  String get fullName {
    final first = (employee['firstName'] ?? employee['first_name'] ?? '').toString().trim();
    final last = (employee['lastName'] ?? employee['last_name'] ?? '').toString().trim();
    final combined = '$first $last'.trim();
    return combined.isNotEmpty ? combined : email;
  }

  static int? _parseInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    return int.tryParse(v.toString());
  }

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    _token = _prefs?.getString(_kToken);
    _sessionToken = _prefs?.getString(_kSessionToken);
    final rawUser = _prefs?.getString(_kUser);
    if (rawUser != null && rawUser.isNotEmpty) {
      try {
        _user = jsonDecode(rawUser) as Map<String, dynamic>;
      } catch (_) {
        _user = null;
      }
    }
    notifyListeners();
  }

  Future<void> setSession({
    required String token,
    String? sessionToken,
    required Map<String, dynamic> user,
  }) async {
    _token = token;
    _sessionToken = sessionToken;
    _user = user;
    _sessionNotice = null;
    await _prefs?.setString(_kToken, token);
    if (sessionToken != null) {
      await _prefs?.setString(_kSessionToken, sessionToken);
    } else {
      await _prefs?.remove(_kSessionToken);
    }
    await _prefs?.setString(_kUser, jsonEncode(user));
    notifyListeners();
  }

  Future<void> updateUser(Map<String, dynamic> user) async {
    _user = user;
    await _prefs?.setString(_kUser, jsonEncode(user));
    notifyListeners();
  }

  void clearNotice() {
    _sessionNotice = null;
  }

  Future<void> logout({String? notice}) async {
    _token = null;
    _sessionToken = null;
    _user = null;
    _sessionNotice = notice;
    await _prefs?.remove(_kToken);
    await _prefs?.remove(_kSessionToken);
    await _prefs?.remove(_kUser);
    notifyListeners();
  }
}
