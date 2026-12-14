import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

Stream<Uint8List> readPartyMusicChunks(PlatformFile file, int chunkSize) {
  throw UnsupportedError('Party music file reading is unavailable on this platform.');
}
