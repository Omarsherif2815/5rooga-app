import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/last_error.dart';
import '../providers/outings_provider.dart';
import '../providers/venues_provider.dart';

/// Shows a failed background save as a SnackBar, once.
///
/// It sits under `MaterialApp.builder`, so it is on every page. It listens
/// to the providers that save in the background (see [LastError]); when
/// one sets `lastError`, it shows the message through [messengerKey] and
/// clears it. The venues and the outings do.
class ErrorSnackListener extends StatefulWidget {
  const ErrorSnackListener({
    super.key,
    required this.messengerKey,
    required this.child,
  });

  final GlobalKey<ScaffoldMessengerState> messengerKey;
  final Widget child;

  @override
  State<ErrorSnackListener> createState() => _ErrorSnackListenerState();
}

class _ErrorSnackListenerState extends State<ErrorSnackListener> {
  late final List<LastError> _sources;

  @override
  void initState() {
    super.initState();
    _sources = [context.read<VenuesProvider>(), ?_maybe<OutingsProvider>()];
    for (final source in _sources) {
      source.addListener(_show);
    }
  }

  /// The provider of type [T] above, or null when there is none (some
  /// tests only provide the venues).
  T? _maybe<T>() {
    try {
      return context.read<T>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  @override
  void dispose() {
    for (final source in _sources) {
      source.removeListener(_show);
    }
    super.dispose();
  }

  void _show() {
    for (final source in _sources) {
      final message = source.lastError;
      if (message == null) continue;
      source.clearLastError();
      widget.messengerKey.currentState?.showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
