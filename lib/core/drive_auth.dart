import 'dart:async';

import 'package:google_sign_in/google_sign_in.dart';

/// The OAuth "Web application" client ID of the wallet-gapjyk Google Cloud
/// project. Android sign-in needs it as the server client ID because
/// `google-services.json` lists no web client. Not a secret: it only names
/// the app to Google. The Android OAuth clients (package name + signing
/// SHA-1, one per flavor and key) are matched by Google and never appear in
/// code.
const googleServerClientId =
    '794238169340-tae2uhc2b2cddr6r23ikbs0uk05vv9bq.apps.googleusercontent.com';

/// Access to files this app creates in the user's own Drive, and nothing
/// else of theirs. A non-sensitive scope: no Google verification needed.
const driveFileScope = 'https://www.googleapis.com/auth/drive.file';

/// The user's sign-in, which the user's own Google Drive is reached with.
/// An interface so tests can stand in for Google.
abstract class DriveAuth {
  /// Asks the user to sign in and allow Drive access; returns their email.
  /// Throws [DriveSignInCanceled] when they back out.
  Future<String> connect();

  /// A current access token, or null when getting one would need the user
  /// (signed out, or access withdrawn).
  Future<String?> accessToken();

  /// Drops a token Drive rejected, so [accessToken] fetches a fresh one.
  Future<void> invalidate(String token);

  /// Signs out and withdraws the app's Drive access.
  Future<void> disconnect();
}

/// The user backed out of signing in or allowing access.
class DriveSignInCanceled implements Exception {
  const DriveSignInCanceled();
}

/// [DriveAuth] through Google Sign-In.
class GoogleDriveAuth implements DriveAuth {
  Future<void>? _initialized;

  /// Google Sign-In must be initialized exactly once, before anything else.
  Future<GoogleSignIn> _signIn() async {
    final signIn = GoogleSignIn.instance;
    await (_initialized ??=
        signIn.initialize(serverClientId: googleServerClientId));
    return signIn;
  }

  @override
  Future<String> connect() async {
    final signIn = await _signIn();
    try {
      final account =
          await signIn.authenticate(scopeHint: const [driveFileScope]);
      final client = account.authorizationClient;
      await client.authorizationForScopes(const [driveFileScope]) ??
          await client.authorizeScopes(const [driveFileScope]);
      return account.email;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        throw const DriveSignInCanceled();
      }
      rethrow;
    }
  }

  @override
  Future<String?> accessToken() async {
    final signIn = await _signIn();
    final authorization = await signIn.authorizationClient
        .authorizationForScopes(const [driveFileScope]);
    return authorization?.accessToken;
  }

  @override
  Future<void> invalidate(String token) async {
    final signIn = await _signIn();
    await signIn.authorizationClient.clearAuthorizationToken(
      accessToken: token,
    );
  }

  @override
  Future<void> disconnect() async {
    final signIn = await _signIn();
    await signIn.disconnect();
  }
}
