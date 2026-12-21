import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';

import 'sap_trace.dart';

/// Times every asynchronous load of the app (a screen's list, a document
/// being opened, a notifier rebuilding) and writes it to [SapTrace]:
///
/// `LOAD FutureProvider<List<PickList>> OK 2350ms`
/// `LOAD PickingController(12) FAILED 60012ms: Service Layer did not answer in time.`
///
/// A load starts when a provider's value becomes loading and ends when it
/// holds data or an error. Synchronous providers are not traced.
final class TraceLoadObserver extends ProviderObserver {
  final _started = <ProviderBase<Object?>, Stopwatch>{};

  @override
  void didAddProvider(ProviderObserverContext context, Object? value) => _seen(context.provider, value);

  @override
  void didUpdateProvider(ProviderObserverContext context, Object? previousValue, Object? newValue) =>
      _seen(context.provider, newValue);

  @override
  void didDisposeProvider(ProviderObserverContext context) => _started.remove(context.provider);

  void _seen(ProviderBase<Object?> provider, Object? value) {
    if (value is! AsyncValue) return;
    if (value.isLoading) {
      _started.putIfAbsent(provider, () => Stopwatch()..start());
      return;
    }
    final watch = _started.remove(provider);
    if (watch == null) return;
    final ms = watch.elapsedMilliseconds;
    final error = value.error;
    SapTrace.event(
      'LOAD',
      error == null
          ? '${name(provider)} OK ${ms}ms screen=${SapTrace.screen}'
          : '${name(provider)} FAILED ${ms}ms screen=${SapTrace.screen}: ${SapTrace.oneLine('$error', 200)}',
    );
  }

  /// The provider's name, else its type (which names the notifier or the
  /// value it loads), with the family argument.
  static String name(ProviderBase<Object?> provider) {
    final base = provider.name ?? '${provider.runtimeType}';
    return provider.argument == null ? base : '$base(${provider.argument})';
  }
}
