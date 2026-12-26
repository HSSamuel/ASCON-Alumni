import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class StorageConfig {
  static const AndroidOptions androidOptions = AndroidOptions(
    migrateOnAlgorithmChange: true,
    resetOnError: true,
  );

  static const IOSOptions iosOptions = IOSOptions(
    accessibility: KeychainAccessibility.first_unlock_this_device,
  );

  static const FlutterSecureStorage storage = FlutterSecureStorage(
    aOptions: androidOptions,
    iOptions: iosOptions,
  );
}