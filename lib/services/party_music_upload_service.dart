import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';

import '../core/constants/api_constants.dart';
import 'party_music_chunk_reader.dart';

class PartyMusicUploadResult {
  final String assetId;
  final String trackName;
  final String streamUrl;

  const PartyMusicUploadResult({
    required this.assetId,
    required this.trackName,
    required this.streamUrl,
  });
}

class PartyMusicUploadService {
  static const int maxFileSize = 10 * 1024 * 1024 * 1024;
  static const int chunkSize = 8 * 1024 * 1024;
  static const int _maxChunkAttempts = 4;

  final Dio _dio;

  PartyMusicUploadService(this._dio);

  Future<PartyMusicUploadResult> upload({
    required int partyId,
    required PlatformFile file,
    required void Function(double progress) onProgress,
    required CancelToken cancelToken,
  }) async {
    if (file.size < 1 || file.size > maxFileSize) {
      throw StateError('Choose an audio file up to 10 GB.');
    }

    final clientKey = sha256
        .convert(utf8.encode('$partyId:${file.name}:${file.size}'))
        .toString();
    final startResponse = await _post(
      'start',
      {
        'party_id': partyId,
        'file_name': file.name,
        'file_size': file.size,
        'client_key': clientKey,
      },
      cancelToken,
    );
    final startData = _responseData(startResponse);
    if (startData['completed'] == true) {
      final assetId = startData['asset_id']?.toString();
      final trackName = startData['track_name']?.toString();
      final streamUrl = startData['stream_url']?.toString();
      if (assetId == null ||
          trackName == null ||
          streamUrl == null ||
          assetId.isEmpty ||
          trackName.isEmpty ||
          streamUrl.isEmpty) {
        throw StateError('The music upload response was incomplete.');
      }
      onProgress(1);
      return PartyMusicUploadResult(
        assetId: assetId,
        trackName: trackName,
        streamUrl: streamUrl,
      );
    }

    final uploadId = startData['upload_id']?.toString();
    final serverChunkSize = _toInt(startData['chunk_size']);
    final chunkCount = _toInt(startData['chunk_count']);
    final received = startData['received_chunks'];
    if (uploadId == null ||
        !RegExp(r'^[a-f0-9]{32}$').hasMatch(uploadId) ||
        serverChunkSize != chunkSize ||
        chunkCount != (file.size / chunkSize).ceil() ||
        received is! Map) {
      throw StateError('The music upload response was incomplete.');
    }

    var completedBytes = 0;
    var chunkIndex = 0;
    await for (final bytes in readPartyMusicChunks(file, chunkSize)) {
      final hash = sha256.convert(bytes).toString();
      final previousHash = received[chunkIndex.toString()]?.toString();
      if (previousHash != hash) {
        await _uploadChunk(
          partyId: partyId,
          uploadId: uploadId,
          chunkIndex: chunkIndex,
          hash: hash,
          bytes: bytes,
          completedBytes: completedBytes,
          totalBytes: file.size,
          onProgress: onProgress,
          cancelToken: cancelToken,
        );
      }
      completedBytes += bytes.length;
      chunkIndex++;
      onProgress(completedBytes / file.size);
    }
    if (chunkIndex != chunkCount || completedBytes != file.size) {
      throw StateError('The selected file could not be read completely.');
    }

    final completeResponse = await _post(
      'complete',
      {
        'party_id': partyId,
        'upload_id': uploadId,
      },
      cancelToken,
    );
    final result = _responseData(completeResponse);
    final assetId = result['asset_id']?.toString();
    final trackName = result['track_name']?.toString();
    final streamUrl = result['stream_url']?.toString();
    if (assetId == null ||
        trackName == null ||
        streamUrl == null ||
        assetId.isEmpty ||
        trackName.isEmpty ||
        streamUrl.isEmpty) {
      throw StateError('The music upload response was incomplete.');
    }

    onProgress(1);
    return PartyMusicUploadResult(
      assetId: assetId,
      trackName: trackName,
      streamUrl: streamUrl,
    );
  }

  Future<void> _uploadChunk({
    required int partyId,
    required String uploadId,
    required int chunkIndex,
    required String hash,
    required List<int> bytes,
    required int completedBytes,
    required int totalBytes,
    required void Function(double progress) onProgress,
    required CancelToken cancelToken,
  }) async {
    Object? lastError;
    for (var attempt = 0; attempt < _maxChunkAttempts; attempt++) {
      try {
        final response = await _dio.post(
          '${ApiConstants.baseUrl}/party-music-upload.php',
          data: FormData.fromMap({
            'action': 'chunk',
            'party_id': partyId.toString(),
            'upload_id': uploadId,
            'chunk_index': chunkIndex.toString(),
            'chunk_sha256': hash,
            'chunk_file': MultipartFile.fromBytes(
              bytes,
              filename: 'chunk.bin',
            ),
          }),
          options: Options(sendTimeout: const Duration(minutes: 20)),
          cancelToken: cancelToken,
          onSendProgress: (sent, total) {
            if (total > 0) {
              onProgress(
                ((completedBytes + bytes.length * sent / total) / totalBytes)
                    .clamp(0, 1)
                    .toDouble(),
              );
            }
          },
        );
        _responseData(response);
        return;
      } catch (error) {
        if (error is DioException && CancelToken.isCancel(error)) rethrow;
        if (error is StateError) rethrow;
        if (error is DioException &&
            (error.response?.statusCode ?? 0) >= 400 &&
            (error.response?.statusCode ?? 0) < 500 &&
            error.response?.statusCode != 429) {
          rethrow;
        }
        lastError = error;
        if (attempt + 1 < _maxChunkAttempts) {
          await Future<void>.delayed(Duration(seconds: 1 << attempt));
        }
      }
    }
    throw StateError(
      'Upload interrupted. Select the same file again to resume. $lastError',
    );
  }

  Future<Response<dynamic>> _post(
    String action,
    Map<String, Object> data,
    CancelToken cancelToken,
  ) {
    return _dio.post(
      '${ApiConstants.baseUrl}/party-music-upload.php',
      data: {'action': action, ...data},
      options: Options(sendTimeout: const Duration(minutes: 20)),
      cancelToken: cancelToken,
    );
  }

  Map<String, dynamic> _responseData(Response<dynamic> response) {
    if (response.data is! Map) {
      throw StateError('The music upload response was incomplete.');
    }
    final body = Map<String, dynamic>.from(response.data as Map);
    if (body['success'] != true || body['data'] is! Map) {
      final message = body['message']?.toString();
      throw StateError(
        message?.isNotEmpty == true
            ? message!
            : 'The music upload response was incomplete.',
      );
    }
    return Map<String, dynamic>.from(body['data'] as Map);
  }

  int? _toInt(dynamic value) {
    if (value is int) return value;
    if (value is String) return int.tryParse(value);
    return null;
  }
}
