import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:aquaqueu/models/app_user.dart';
import 'package:aquaqueu/services/auth_service.dart';
import 'package:aquaqueu/services/user_service.dart';

class AuthProvider extends ChangeNotifier {
  AuthProvider({required this.authService, required this.userService}) {
    _subscription = authService.authStateChanges.listen(
      (identity) => unawaited(_handleAuthState(identity)),
      onError: (Object error, StackTrace stackTrace) {
        _errorMessage = 'Authentication status could not be checked.';
        _isLoading = false;
        notifyListeners();
      },
    );
    unawaited(_handleAuthState(authService.currentUser));
  }

  final AuthService authService;
  final UserService userService;
  late final StreamSubscription<AuthIdentity?> _subscription;
  StreamSubscription<AppUser>? _profileSubscription;
  int _profileRequest = 0;

  AuthIdentity? _identity;
  AppUser? _profile;
  bool _isLoading = true;
  bool _isSubmitting = false;
  bool _profileNeedsRecovery = false;
  bool _registrationNeedsRecovery = false;
  String? _errorMessage;
  String? _profileError;

  AuthIdentity? get identity => _identity;
  AppUser? get profile => _profile;
  bool get isLoading => _isLoading;
  bool get isSubmitting => _isSubmitting;
  bool get isAuthenticated => _identity != null;
  bool get isAdmin => _identity != null && _profile?.role == 'admin';
  bool get profileNeedsRecovery => _profileNeedsRecovery;
  bool get registrationNeedsRecovery => _registrationNeedsRecovery;
  String get role => isAdmin ? 'admin' : 'customer';
  String? get errorMessage => _errorMessage;
  String? get profileError => _profileError;

  Future<bool> login({required String email, required String password}) async {
    _beginSubmission();
    try {
      await authService.login(email: email, password: password);
      await _handleAuthState(authService.currentUser);
      return true;
    } on AuthFailure catch (error) {
      _errorMessage = error.message;
      return false;
    } catch (error) {
      _errorMessage = 'Sign in failed. Please try again.';
      return false;
    } finally {
      _endSubmission();
    }
  }

  Future<bool> signInWithGoogle() async {
    _beginSubmission();
    try {
      final signedIn = await authService.signInWithGoogle();
      if (!signedIn) return false;
      await _handleAuthState(authService.currentUser);
      return true;
    } on AuthFailure catch (error) {
      _errorMessage = error.message;
      return false;
    } catch (error) {
      _errorMessage = 'Google sign-in failed. Please try again.';
      return false;
    } finally {
      _endSubmission();
    }
  }

  Future<bool> register({
    required String fullName,
    required String email,
    required String phoneNumber,
    required String address,
    required String password,
  }) async {
    _registrationNeedsRecovery = false;
    _beginSubmission();
    try {
      await authService.register(
        fullName: fullName,
        email: email,
        phoneNumber: phoneNumber,
        address: address,
        password: password,
      );
      await _handleAuthState(authService.currentUser);
      return true;
    } on AuthFailure catch (error) {
      if (error.accountCreated) {
        _registrationNeedsRecovery = true;
        await _handleAuthState(authService.currentUser);
      }
      _errorMessage = error.message;
      return false;
    } catch (error) {
      _errorMessage = 'Account registration failed. Please try again.';
      return false;
    } finally {
      _endSubmission();
    }
  }

  Future<bool> sendPasswordResetEmail(String email) async {
    _beginSubmission();
    try {
      await authService.sendPasswordResetEmail(email);
      return true;
    } on AuthFailure catch (error) {
      _errorMessage = error.message;
      return false;
    } catch (error) {
      _errorMessage = 'A password reset email could not be sent.';
      return false;
    } finally {
      _endSubmission();
    }
  }

  Future<void> logout() async {
    try {
      await authService.logout();
      await _handleAuthState(authService.currentUser);
      _registrationNeedsRecovery = false;
    } on AuthFailure catch (error) {
      _errorMessage = error.message;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> updateProfile(AppUser profile) async {
    final currentProfile = _profile;
    if (profile.uid != _identity?.uid ||
        currentProfile == null ||
        profile.role != currentProfile.role ||
        profile.email != currentProfile.email) {
      throw const UserServiceFailure(
        'Account identity and role cannot be changed from the profile screen.',
      );
    }
    await userService.updateProfile(
      uid: profile.uid,
      fullName: profile.fullName,
      phoneNumber: profile.phoneNumber,
      address: profile.address,
    );
    _profile = currentProfile.copyWith(
      fullName: profile.fullName,
      phoneNumber: profile.phoneNumber,
      address: profile.address,
    );
    notifyListeners();
  }

  Future<bool> completeMissingProfile({
    required String fullName,
    required String phoneNumber,
    required String address,
  }) async {
    final identity = _identity;
    if (identity == null ||
        (!_profileNeedsRecovery && !_registrationNeedsRecovery)) {
      return false;
    }

    _beginSubmission();
    try {
      await userService.createCustomerProfile(
        uid: identity.uid,
        email: identity.email,
        fullName: fullName,
        phoneNumber: phoneNumber,
        address: address,
      );
      await _handleAuthState(identity);
      return _profile != null;
    } on UserServiceFailure catch (error) {
      _errorMessage = error.message;
      return false;
    } catch (error) {
      _errorMessage = 'Your customer profile could not be saved.';
      return false;
    } finally {
      _endSubmission();
    }
  }

  Future<void> reloadProfile() async {
    final identity = _identity;
    if (identity != null) {
      _beginSubmission();
      try {
        await _handleAuthState(identity);
      } finally {
        _endSubmission();
      }
    }
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  Future<void> _handleAuthState(AuthIdentity? identity) async {
    final request = ++_profileRequest;
    unawaited(_profileSubscription?.cancel());
    _profileSubscription = null;
    _identity = identity;
    _profile = null;
    _profileError = null;
    _profileNeedsRecovery = false;
    _errorMessage = null;
    _isLoading = identity != null;
    notifyListeners();

    if (identity == null) {
      _isLoading = false;
      notifyListeners();
      return;
    }

    try {
      final profile = await userService.getProfile(identity.uid);
      if (profile.role != 'customer' && profile.role != 'admin') {
        throw const UserServiceFailure(
          'Your account profile has an invalid role. Contact support.',
        );
      }
      if (request == _profileRequest) {
        _profile = profile;
        _registrationNeedsRecovery = false;
        _watchProfile(identity.uid, request);
      }
    } on UserProfileMissingFailure catch (error) {
      if (request == _profileRequest) {
        _profileError = error.message;
        _profileNeedsRecovery = true;
      }
    } on UserServiceFailure catch (error) {
      if (request == _profileRequest) _profileError = error.message;
    } catch (error) {
      if (request == _profileRequest) {
        _profileError = 'Your customer profile could not be loaded.';
      }
    } finally {
      if (request == _profileRequest) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  void _watchProfile(String uid, int request) {
    _profileSubscription = userService
        .watchProfile(uid)
        .listen(
          (profile) {
            if (request != _profileRequest) return;
            if (profile.role != 'customer' && profile.role != 'admin') {
              _profile = null;
              _profileError =
                  'Your account profile has an invalid role. Contact support.';
              _profileNeedsRecovery = false;
              _isLoading = false;
              notifyListeners();
              return;
            }
            _profile = profile;
            _profileError = null;
            _profileNeedsRecovery = false;
            _registrationNeedsRecovery = false;
            _isLoading = false;
            notifyListeners();
          },
          onError: (Object error, StackTrace _) {
            if (request != _profileRequest) return;
            _profile = null;
            _profileError = error is UserServiceFailure ? error.message : 'Your account access could not be checked. Sign out and try again.';
            _profileNeedsRecovery = error is UserProfileMissingFailure;
            _isLoading = false;
            notifyListeners();
          },
        );
  }

  void _beginSubmission() {
    _isSubmitting = true;
    _errorMessage = null;
    notifyListeners();
  }

  void _endSubmission() {
    _isSubmitting = false;
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    unawaited(_profileSubscription?.cancel());
    super.dispose();
  }
}
