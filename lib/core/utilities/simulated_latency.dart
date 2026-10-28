/// Runs [body] after a short artificial delay so mock repositories behave
/// like network-backed ones (loading skeletons, busy buttons).
Future<T> simulate<T>(T Function() body, {int ms = 320}) async {
  await Future<void>.delayed(Duration(milliseconds: ms));
  return body();
}
