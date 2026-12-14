import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

Future<String?> onlineKlasor([String alt = 'online_ses']) async {
  try {
    final d = Directory('${(await getApplicationDocumentsDirectory()).path}/$alt');
    await d.create(recursive: true);
    return d.path;
  } catch (_) {
    return null;
  }
}

/// Klasördeki indirilmiş ayetler ('SSSAAA').
Future<Set<String>> onlineListe(String klasor) async {
  final out = <String>{};
  try {
    await for (final f in Directory(klasor).list()) {
      final ad = f.uri.pathSegments.last;
      final m = RegExp(r'^(\d{6})\.mp3$').firstMatch(ad);
      if (m != null && f is File && await f.length() > 0) out.add(m[1]!);
    }
  } catch (_) {}
  return out;
}

/// [url]'yi [hedef] dosyasına indirir (önce .tmp'ye yazar, bitince adını değiştirir). Başarılıysa true.
Future<bool> onlineIndir(String url, String hedef) async {
  final tmp = File('$hedef.tmp');
  final c = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final r = await (await c.getUrl(Uri.parse(url))).close().timeout(const Duration(seconds: 40));
    if (r.statusCode != 200) {
      await r.drain<void>();
      return false;
    }
    final sink = tmp.openWrite();
    await r.timeout(const Duration(seconds: 40)).pipe(sink);
    if (await tmp.length() == 0) {
      await tmp.delete();
      return false;
    }
    await tmp.rename(hedef);
    return true;
  } catch (_) {
    try {
      if (await tmp.exists()) await tmp.delete();
    } catch (_) {}
    return false;
  } finally {
    c.close(force: true);
  }
}

Future<int> onlineBoyut(String klasor) async {
  var t = 0;
  try {
    await for (final f in Directory(klasor).list()) {
      if (f is File) t += await f.length();
    }
  } catch (_) {}
  return t;
}

Future<void> onlineSilHepsi(String klasor) async {
  try {
    await for (final f in Directory(klasor).list()) {
      if (f is File) await f.delete();
    }
  } catch (_) {}
}

Future<bool> onlineVar(String yol) async {
  try {
    final f = File(yol);
    return await f.exists() && await f.length() > 0;
  } catch (_) {
    return false;
  }
}

/// Küçük bir metin dosyasını (liste) indirir; olmazsa null.
Future<String?> onlineMetin(String url) async {
  final c = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final r = await (await c.getUrl(Uri.parse(url))).close().timeout(const Duration(seconds: 12));
    if (r.statusCode != 200) {
      await r.drain<void>();
      return null;
    }
    return await r.transform(const Utf8Decoder()).join().timeout(const Duration(seconds: 12));
  } catch (_) {
    return null;
  } finally {
    c.close(force: true);
  }
}
