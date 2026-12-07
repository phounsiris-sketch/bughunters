/// Firebase Auth error code -> plain words (same cases as js/auth.js authErrorMessage).
String authErrorText(String code) {
  switch (code) {
    case 'invalid-email':
      return 'That email address does not look right.';
    case 'missing-password':
      return 'Please type your password.';
    case 'invalid-credential':
    case 'invalid-login-credentials':
    case 'wrong-password':
    case 'user-not-found':
      return 'Wrong email or password.';
    case 'user-disabled':
      return 'This account has been turned off. Ask the group admin.';
    case 'too-many-requests':
      return 'Too many tries. Wait a few minutes and try again.';
    case 'network-request-failed':
      return 'No internet connection. Check your signal and try again.';
    case 'operation-not-allowed':
      return 'Email and password sign-in is switched off for this app.';
    default:
      return 'Could not sign in. Please try again.';
  }
}

/// Plain words for a database error (Firestore code).
String dbErrorText(Object error) {
  final text = error.toString();
  if (text.contains('permission-denied')) {
    return 'The database refused this request. Check that you are a member of the group.';
  }
  if (text.contains('unavailable') || text.contains('network')) {
    return 'Cannot reach the database. Check your connection.';
  }
  return 'Something went wrong while loading. Please try again.';
}
