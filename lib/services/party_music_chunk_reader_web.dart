import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

Stream<Uint8List> readPartyMusicChunks(PlatformFile file, int chunkSize) async* {
  if (chunkSize < 1) {
    throw ArgumentError.value(chunkSize, 'chunkSize');
  }

  final stream = file.readStream;
  if (stream == null) {
    final bytes = file.bytes;
    if (bytes == null || bytes.length != file.size) {
      throw StateError('The selected file could not be read.');
    }
    for (var offset = 0; offset < bytes.length; offset += chunkSize) {
      final end = offset + chunkSize < bytes.length
          ? offset + chunkSize
          : bytes.length;
      yield Uint8List.sublistView(bytes, offset, end);
    }
    return;
  }

  final buffer = BytesBuilder(copy: false);
  var totalRead = 0;
  await for (final sourceChunk in stream) {
    var offset = 0;
    while (offset < sourceChunk.length) {
      final available = sourceChunk.length - offset;
      final needed = chunkSize - buffer.length;
      final length = available < needed ? available : needed;
      buffer.add(sourceChunk.sublist(offset, offset + length));
      offset += length;
      totalRead += length;
      if (buffer.length == chunkSize) {
        yield buffer.takeBytes();
      }
    }
  }
  if (buffer.length > 0) {
    yield buffer.takeBytes();
  }
  if (totalRead != file.size) {
    throw StateError('The selected file could not be read completely.');
  }
}
