// İNTERNETTEN AYET SESİ (yalnız sessiz sürüm): ses uygulamanın içinde gelmez, herkese açık ses deposundan
// (acelik912-ux/Hafizduyansi-ses) ya akıtılır ("Sadece dinle") ya da istenirse telefona indirilir ("İndirip çal").
// İndirme yalnız kullanıcı isteyince/seçince olur; indirilenler Ayarlar'dan silinir. Anahtar: ONLINE_SES (varsayılan açık).
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'online_dosya.dart';
import 'veri.dart';

const bool onlineSesAcik = bool.fromEnvironment('ONLINE_SES', defaultValue: true);
const String _kok = 'https://raw.githubusercontent.com/acelik912-ux/Hafizduyansi-ses/main';

/// Bir okuyucu: kimlik, görünen ad, depodaki klasör (ses/<klasör>/<SSS>/<SSSAAA>.mp3).
class SesOkuyucu {
  final String id, ad, klasor;
  const SesOkuyucu(this.id, this.ad, this.klasor);
}

const _varsayilanOkuyucular = [SesOkuyucu('katami', 'Nâsır el-Katâmî', 'ses/katami')];

class OnlineSes extends ChangeNotifier {
  static const _pref = 'hd_onlines_v1';
  static const _prefOk = 'hd_onlineok_v1'; // seçili okuyucu
  static const _prefListe = 'hd_onlineokl_v1'; // son indirilen okuyucu listesi
  String mod = 'dinle'; // 'dinle' = yalnız akıt, 'indir' = çalınan ayeti telefona da indir
  String? _klasor;
  List<SesOkuyucu> okuyucular = _varsayilanOkuyucular;
  String okuyucuId = 'katami';
  Set<String> _inen = {};
  int boyut = 0;
  // toplu indirme durumu
  bool indiriyor = false;
  int yapilan = 0, toplam = 0;
  String? hata;
  bool _iptal = false;

  bool get acik => sessizSurum && onlineSesAcik;
  bool get indirilebilir => !kIsWeb && _klasor != null;
  int get inenSayi => _inen.length;
  static String kod(int s, int n) => '${s.toString().padLeft(3, '0')}${n.toString().padLeft(3, '0')}';
  SesOkuyucu get okuyucu => okuyucular.firstWhere((o) => o.id == okuyucuId, orElse: () => okuyucular.first);
  String get okuyucuAd => okuyucu.ad;
  // eski kurulumlarla uyum: Katâmî eski klasörde kalır
  String get _altKlasor => okuyucu.id == 'katami' ? 'online_ses' : 'online_ses_${okuyucu.id.replaceAll(RegExp(r'[^a-z0-9_]'), '')}';

  String url(int s, int n) {
    final k = kod(s, n);
    return '$_kok/${okuyucu.klasor}/${k.substring(0, 3)}/$k.mp3';
  }

  bool inmisMi(int s, int n) => _inen.contains(kod(s, n));
  String? yerel(int s, int n) => indirilebilir && inmisMi(s, n) ? '$_klasor/${kod(s, n)}.mp3' : null;

  Future<void> yukle() async {
    if (!acik) return;
    try {
      final sp = await SharedPreferences.getInstance();
      mod = sp.getString(_pref) == 'indir' ? 'indir' : 'dinle';
      okuyucuId = sp.getString(_prefOk) ?? 'katami';
      _listeOku(sp.getString(_prefListe));
    } catch (_) {}
    _klasor = await onlineKlasor(_altKlasor);
    await _tara();
    _listeyiYenile(); // arka planda: yeni okuyucular varsa gelir
  }

  void _listeOku(String? j) {
    if (j == null) return;
    try {
      final l = [
        for (final e in jsonDecode(j) as List)
          SesOkuyucu('${(e as Map)['id']}', '${e['ad']}', '${e['klasor']}'),
      ];
      if (l.isNotEmpty) okuyucular = l;
    } catch (_) {}
  }

  Future<void> _listeyiYenile() async {
    final j = await onlineMetin('$_kok/okuyucular.json');
    if (j == null) return;
    _listeOku(j);
    try {
      (await SharedPreferences.getInstance()).setString(_prefListe, j);
    } catch (_) {}
    notifyListeners();
  }

  /// Okuyucuyu değiştirir (her okuyucunun indirilenleri ayrı klasörde durur).
  Future<void> okuyucuSec(String id) async {
    if (id == okuyucuId || indiriyor) return;
    okuyucuId = id;
    try {
      (await SharedPreferences.getInstance()).setString(_prefOk, id);
    } catch (_) {}
    _inen = {};
    boyut = 0;
    _klasor = await onlineKlasor(_altKlasor);
    notifyListeners();
    await _tara();
  }

  Future<void> _tara() async {
    if (_klasor == null) return;
    _inen = await onlineListe(_klasor!);
    boyut = await onlineBoyut(_klasor!);
    notifyListeners();
  }

  Future<void> modAyarla(String m) async {
    mod = m == 'indir' ? 'indir' : 'dinle';
    notifyListeners();
    try {
      (await SharedPreferences.getInstance()).setString(_pref, mod);
    } catch (_) {}
  }

  /// Çalmadan önce: telefonda varsa onun yolu; yoksa "indir" modunda indirip yolunu verir; "dinle" modunda null (akıtılır).
  Future<String?> hazirla(int s, int n) async {
    final y = yerel(s, n);
    if (y != null) return y;
    if (mod == 'indir' && indirilebilir && await _bir(s, n)) return yerel(s, n);
    return null;
  }

  Future<bool> _bir(int s, int n) async {
    final k = kod(s, n);
    if (!await onlineIndir(url(s, n), '$_klasor/$k.mp3')) return false;
    _inen = {..._inen, k};
    notifyListeners();
    return true;
  }

  /// Verilen ayetleri (sûre, ayet) telefona indirir; inmiş olanlar atlanır. 4 dosya birden.
  Future<void> indir(List<(int, int)> liste) async {
    if (indiriyor || !indirilebilir) return;
    final eksik = [for (final e in liste) if (!inmisMi(e.$1, e.$2)) e];
    if (eksik.isEmpty) return;
    indiriyor = true;
    _iptal = false;
    hata = null;
    yapilan = 0;
    toplam = eksik.length;
    notifyListeners();
    var sira = 0, basarisiz = 0;
    Future<void> isci() async {
      while (!_iptal) {
        if (sira >= eksik.length) return;
        final e = eksik[sira++];
        if (!await _bir(e.$1, e.$2)) basarisiz++;
        yapilan++;
        if (yapilan % 5 == 0) notifyListeners();
      }
    }

    await Future.wait([for (var i = 0; i < 4; i++) isci()]);
    if (basarisiz > 0 && !_iptal) hata = '$basarisiz ses indirilemedi. İnternet bağlantını kontrol edip yeniden dene.';
    indiriyor = false;
    await _tara();
  }

  void iptal() => _iptal = true;

  Future<void> silHepsi() async {
    if (_klasor == null) return;
    await onlineSilHepsi(_klasor!);
    await _tara();
  }
}

final onlineSes = OnlineSes();

/// Ayet panelinde ses düğmeleri görünsün mü: sesli sürümde hep; sessizde internet sesi açıksa ya da kendi kaydı varsa.
bool sesGoster(Ayet a, bool Function(int, int) kendiVar) => !sessizSurum || onlineSes.acik || kendiVar(a.sura, a.no);
