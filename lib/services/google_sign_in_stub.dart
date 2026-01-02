// Stub for platforms that don't support google_sign_in (like Windows desktop)
// This file is used during development on Windows

class GoogleSignIn {
  GoogleSignIn();

  Future<GoogleSignInAccount?> signIn() async {
    throw UnsupportedError('Google Sign-In is not supported on this platform');
  }

  Future<GoogleSignInAccount?> signOut() async {
    return null;
  }
}

class GoogleSignInAccount {
  final String? email;
  final String? displayName;
  final String? photoUrl;

  GoogleSignInAccount({this.email, this.displayName, this.photoUrl});

  Future<GoogleSignInAuthentication> get authentication async {
    return GoogleSignInAuthentication();
  }
}

class GoogleSignInAuthentication {
  final String? accessToken;
  final String? idToken;

  GoogleSignInAuthentication({this.accessToken, this.idToken});
}