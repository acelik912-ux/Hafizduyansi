// ELİF-BA SESİ: harf, hece, hareke ve kelimelere dokununca erkek sesiyle okunuşu çalınır. Kayıtlar herkese açık ses
// deposundan (ses/elifba/<kimlik>.mp3) gelir, küçük olduğu için ilk çalışta telefona kaydedilir; sonra internetsiz çalar.
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'online_dosya.dart';
import 'ortak.dart';

const String _taban = 'https://raw.githubusercontent.com/acelik912-ux/Hafizduyansi-ses/main/ses/elifba';

class ElifSes extends ChangeNotifier {
  AudioPlayer? _p;
  String? _klasor;
  bool _hazir = false;
  String? caliyor; // çalan kaydın kimliği (vurgu için)

  static String url(String id) => '$_taban/$id.mp3';

  Future<void> cal(BuildContext context, String id) async {
    try {
      if (!_hazir) {
        _klasor = kIsWeb ? null : await onlineKlasor('elifba_ses2');
        _hazir = true;
        _p = AudioPlayer();
        _p!.onPlayerComplete.listen((_) {
          caliyor = null;
          notifyListeners();
        });
      }
      final p = _p!;
      await p.stop();
      caliyor = id;
      notifyListeners();
      if (_klasor != null) {
        final yol = '$_klasor/$id.mp3';
        if (!await onlineVar(yol) && !await onlineIndir(url(id), yol)) throw Exception('yok');
        await p.play(DeviceFileSource(yol));
      } else {
        await p.play(UrlSource(url(id)));
      }
    } catch (_) {
      caliyor = null;
      notifyListeners();
      if (context.mounted) bilgi(context, 'Bu sesin kaydı henüz yok ya da internet bağlantısı yok.');
    }
  }
}

final elifSes = ElifSes();
