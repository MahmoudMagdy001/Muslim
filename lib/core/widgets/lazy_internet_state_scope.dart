import 'dart:async';

import 'package:flutter/material.dart';
import 'package:internet_state_manager/internet_state_manager.dart';
import 'package:muslim/core/utils/app_logger.dart';

/// Lazily initializes [InternetStateManagerInitializer] outside Phase 0 so
/// cold start never blocks on a live network connectivity check.
class LazyInternetStateScope extends StatefulWidget {
  const LazyInternetStateScope({required this.child, super.key});

  final Widget child;

  static Future<void>? _initFuture;
  static bool _isReady = false;

  /// Safe, idempotent initializer invoked in Phase 2 (post-frame) or on demand.
  static Future<void> ensureInitialized() {
    if (_isReady) return Future<void>.value();
    return _initFuture ??= _runInit();
  }

  static Future<void> _runInit() async {
    try {
      await InternetStateManagerInitializer.initialize();
      _isReady = true;
    } on Object catch (e) {
      logWarning('InternetStateManager init skipped: $e');
      _initFuture = null;
    }
  }

  @override
  State<LazyInternetStateScope> createState() => _LazyInternetStateScopeState();
}

class _LazyInternetStateScopeState extends State<LazyInternetStateScope> {
  late final Future<void> _future;

  @override
  void initState() {
    super.initState();
    _future = LazyInternetStateScope.ensureInitialized();
  }

  @override
  Widget build(BuildContext context) {
    if (LazyInternetStateScope._isReady) {
      return InternetStateManagerInitializer(child: widget.child);
    }

    return FutureBuilder<void>(
      future: _future,
      builder: (context, snapshot) {
        if (LazyInternetStateScope._isReady) {
          return InternetStateManagerInitializer(child: widget.child);
        }
        return const Center(child: CircularProgressIndicator());
      },
    );
  }
}
