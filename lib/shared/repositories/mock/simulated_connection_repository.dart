import '../../../core/mock_data/seed_data.dart' as seed;
import '../../../core/utilities/simulated_latency.dart';
import '../settings_repository.dart';

/// Simulated connection test. No network request is made.
///
/// Hosts containing "offline" or "fail" simulate an unreachable server so
/// the error state can be demonstrated.
class SimulatedConnectionRepository implements ConnectionRepository {
  @override
  List<String> sapServers() => seed.sapServers;

  @override
  Future<ConnectionCheck> test({required String host, required String url, required String sapServer}) =>
      simulate(() {
        final h = host.trim().toLowerCase();
        final uri = Uri.tryParse(url.trim());
        final failed = h.isEmpty ||
            h.contains('offline') ||
            h.contains('fail') ||
            uri == null ||
            !(uri.isScheme('http') || uri.isScheme('https'));
        if (failed) return const ConnectionCheck(success: false, latencyMs: 0);
        return ConnectionCheck(
          success: true,
          latencyMs: 38 + h.length % 27,
          serviceVersion: 'CIT_EWS 4.2.1',
          sapVersion: 'SAP Business One 10.0 FP 2405',
        );
      }, ms: 1300);
}
