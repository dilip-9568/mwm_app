import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/utilities/sap_trace.dart';
import 'package:mwm_app/core/utilities/trace_load_observer.dart';

final _list = FutureProvider<List<int>>((ref) async {
  await Future<void>.delayed(const Duration(milliseconds: 20));
  return [1, 2];
}, name: 'pickLists');

final _failing = FutureProvider.family<int, int>((ref, id) async {
  await Future<void>.delayed(const Duration(milliseconds: 5));
  throw StateError('Service Layer did not answer in time.');
}, name: 'pickList');

void main() {
  setUp(() => SapTrace.captured = []);
  tearDown(() => SapTrace.captured = null);

  test('a load is traced with its duration once it has data', () async {
    final container = ProviderContainer(observers: [TraceLoadObserver()]);
    addTearDown(container.dispose);

    container.listen(_list, (_, _) {});
    await container.read(_list.future);
    await Future<void>.delayed(Duration.zero);

    final line = SapTrace.captured!.singleWhere((l) => l.startsWith('LOAD'));
    expect(line, matches(RegExp(r'^LOAD pickLists OK \d+ms screen=')));
    expect(int.parse(RegExp(r'OK (\d+)ms').firstMatch(line)![1]!), greaterThanOrEqualTo(15));
  });

  test('a failed load is traced with the family argument and the error', () async {
    final container = ProviderContainer(observers: [TraceLoadObserver()]);
    addTearDown(container.dispose);

    container.listen(_failing(12), (_, _) {});
    await expectLater(container.read(_failing(12).future), throwsStateError);
    await Future<void>.delayed(Duration.zero);

    expect(SapTrace.captured!.singleWhere((l) => l.startsWith('LOAD')),
        allOf(startsWith('LOAD pickList(12) FAILED'), contains('did not answer in time')));
  });
}
