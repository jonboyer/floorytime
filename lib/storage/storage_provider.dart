import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'storage_service.dart';
import 'storage_service_stub.dart'
    if (dart.library.io) 'file_storage_service.dart'
    if (dart.library.html) 'web_storage_service.dart';

final storageServiceProvider = Provider<StorageService>(
  (_) => createStorageService(),
);
