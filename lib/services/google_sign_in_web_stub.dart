// Stub for web platform - we use Firebase Auth directly on web
// This file prevents import errors when google_sign_in package is used

class GoogleSignIn {
  GoogleSignIn();

  Future<GoogleSignInAccount?> signIn() async {
    throw UnsupportedError('Use Firebase Auth directly on web');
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