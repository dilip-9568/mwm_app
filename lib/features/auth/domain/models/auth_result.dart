class AuthResult {
  final bool isSuccess;
  final String? username;
  final String? userId;
  final String? error;

  AuthResult({
    required this.isSuccess,
    this.username,
    this.userId,
    this.error,
  });

  factory AuthResult.success({
    required String username,
    required String userId,
  }) {
    return AuthResult(
      isSuccess: true,
      username: username,
      userId: userId,
    );
  }

  factory AuthResult.failure({required String error}) {
    return AuthResult(
      isSuccess: false,
      error: error,
    );
  }
}
