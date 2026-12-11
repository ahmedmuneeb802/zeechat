import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Largest attachment: media lives in Firestore chunks on the free plan.
const maxMediaBytes = 8 * 1024 * 1024;

/// Keeps downloaded / sent media on the phone.
class MediaStore {
  static Future<Directory> _dir() async {
    final base = await getApplicationSupportDirectory();
    return Directory('${base.path}/media').create(recursive: true);
  }

  static String _safe(String n) => n.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');

  static Future<String?> find(String name) async {
    if (kIsWeb) return null;
    final f = File('${(await _dir()).path}/${_safe(name)}');
    return await f.exists() ? f.path : null;
  }

  static Future<String> save(String name, Uint8List bytes, {String mime = 'application/octet-stream'}) async {
    if (kIsWeb) return 'data:$mime;base64,${base64Encode(bytes)}';
    final f = File('${(await _dir()).path}/${_safe(name)}');
    final tmp = File('${f.path}.part');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(f.path);
    return f.path;
  }
}

String mimeFor(String ext) => switch (ext.toLowerCase()) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'wav' => 'audio/wav',
      'mp4' => 'video/mp4',
      'pdf' => 'application/pdf',
      _ => 'application/octet-stream',
    };

String fileSizeLabel(int b) =>
    b < 1024 * 1024 ? '${(b / 1024).ceil()} KB' : '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
