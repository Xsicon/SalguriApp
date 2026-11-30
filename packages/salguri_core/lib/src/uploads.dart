import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import 'package:firebase_storage/firebase_storage.dart';

import 'api/api_error.dart';
import 'device.dart';
import 'strings.dart';

/// Files go to Cloud Storage first, straight from the app, into the folder
/// the storage rules allow for them (identity/{uid}/, listings/{businessId}/,
/// ...); the app then hands the API the path, which checks it again.
class FileUploads {
  FileUploads({required String Function() language, FirebaseStorage? storage})
      : _language = language,
        _storage = storage;

  final String Function() _language;
  final FirebaseStorage? _storage;

  FirebaseStorage get _bucket => _storage ?? FirebaseStorage.instance;

  /// Uploads [bytes] into [folder] under a new random name and returns the
  /// path to send to the API. [extension] is the file's, e.g. "jpg".
  Future<String> upload(String folder, Uint8List bytes, {required String extension, required String contentType}) async {
    final path = '${folder.replaceAll(RegExp(r'/+$'), '')}/${randomId()}.${extension.toLowerCase()}';
    try {
      await _bucket.ref(path).putData(bytes, SettableMetadata(contentType: contentType));
      return path;
    } on FirebaseException catch (e) {
      final strings = CoreStrings.of(_language());
      throw ApiError(
        status: 0,
        code: e.code == 'retry-limit-exceeded' ? ApiError.offlineCode : 'UPLOAD_FAILED',
        message: e.code == 'retry-limit-exceeded' ? strings.offline : strings.somethingWentWrong,
      );
    }
  }

  /// Starts uploading [bytes] into [folder] and returns at once: the job
  /// reports how far it got (0 to 1) and can be stopped. Its [UploadJob.path]
  /// completes with the path to send to the API, or with [UploadCancelled].
  UploadJob start(String folder, Uint8List bytes, {required String extension, required String contentType}) {
    final path = '${folder.replaceAll(RegExp(r'/+$'), '')}/${randomId()}.${extension.toLowerCase()}';
    final task = _bucket.ref(path).putData(bytes, SettableMetadata(contentType: contentType));
    final job = UploadJob._(task);
    final sub = task.snapshotEvents.listen((s) {
      if (s.totalBytes > 0) job.progress.value = s.bytesTransferred / s.totalBytes;
    }, onError: (_) {});
    job._done = task.then((_) => path).catchError((Object e) {
      if (e is FirebaseException && e.code == 'canceled') throw const UploadCancelled();
      final strings = CoreStrings.of(_language());
      final offline = e is FirebaseException && e.code == 'retry-limit-exceeded';
      throw ApiError(status: 0, code: offline ? ApiError.offlineCode : 'UPLOAD_FAILED', message: offline ? strings.offline : strings.somethingWentWrong);
    }).whenComplete(sub.cancel);
    return job;
  }

  /// Uploads [bytes] to exactly [path], e.g. a photo's small copy next to
  /// it (listings/{businessId}/thumbs/...).
  Future<void> uploadTo(String path, Uint8List bytes, {required String contentType}) async {
    try {
      await _bucket.ref(path).putData(bytes, SettableMetadata(contentType: contentType));
    } on FirebaseException catch (e) {
      final strings = CoreStrings.of(_language());
      final offline = e.code == 'retry-limit-exceeded';
      throw ApiError(status: 0, code: offline ? ApiError.offlineCode : 'UPLOAD_FAILED', message: offline ? strings.offline : strings.somethingWentWrong);
    }
  }

  /// A link to show an uploaded file the storage rules let this person read
  /// (listing photos, for instance), e.g. right after uploading it.
  Future<String> downloadUrl(String path) => _bucket.ref(path).getDownloadURL();

  /// The content type for a picked file's extension.
  static String contentTypeFor(String extension) => switch (extension.toLowerCase()) {
        'png' => 'image/png',
        'heic' => 'image/heic',
        'webp' => 'image/webp',
        'pdf' => 'application/pdf',
        _ => 'image/jpeg',
      };
}

/// An upload under way: [progress] from 0 to 1, [cancel] to stop it.
class UploadJob {
  UploadJob._(this._task);

  final UploadTask _task;
  late final Future<String> _done;
  final progress = ValueNotifier<double>(0);

  /// The uploaded file's path, once it's all there.
  Future<String> get path => _done;

  Future<void> cancel() => _task.cancel();
}

/// The person stopped an upload.
class UploadCancelled implements Exception {
  const UploadCancelled();
}
