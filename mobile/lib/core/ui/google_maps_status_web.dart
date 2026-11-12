import 'dart:js_interop';

import 'package:flutter/foundation.dart';

@JS('window.bragGoogleMapsError')
external JSString? get _error;

@JS('window.addEventListener')
external void _listen(String name, JSFunction callback);

@JS('window.location.reload')
external void _reloadPage();

void retryGoogleMaps() => _reloadPage();

final googleMapsError = _createStatus();

ValueNotifier<String?> _createStatus() {
  final status = ValueNotifier<String?>(_error?.toDart);
  _listen(
    'brag-google-maps-status',
    ((JSAny? event) {
      status.value = _error?.toDart;
    }).toJS,
  );
  return status;
}
