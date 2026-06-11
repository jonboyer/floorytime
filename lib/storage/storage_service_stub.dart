import 'storage_service.dart';

/// Fallback used when neither dart:io nor dart:html is available.
StorageService createStorageService() =>
    throw UnsupportedError('No StorageService implementation for this platform');
