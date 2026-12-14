import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

Stream<Uint8List> readPartyMusicChunks(PlatformFile file, int chunkSize) async* {
  if (chunkSize < 1) {
    throw ArgumentError.value(chunkSize, 'chunkSize');
  }
  if (file.path != null) {
    final handle = await File(file.path!).open();
    try {
      var offset = 0;
      while (offset < file.size) {
        final remaining = file.size - offset;
        final length = remaining < chunkSize ? remaining : chunkSize;
        await handle.setPosition(offset);
        final bytes = await handle.read(length);
        if (bytes.length != length) {
          throw StateError('The selected file could not be read completely.');
        }
        offset += bytes.length;
        yield bytes;
      }
    } finally {
      await handle.close();
    }
    return;
  }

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
}
