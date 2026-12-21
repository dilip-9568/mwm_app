import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'core/scanner/scan_feedback.dart';
import 'core/utilities/sap_error_log.dart';
import 'core/utilities/sap_trace.dart';
import 'core/utilities/trace_load_observer.dart';
import 'shared/repositories/service_layer/service_layer_client.dart';
import 'shared/repositories/settings_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final prefs = await SharedPreferences.getInstance();
  await SapErrorLog.init();
  await SapTrace.init();
  unawaited(ScanFeedback.preload());

  runApp(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      observers: [TraceLoadObserver()],
      // A refusal SAP itself sent (no permission, bad data) gives the same
      // answer again: only calls SAP never answered are retried.
      retry: (count, error) => error is SapException && error.failure == null && error.status != null
          ? null
          : ProviderContainer.defaultRetry(count, error),
      child: const CitMwmApp(),
    ),
  );
}
