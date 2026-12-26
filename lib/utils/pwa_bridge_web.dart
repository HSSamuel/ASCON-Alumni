import 'dart:js_interop';

@JS('isPwaStandalone')
external JSBoolean? _jsIsPwaStandalone();

@JS('promptPwaInstall')
external JSBoolean? _jsPromptPwaInstall();

bool isRunningAsInstalledPwa() {
  try {
    return _jsIsPwaStandalone()?.toDart ?? false;
  } catch (_) {
    return false;
  }
}

bool triggerNativePwaInstall() {
  try {
    return _jsPromptPwaInstall()?.toDart ?? false;
  } catch (_) {
    return false;
  }
}