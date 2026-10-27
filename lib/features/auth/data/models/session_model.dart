class SessionModel {
  final String token;
  final String username;
  final String userId;
  final DateTime expiryTime;

  SessionModel({
    required this.token,
    required this.username,
    required this.userId,
    required this.expiryTime,
  });

  bool get isValid => DateTime.now().isBefore(expiryTime);

  factory SessionModel.fromJson(Map<String, dynamic> json) {
    return SessionModel(
      token: json['token'] as String,
      username: json['username'] as String,
      userId: json['user_id'] as String,
      expiryTime: DateTime.parse(json['expiry_time'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'token': token,
      'username': username,
      'user_id': userId,
      'expiry_time': expiryTime.toIso8601String(),
    };
  }
}
