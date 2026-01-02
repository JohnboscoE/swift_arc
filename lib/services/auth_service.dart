// ============================================================================
// DEPENDENCIES NEEDED (add to pubspec.yaml):
// ============================================================================
/*
dependencies:
  firebase_core: ^2.24.2
  firebase_auth: ^4.16.0
  google_sign_in: ^6.2.1
  cloud_firestore: ^4.14.0
  crypto: ^3.0.3
*/

// ============================================================================
// AUTH SERVICE - services/auth_service.dart
// ============================================================================

import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:crypto/crypto.dart';
import 'dart:convert';
import 'google_sign_in_stub.dart';
import 'wallet_service.dart';

// Only import google_sign_in on mobile platforms
//import 'package:google_sign_in/google_sign_in.dart';
//if (dart.library.html) 'google_sign_in_web_stub.dart';

enum AuthStatus {
  unauthenticated,
  authenticating,
  authenticated,
  error,
}

class AuthService extends ChangeNotifier {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  GoogleSignIn? _googleSignIn;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final _storage = const FlutterSecureStorage();

  AuthStatus _status = AuthStatus.unauthenticated;
  User? _user;
  String? _email;
  String? _displayName;
  String? _photoUrl;
  String? _walletAddress;
  String? _errorMessage;

  // Check if running on supported platform for google_sign_in package
  bool get _isGoogleSignInSupported {
    // google_sign_in package only works on Android and iOS
    // On web, we use Firebase Auth directly
    return !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
  }

  // Getters
  AuthStatus get status => _status;
  User? get user => _user;
  String? get email => _email;
  String? get displayName => _displayName;
  String? get photoUrl => _photoUrl;
  String? get walletAddress => _walletAddress;
  String? get errorMessage => _errorMessage;
  bool get isAuthenticated => _status == AuthStatus.authenticated;

  AuthService() {
    // Initialize Google Sign-In only on supported platforms
    if (_isGoogleSignInSupported) {
      _googleSignIn = GoogleSignIn();
    }
    _initAuth();
  }

  // ============================================================================
  // INITIALIZATION
  // ============================================================================

  Future<void> _initAuth() async {
    _auth.authStateChanges().listen((User? user) async {
      if (user != null) {
        _user = user;
        _email = user.email;
        _displayName = user.displayName;
        _photoUrl = user.photoURL;
        await _loadOrCreateWallet();
        _status = AuthStatus.authenticated;
        notifyListeners();
      } else {
        _user = null;
        _email = null;
        _displayName = null;
        _photoUrl = null;
        _walletAddress = null;
        _status = AuthStatus.unauthenticated;
        notifyListeners();
      }
    });
  }

  // ============================================================================
  // GOOGLE SIGN-IN
  // ============================================================================

  /// Sign in with Google - creates wallet automatically
  Future<bool> signInWithGoogle() async {
    try {
      _status = AuthStatus.authenticating;
      _errorMessage = null;
      notifyListeners();

      // For Web: Use Firebase Auth directly (popup)
      if (kIsWeb) {
        final provider = GoogleAuthProvider();
        final userCredential = await _auth.signInWithPopup(provider);

        if (userCredential.user != null) {
          _user = userCredential.user;
          _email = userCredential.user!.email;
          _displayName = userCredential.user!.displayName;
          _photoUrl = userCredential.user!.photoURL;

          // Generate or load wallet
          await _loadOrCreateWallet();

          _status = AuthStatus.authenticated;
          notifyListeners();
          return true;
        }
        return false;
      }

      // For Mobile: Use google_sign_in package
      if (_isGoogleSignInSupported && _googleSignIn != null) {
        // Trigger the Google Sign-In flow
        final GoogleSignInAccount? googleUser = await _googleSignIn!.signIn();

        if (googleUser == null) {
          // User canceled the sign-in
          _status = AuthStatus.unauthenticated;
          notifyListeners();
          return false;
        }

        // Obtain the auth details from the request
        final GoogleSignInAuthentication googleAuth = await googleUser.authentication;

        // Create a new credential
        final credential = GoogleAuthProvider.credential(
          accessToken: googleAuth.accessToken,
          idToken: googleAuth.idToken,
        );

        // Sign in to Firebase with the Google credential
        final userCredential = await _auth.signInWithCredential(credential);

        if (userCredential.user != null) {
          _user = userCredential.user;
          _email = userCredential.user!.email;
          _displayName = userCredential.user!.displayName;
          _photoUrl = userCredential.user!.photoURL;

          // Generate or load wallet
          await _loadOrCreateWallet();

          _status = AuthStatus.authenticated;
          notifyListeners();
          return true;
        }

        return false;
      }

      // For Windows development: use demo account
      debugPrint('⚠️ Google Sign-In not supported on this platform. Using demo account.');
      return await _signInWithDemoAccount();

    } on FirebaseAuthException catch (e) {
      _handleAuthError(e);
      return false;
    } catch (e) {
      _errorMessage = 'Google Sign-In failed: $e';
      _status = AuthStatus.error;
      notifyListeners();
      debugPrint('Google Sign-In error: $e');
      return false;
    }
  }

  /// Demo account for Windows development
  Future<bool> _signInWithDemoAccount() async {
    try {
      const demoEmail = 'demo@swiftarc.app';
      const demoPassword = 'demo123456';

      UserCredential userCredential;

      try {
        // Try to sign in
        userCredential = await _auth.signInWithEmailAndPassword(
          email: demoEmail,
          password: demoPassword,
        );
      } catch (e) {
        // If account doesn't exist, create it
        userCredential = await _auth.createUserWithEmailAndPassword(
          email: demoEmail,
          password: demoPassword,
        );

        // Update profile
        await userCredential.user?.updateDisplayName('Demo User');
      }

      if (userCredential.user != null) {
        _user = userCredential.user;
        _email = userCredential.user!.email;
        _displayName = userCredential.user!.displayName ?? 'Demo User';
        _photoUrl = userCredential.user!.photoURL;

        // Generate or load wallet
        await _loadOrCreateWallet();

        _status = AuthStatus.authenticated;
        notifyListeners();
        return true;
      }

      return false;
    } catch (e) {
      _errorMessage = 'Demo sign-in failed: $e';
      _status = AuthStatus.error;
      notifyListeners();
      return false;
    }
  }

  /// Sign out from Google and Firebase
  Future<void> signOut() async {
    try {
      final futures = <Future>[_auth.signOut()];

      if (_googleSignIn != null) {
        futures.add(_googleSignIn!.signOut());
      }

      await Future.wait(futures);

      // Don't delete wallet data - keep it for next login
      _status = AuthStatus.unauthenticated;
      _user = null;
      _email = null;
      _displayName = null;
      _photoUrl = null;
      _walletAddress = null;
      notifyListeners();
    } catch (e) {
      debugPrint('Sign out error: $e');
    }
  }

  // ============================================================================
  // WALLET GENERATION & MANAGEMENT
  // ============================================================================

  /// Generate a deterministic wallet from user's email
  Future<void> _generateWalletForUser(String email, String uid) async {
    try {
      // Generate deterministic seed from email
      final seed = _generateSeedFromEmail(email, uid);

      // Create wallet from seed
      final walletService = WalletService();
      final walletData = await walletService.createWalletFromSeed(seed);

      _walletAddress = walletData['address'];

      // Store wallet info in Firestore (public data only)
      await _firestore.collection('users').doc(uid).set({
        'email': email,
        'displayName': _displayName ?? '',
        'photoUrl': _photoUrl ?? '',
        'walletAddress': _walletAddress,
        'createdAt': FieldValue.serverTimestamp(),
        'lastLogin': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      // Store encrypted private key locally
      await _storage.write(
        key: 'wallet_$uid',
        value: walletData['privateKey'],
      );

      debugPrint('✅ Wallet created for $email: $_walletAddress');
    } catch (e) {
      debugPrint('❌ Wallet generation error: $e');
      rethrow;
    }
  }

  /// Load existing wallet or create new one
  Future<void> _loadOrCreateWallet() async {
    try {
      if (_user == null) return;

      // Update last login time
      await _firestore.collection('users').doc(_user!.uid).set({
        'lastLogin': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      // Try to get wallet from Firestore
      final doc = await _firestore.collection('users').doc(_user!.uid).get();

      if (doc.exists && doc.data()?['walletAddress'] != null) {
        // Wallet exists, load it
        _walletAddress = doc.data()?['walletAddress'];

        // Load private key from secure storage
        final privateKey = await _storage.read(key: 'wallet_${_user!.uid}');

        if (privateKey != null) {
          // Import wallet into WalletService
          final walletService = WalletService();
          await walletService.importWalletFromPrivateKey(privateKey);
          debugPrint('✅ Wallet loaded: $_walletAddress');
        } else {
          // Private key not found locally, regenerate from email
          debugPrint('⚠️ Private key not found, regenerating...');
          await _generateWalletForUser(_user!.email!, _user!.uid);
        }
      } else {
        // Wallet doesn't exist, create it
        debugPrint('🆕 Creating new wallet for user...');
        await _generateWalletForUser(_user!.email!, _user!.uid);
      }

      notifyListeners();
    } catch (e) {
      debugPrint('❌ Load wallet error: $e');
      _errorMessage = 'Failed to load wallet';
      notifyListeners();
    }
  }

  /// Generate deterministic seed from email and user ID
  /// WARNING: This is simplified. In production, use proper key derivation
  String _generateSeedFromEmail(String email, String uid) {
    // In production, you should:
    // 1. Use a server-side secret key (stored in environment variables)
    // 2. Use PBKDF2 or Argon2 for key derivation
    // 3. Add proper salt and iterations
    // 4. Never expose the derivation method client-side

    const serverSecret = 'swiftarc-super-secret-key-change-in-production-2024';
    final combined = '$email:$uid:$serverSecret';
    final bytes = utf8.encode(combined);
    final hash = sha256.convert(bytes);

    return hash.toString();
  }

  // ============================================================================
  // USER PROFILE
  // ============================================================================

  /// Get user profile data
  Future<Map<String, dynamic>?> getUserProfile() async {
    if (_user == null) return null;

    try {
      final doc = await _firestore.collection('users').doc(_user!.uid).get();
      return doc.data();
    } catch (e) {
      debugPrint('Get profile error: $e');
      return null;
    }
  }

  /// Update user profile
  Future<bool> updateUserProfile({String? displayName, String? photoUrl}) async {
    if (_user == null) return false;

    try {
      final updates = <String, dynamic>{};
      if (displayName != null) updates['displayName'] = displayName;
      if (photoUrl != null) updates['photoUrl'] = photoUrl;

      await _firestore.collection('users').doc(_user!.uid).update(updates);

      if (displayName != null) _displayName = displayName;
      if (photoUrl != null) _photoUrl = photoUrl;

      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Update profile error: $e');
      return false;
    }
  }

  // ============================================================================
  // ERROR HANDLING
  // ============================================================================

  void _handleAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'account-exists-with-different-credential':
        _errorMessage = 'An account already exists with this email.';
        break;
      case 'invalid-credential':
        _errorMessage = 'Invalid credentials. Please try again.';
        break;
      case 'operation-not-allowed':
        _errorMessage = 'Google Sign-In is not enabled.';
        break;
      case 'user-disabled':
        _errorMessage = 'This account has been disabled.';
        break;
      case 'user-not-found':
        _errorMessage = 'No account found.';
        break;
      case 'wrong-password':
        _errorMessage = 'Invalid password.';
        break;
      case 'invalid-verification-code':
        _errorMessage = 'Invalid verification code.';
        break;
      case 'invalid-verification-id':
        _errorMessage = 'Invalid verification ID.';
        break;
      default:
        _errorMessage = e.message ?? 'Authentication failed';
    }

    _status = AuthStatus.error;
    notifyListeners();
  }

  /// Clear error message
  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }
}

// ============================================================================
// UPDATED WALLET SERVICE - Add this method to wallet_service.dart
// ============================================================================

/*
Add this method to your WalletService class:

/// Create wallet from deterministic seed
Future<Map<String, String>> createWalletFromSeed(String seedHex) async {
  try {
    _status = ConnectionStatus.connecting;
    notifyListeners();

    // Use first 64 characters as private key (or pad if shorter)
    final privateKeyHex = seedHex.length > 64
        ? seedHex.substring(0, 64)
        : seedHex.padRight(64, '0');

    final privateKey = EthPrivateKey.fromHex(privateKeyHex);
    final address = await privateKey.address;

    // Store securely
    await _storage.write(key: 'private_key', value: privateKeyHex);
    await _storage.write(key: 'wallet_address', value: address.hex);
    await _storage.write(key: 'wallet_type', value: WalletType.embedded.toString());

    // Update state
    _privateKey = privateKey;
    _ethereumAddress = address;
    _address = address.hex;
    _walletType = WalletType.embedded;
    _status = ConnectionStatus.connected;

    await _updateBalance();
    notifyListeners();

    return {
      'address': address.hex,
      'privateKey': privateKeyHex,
    };
  } catch (e) {
    _status = ConnectionStatus.error;
    notifyListeners();
    debugPrint('Wallet creation from seed error: $e');
    rethrow;
  }
}
*/