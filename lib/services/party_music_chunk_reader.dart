import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import 'party_music_chunk_reader_stub.dart'
    if (dart.library.io) 'party_music_chunk_reader_io.dart'
    if (dart.library.html) 'party_music_chunk_reader_web.dart' as platform;

Stream<Uint8List> readPartyMusicChunks(PlatformFile file, int chunkSize) {
  return platform.readPartyMusicChunks(file, chunkSize);
}
