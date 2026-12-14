import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vamper/services/party_music_chunk_reader.dart';

void main() {
  test(
    'splits a selected file into fixed chunks and a final remainder',
    () async {
      final file = PlatformFile(
        name: 'party.mp3',
        size: 5,
        bytes: Uint8List.fromList([1, 2, 3, 4, 5]),
      );

      final chunks = await readPartyMusicChunks(file, 2).toList();

      expect(chunks.map((chunk) => chunk.length), [2, 2, 1]);
      expect(chunks.expand((chunk) => chunk).toList(), [1, 2, 3, 4, 5]);
    },
  );

  test(
    'rejects a selected file whose bytes do not match its reported size',
    () async {
      final file = PlatformFile(
        name: 'party.mp3',
        size: 3,
        bytes: Uint8List.fromList([1, 2]),
      );

      await expectLater(
        readPartyMusicChunks(file, 2).toList(),
        throwsA(isA<StateError>()),
      );
    },
  );
}
