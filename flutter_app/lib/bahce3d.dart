// 3B BAHÇE: birinci şahıs gezinti. Çitle çevrili bahçede yalnızca cüzün 20 ağacı var; ağaçlar (tema PNG'leri,
// tam çözünürlük) kameraya dönük levhalar olarak derinliğe göre çizilir.
// Yere çift dokununca oraya yürünür, ağaca çift dokununca önüne gidilir (yakınsa sayfası açılır), yana kaydırınca dönülür,
// iki parmakla yakınlaşılır / uzaklaşılır.
// Kendiliğinden kıpırdayan bir şey yok: sahne yalnızca kullanıcı hareket ettirirken değişir.
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'capa.dart';
import 'ortak.dart';
import 'veri.dart';
import 'ozel_gorsel.dart';

const _goz = 1.55, _agacH = 4.4, _aralik = 4.4, _yanX = 2.5, _yolW = 0.85;
const _citX = 6.5, _citZ0 = -5.0, _citH = 1.0; // çit: x = ±_citX, z = _citZ0 .. son ağaç + 4.5
const _uzan = 4.6; // bu mesafeden yakındaki ağaca dokununca sayfası açılır
const _yanas = 3.4; // ağaca dokununca tam karşısında (yolun öbür yanında) durulan mesafe
const _hiz = 3.2; // yürüme hızı (m/sn)
const _yakin = 0.3; // kameranın önündeki kesme düzlemi
const _gorus = 70.0; // en uzak çizim mesafesi
const _carpR = 1.5; // ağacın dibine girilmez; karşıdaki ağacın duruş yeri (5 - _yanas = 1,6 m) bundan dışarıda kalmalı

class _Kam {
  double x, z, yaw; // yaw 0 = +z yönüne (yol boyunca) bakış
  double zum = 1; // iki parmakla yakınlaştırma (görüş açısını daraltır)
  _Kam(this.x, this.z, this.yaw);
}

final _kameralar = <int, _Kam>{}; // cüz -> son konum (ağaçtan dönünce aynı yerde durulur)
// ---- zemin: gerçek doku + gölgelendirici (assets/doku, shaders/zemin.frag). Yüklenemezse eski çokgen zemin kullanılır.
class _ZSet {
  final ui.Image gI, gK, pI, pK;
  final Map<String, dynamic> bilgi; // <ad>_set.json: cimOrt, yolOrt (ortalama renkler), sis, sisMax, kivrim, ufuk
  _ZSet(this.gI, this.gK, this.pI, this.pK, this.bilgi);
  double sayi(String k, int i) => ((bilgi[k] as List)[i] as num).toDouble();
  double get ufuk => (bilgi['ufuk'] as num).toDouble();
  double get sisMax => (bilgi['sisMax'] as num).toDouble();
  double get kivrim => (bilgi['kivrim'] as num).toDouble();
}

class _Zemin {
  static ui.FragmentProgram? prog;
  static ui.Image? gI, gK, pI, pK;
  static bool deniyor = false;
  static final setler = <String, _ZSet>{}; // sahneye özel dokular (assets/doku/<ad>_cim_i.png ...)
  static final _setDeniyor = <String>{};
  static bool get hazir => prog != null && gI != null && gK != null && pI != null && pK != null;

  static Future<ui.Image> _img(String yol) async {
    final b = await rootBundle.load(yol);
    final codec = await ui.instantiateImageCodec(b.buffer.asUint8List());
    return (await codec.getNextFrame()).image;
  }

  static Future<void> yukleSet(String ad) async {
    if (ad.isEmpty || setler.containsKey(ad) || !_setDeniyor.add(ad)) return;
    try {
      final r = await Future.wait([
        _img('assets/doku/${ad}_cim_i.png'),
        _img('assets/doku/${ad}_cim_k.png'),
        _img('assets/doku/${ad}_yol_i.png'),
        _img('assets/doku/${ad}_yol_k.png'),
      ]);
      final j = jsonDecode(await rootBundle.loadString('assets/doku/${ad}_set.json')) as Map<String, dynamic>;
      setler[ad] = _ZSet(r[0], r[1], r[2], r[3], j);
    } catch (e) {
      debugPrint('$ad zemin dokusu yüklenemedi: $e');
    }
  }

  static Future<void> yukle() async {
    if (hazir || deniyor) return;
    deniyor = true;
    try {
      final r = await Future.wait([
        ui.FragmentProgram.fromAsset('shaders/zemin.frag'),
        _img('assets/doku/cim_i.png'),
        _img('assets/doku/cim_k.png'),
        _img('assets/doku/yol_i.png'),
        _img('assets/doku/yol_k.png'),
      ]);
      prog = r[0] as ui.FragmentProgram;
      gI = r[1] as ui.Image;
      gK = r[2] as ui.Image;
      pI = r[3] as ui.Image;
      pK = r[4] as ui.Image;
    } catch (e) {
      debugPrint('zemin dokusu yüklenemedi: $e');
    }
    deniyor = false;
  }
}

// ---- duvarın ötesindeki seyrek orman: Gemini ağaç görselleri (otlak_agac_N.png, saydam arka planlı), dünyaya sabit yerleştirilir
class _Orman {
  static final setler = <String, List<ui.Image>>{};
  static final _deniyor = <String>{};

  static Future<void> yukle(String ad) async {
    if (ad.isEmpty || !_deniyor.add(ad)) return;
    final agaclar = setler[ad] = <ui.Image>[];
    for (var i = 0; i < 12; i++) {
      try {
        final b = await rootBundle.load('assets/doku/${ad}_agac_$i.png');
        final codec = await ui.instantiateImageCodec(b.buffer.asUint8List());
        agaclar.add((await codec.getNextFrame()).image);
      } catch (e) {
        break; // görsel yoksa orman çizilmez
      }
    }
  }
}

// ---- taş duvar dokusu (Gemini): yatayda tekrarlanır, bahçe duvarına kaplanır
class _Duvar {
  static final setler = <String, ui.Image>{};
  static final _deniyor = <String>{};
  static const boy = 4.43; // dokunun metre karşılığı (yükseklik 1,1 m)

  static Future<void> yukle(String ad) async {
    if (ad.isEmpty || !_deniyor.add(ad)) return;
    try {
      final b = await rootBundle.load('assets/doku/${ad}_duvar.jpg');
      final codec = await ui.instantiateImageCodec(b.buffer.asUint8List());
      setler[ad] = (await codec.getNextFrame()).image;
    } catch (e) {
      debugPrint('$ad duvar dokusu yüklenemedi: $e');
    }
  }
}

// ---- ufuk panoraması (Gemini): yarım turu (180°) kaplar, ikinci yarı aynalanır → 360° dikişsiz. Her şey sabit; yalnızca bakışla kayar.
class _Pano {
  static final resimler = <String, ui.Image>{};
  static final _deniyor = <String>{};

  static Future<void> yukle(String ad) async {
    if (ad.isEmpty || resimler.containsKey(ad) || !_deniyor.add(ad)) return;
    try {
      final b = await rootBundle.load('assets/doku/${ad}_pano.jpg');
      final codec = await ui.instantiateImageCodec(b.buffer.asUint8List());
      resimler[ad] = (await codec.getNextFrame()).image;
    } catch (e) {
      debugPrint('$ad panoraması yüklenemedi: $e');
    }
  }

  static void ciz(Canvas c, ui.Image im, double W, double yH, double f, double yaw, double ufukOran) {
    final pw = im.width.toDouble(), ph = im.height.toDouble();
    final olc = f / (pw / math.pi); // ekran pikseli / kaynak pikseli
    final ufukSatir = ufukOran * ph; // panoramada ufuk satırı (ağaç diplerinin zemine değdiği yer)
    final ust = yH - ufukSatir * olc, alt = yH + (ph - ufukSatir) * olc;
    const adim = 6.0;
    final n = (W / adim).ceil() + 1;
    final pos = Float32List(n * 4), tex = Float32List(n * 4);
    for (var i = 0; i < n; i++) {
      final x = math.min(W, i * adim), a = yaw + 0.9 + math.atan((x - W / 2) / f); // +0.9: ayna çizgisi başlangıç bakışının dışında
      var t = (a / math.pi) % 2.0; // 0..2: ilk yarı düz, ikinci yarı ayna
      if (t < 0) t += 2;
      final u = (t <= 1 ? t : 2 - t) * pw;
      pos[i * 4] = x; pos[i * 4 + 1] = ust;
      pos[i * 4 + 2] = x; pos[i * 4 + 3] = alt;
      tex[i * 4] = u.clamp(0.0, pw - 1); tex[i * 4 + 1] = 0;
      tex[i * 4 + 2] = u.clamp(0.0, pw - 1); tex[i * 4 + 3] = ph;
    }
    final sh = ui.ImageShader(im, TileMode.clamp, TileMode.clamp, Matrix4.identity().storage, filterQuality: FilterQuality.medium);
    if (ust > 0) {
      // görüntünün üstünde kalan gökyüzü: üst satır yukarı doğru uzatılır (sert şerit olmasın)
      final p2 = Float32List.fromList(pos), t2 = Float32List.fromList(tex);
      for (var i = 0; i < n; i++) {
        p2[i * 4 + 1] = -2; p2[i * 4 + 3] = ust + 1;
        t2[i * 4 + 3] = 0;
      }
      c.drawVertices(ui.Vertices.raw(ui.VertexMode.triangleStrip, p2, textureCoordinates: t2), BlendMode.src, Paint()..shader = sh);
    }
    c.drawVertices(ui.Vertices.raw(ui.VertexMode.triangleStrip, pos, textureCoordinates: tex), BlendMode.src, Paint()..shader = sh);
  }
}


final _resimler = <String, ui.Image>{};
bool _ipucuGoruldu = false;

Future<void> _resim(String p) async {
  if (_resimler.containsKey(p)) return;
  if (p.startsWith('ozel:')) {
    // aynı nesnenin eski özel sürümlerini bellekten at
    final onek = '${p.split(':').take(2).join(':')}:';
    for (final k in _resimler.keys.where((k) => k.startsWith(onek)).toList()) { _resimler.remove(k)?.dispose(); }
  }
  final ozel = ozelGorsel.bayt(p); // 'ozel:...' = kullanıcının kendi resmi
  final bayt = ozel ?? (await rootBundle.load(p)).buffer.asUint8List();
  final codec = await ui.instantiateImageCodec(bayt);
  _resimler[p] = (await codec.getNextFrame()).image;
}

class _Agac {
  final String? src;
  final double x, z;
  final int idx; // sayfa sırası
  const _Agac(this.src, this.x, this.z, this.idx);
}

class _Cizim {
  final _Agac s;
  final Rect r; // ekrandaki yeri
  final double d; // derinlik
  const _Cizim(this.s, this.r, this.d);
}

// merkez etrafında dikey sıkıştırılmış (elips) radyal degrade matrisi
Float64List _elips(Offset m, double oran) => (Matrix4.identity()
      ..translate(m.dx, m.dy)
      ..scale(1.0, oran)
      ..translate(-m.dx, -m.dy))
    .storage;

// sahte rastgele (çimen, çiçek her karede aynı yerde dursun)
double _h(int i, int j, int n) {
  var v = (i * 73856093) ^ (j * 19349663) ^ (n * 83492791);
  v = (v ^ (v >> 13)) * 1274126177;
  v = v ^ (v >> 16);
  return (v & 0xFFFF) / 65535;
}

double _aci(double a) {
  while (a > math.pi) {
    a -= 2 * math.pi;
  }
  while (a < -math.pi) {
    a += 2 * math.pi;
  }
  return a;
}

class Bahce3B extends StatefulWidget {
  final int kimlik; // cüz no (konum hatırlamak için)
  final List<Sayfa> pages;
  final String? Function(int) agac;
  final String Function(int) ad; // ağaç / maden adı
  final String sahne; // 'bahce' | 'magara' | 'kus' | 'cayir' | 'orman' | 'gok' | 'otlak' | 'col' | 'ova' | 'sahil' | 'vadi' | 'nahl' | 'dag' | 'avlu' | 'kale' | 'cennet' | 'misir' (bkz. _ayarlar)
  final String birim; // 'ağaç' | 'maden'
  final double W, H;
  final EdgeInsets pad;
  final String? Function(int p, int k) meyve; // ağacın k. meyve görseli (0-4)
  final void Function(int) onOpen;
  final void Function(int p, int j) onAyet; // sayfanın j. ayeti
  final void Function(int p)? onIc; // cami içine gir (yalnızca 18. cüz)
  final bool Function(int p) ozel; // 1. cüzün Kayısı ağacı: yalnızca Fâtiha ve Bakara'nın ilk ayet başı
  // Ders stüdyosu: verilirse ağacın önündeki etiketler ayet görseli yerine bu metinlerdir (renk 0-4: siyah, kırmızı, sarı, yeşil, lacivert)
  final List<({String metin, int renk})> Function(int p)? metinler;
  final String Function(int p)? altYazi; // giriş kartındaki alt satır
  const Bahce3B({
    this.metinler,
    this.altYazi,
    super.key,
    required this.kimlik,
    required this.pages,
    required this.agac,
    required this.ad,
    required this.sahne,
    required this.birim,
    required this.meyve,
    required this.ozel,
    required this.W,
    required this.H,
    required this.pad,
    required this.onOpen,
    required this.onAyet,
    this.onIc,
  });
  @override
  State<Bahce3B> createState() => _Bahce3BState();
}

class _Bahce3BState extends State<Bahce3B> with SingleTickerProviderStateMixin {
  late final Ticker _t = createTicker(_tik);
  late final _Kam k = _kameralar[widget.kimlik] ??= _Kam(0, -3, 0);
  final agaclar = <_Agac>[];
  bool hazir = false;
  Offset? hedef; // yürünen nokta
  double? bakHedef; // yalnızca dönülecek yön
  int hedefIdx = -1; // ağaca gidiliyorsa sırası
  double hedefSure = 0, sureSiniri = 0;
  Duration son = Duration.zero;
  double zumBas = 1;
  List<_Cizim> cizim = [];
  List<Capa> capalar = [];
  bool _ikiParmak = false;
  double _yaw0 = 0; // dönüşün başladığı bakış yönü (küçük kaymalar odaklanmaya yol açmasın)

  int get n => widget.pages.length;
  double get zSon => 3 + ((n + 1) ~/ 2 - 1) * _aralik;
  double get citZ1 => zSon + 4.5;
  double get F => widget.W * 0.5 / math.tan(28 * math.pi / 180) * k.zum; // ~56° görüş açısı: ağaçlar yakın planda
  double get ufuk => widget.H * 0.58; // ufuk aşağıda: hafifçe yukarı bakar gibi, ağaç tacı ekranın ortasında
  bool get _bahceDuzen => _ayarOf(widget.sahne).pano.isNotEmpty; // Gemini panoramalı sahnelerde ağaçlar bahçe düzeninde (yoldan dışarı kayık, hafif ileri-geri)
  Offset agacPos(int i) {
    final yan = i % 2 == 0 ? -1 : 1;
    if (!_bahceDuzen) return Offset(yan * _yanX, 3 + (i ~/ 2) * _aralik);
    final dx = _h(i, 3, 501) * 0.9, dz = (_h(i, 4, 502) * 2 - 1) * 0.55;
    return Offset(yan * (_yanX + dx), 3 + (i ~/ 2) * _aralik + dz);
  }

  @override
  void initState() {
    super.initState();
    CapaDeposu.yukle(widget.kimlik).then((l) {
      if (mounted) setState(() => capalar = l);
    });
    for (var i = 0; i < n; i++) {
      final p = agacPos(i);
      agaclar.add(_Agac(widget.agac(i), p.dx, p.dy, i));
    }
    final yollar = {for (final a in agaclar) ?a.src};
    Future.wait(yollar.map(_resim)).whenComplete(() {
      if (mounted) setState(() => hazir = true);
    });
    if (widget.sahne != 'magara') {
      final ay0 = _ayarOf(widget.sahne);
      Future.wait([_Zemin.yukle(), _Zemin.yukleSet(ay0.doku), _Pano.yukle(ay0.pano), _Duvar.yukle(ay0.doku), _Orman.yukle(ay0.doku)]).whenComplete(() {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  // dünya (x, z) -> kamera (yan, derinlik)
  Offset kamera(double x, double z) {
    final dx = x - k.x, dz = z - k.z, c = math.cos(k.yaw), s = math.sin(k.yaw);
    return Offset(dx * c - dz * s, dx * s + dz * c);
  }

  // ekrandaki noktanın yerdeki karşılığı (ufkun üstündeyse null)
  Offset? yerde(Offset e) {
    if (e.dy <= ufuk + 2) return null;
    final d = _goz * F / (e.dy - ufuk), yan = (e.dx - widget.W / 2) * d / F, c = math.cos(k.yaw), s = math.sin(k.yaw);
    return Offset(k.x + yan * c + d * s, k.z - yan * s + d * c);
  }

  void _carp() {
    for (final a in agaclar) {
      final v = Offset(k.x - a.x, k.z - a.z), l = v.distance;
      if (l < _carpR && l > 1e-6) {
        k.x = a.x + v.dx / l * _carpR;
        k.z = a.z + v.dy / l * _carpR;
      }
    }
    k.x = k.x.clamp(-_citX + 0.7, _citX - 0.7);
    k.z = k.z.clamp(_citZ0 + 0.7, citZ1 - 0.7);
  }

  void _git(Offset h, {int agac = -1, double? bak}) {
    hedef = Offset(h.dx.clamp(-_citX + 0.7, _citX - 0.7), h.dy.clamp(_citZ0 + 0.7, citZ1 - 0.7));
    hedefIdx = agac;
    bakHedef = bak;
    if (bak != null) _yaw0 = k.yaw;
    hedefSure = 0;
    sureSiniri = (hedef! - Offset(k.x, k.z)).distance / _hiz + 3;
    _ipucuGoruldu = true;
    if (!_t.isActive) {
      son = Duration.zero;
      _t.start();
    }
  }

  // ağaca doğru dönülünce (yana kaydırma ya da göğe dokunma sonrası) o ağaca odaklan: karşısındaki duruş yerine yürü.
  // Yolda düz giderken ağaçlar yanda kaldığı için kendiliğinden odaklanılmaz.
  void _odakla() {
    if (hedef != null || _aci(k.yaw - _yaw0).abs() < 0.3) return; // belirgin bir dönüş olmalı (~17°)
    var en = -1;
    var ea = 0.3; // ~17° içindeki ağaçlar
    for (final a in agaclar) {
      final d = Offset(a.x - k.x, a.z - k.z).distance;
      if (d < 1.5 || d > 12) continue;
      if ((onu(a.idx) - Offset(k.x, k.z)).distance < 0.4) return; // zaten karşısında
      final fark = _aci(math.atan2(a.x - k.x, a.z - k.z) - k.yaw).abs();
      if (fark < ea) {
        ea = fark;
        en = a.idx;
      }
    }
    if (en >= 0) _git(onu(en), agac: en);
  }

  void _tik(Duration e) {
    final dt = ((e - son).inMicroseconds / 1e6).clamp(0.0, 0.05);
    son = e;
    var devam = false;
    if (hedef != null) {
      hedefSure += dt;
      final v = hedef! - Offset(k.x, k.z), l = v.distance;
      if (l > 0.05) {
        final m = math.min(l, _hiz * dt);
        k.x += v.dx / l * m;
        k.z += v.dy / l * m;
        _carp();
      }
      // yön: ağaca gidiyorsa ağaca, dönüyorsa istenen yöne, yürüyorsa gidilen yöne bak
      double? istek = bakHedef;
      if (hedefIdx >= 0) {
        final p = agacPos(hedefIdx);
        istek = math.atan2(p.dx - k.x, p.dy - k.z);
      } else if (istek == null && l > 0.3) {
        istek = math.atan2(v.dx, v.dy);
      }
      final fark = istek == null ? 0.0 : _aci(istek - k.yaw);
      k.yaw = _aci(k.yaw + fark.clamp(-2.4 * dt, 2.4 * dt));
      if ((l <= 0.05 && fark.abs() < 0.01) || hedefSure > sureSiniri) {
        final donustu = bakHedef != null && hedefIdx < 0;
        hedef = null;
        if (donustu) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _odakla() : null);
      } else {
        devam = true;
      }
    }
    setState(() {});
    if (!devam) _t.stop();
  }

  // ağacın tam karşısındaki duruş yeri (yolun öbür yanı): ağaç ekranın ortasında, komşuları görüş dışında
  Offset onu(int i) {
    final p = agacPos(i);
    return Offset(p.dx - p.dx.sign * _yanas, p.dy);
  }

  // dokunulan ağaç: karşısındaysan sayfasını aç, değilsen karşısına yürü
  void _sec(int i) {
    if ((onu(i) - Offset(k.x, k.z)).distance < 0.4 && hedef == null) {
      widget.onOpen(i);
      return;
    }
    _git(onu(i), agac: i);
  }

  Offset _ciftYer = Offset.zero;

  // [yuru] false (tek dokunuş): karşıdaki ağacın sayfası açılır, göğe dokunma döndürür; yerde yürüme çift dokunuşla olur
  void _dokun(Offset e, {bool yuru = true}) {
    // ağaca dokunmak yalnızca karşısındayken (odaklıyken) sayfayı açar; yürürken yanlışlıkla ağaca gidilmez.
    // Ağaca yönelmek için ona doğru dönmek yeter (bkz. _odakla).
    final yk = yakinAgac;
    for (final c in cizim.reversed) {
      final r = c.r, ic = Rect.fromLTRB(r.left + r.width * 0.12, r.top + r.height * 0.15, r.right - r.width * 0.12, r.bottom);
      if (ic.contains(e) && c.s.idx == yk && hedef == null) {
        _sec(c.s.idx);
        return;
      }
    }
    final y = yerde(e);
    if (!yuru && y != null) return; // yerde yürümek çift dokunuşla; göğe tek dokunuş yine o yana döndürür
    if (y != null) {
      // ağacın dibine dokunduysa karşısındaki duruş yerine git (ağaç ekranı kaplamasın, etiketler düzgün dursun)
      for (final a in agaclar) {
        if ((y - Offset(a.x, a.z)).distance < 1.2) {
          _git(onu(a.idx), agac: a.idx);
          return;
        }
      }
      _git(y);
    } else {
      _git(Offset(k.x, k.z), bak: _aci(k.yaw + math.atan((e.dx - widget.W / 2) / F))); // göğe dokununca o yana dön
    }
  }

  // [e] verilirse (basılı tutulan ekran noktası) çapa yerde tam oraya, yoksa bulunulan yerin biraz önüne bırakılır
  Future<void> _capaBirak([Offset? e]) async {
    final s = await capaSor(context);
    if (s == null || s.sil || !mounted) return;
    var x = k.x + math.sin(k.yaw) * 2.2, z = k.z + math.cos(k.yaw) * 2.2;
    final dh = _goz - 1.1; // çapa yerden 1,1 m yukarıda çizilir (_capaWidgetleri ile aynı)
    if (e != null && e.dy > ufuk + 4) {
      final d = math.min(25.0, dh * F / (e.dy - ufuk)), yan = (e.dx - widget.W / 2) * d / F, c = math.cos(k.yaw), sn = math.sin(k.yaw);
      x = k.x + yan * c + d * sn;
      z = k.z - yan * sn + d * c;
    }
    setState(() => capalar = [...capalar, Capa(x, z, capaMetni(s), resim: s.resim, olcek: s.olcek)]);
    CapaDeposu.kaydet(widget.kimlik, capalar);
  }

  Future<void> _capaDuzenle(int i) async {
    final s = await capaSor(context, mevcut: capalar[i]);
    if (s == null || !mounted) return;
    setState(() {
      final l = [...capalar];
      if (s.sil) {
        l.removeAt(i);
      } else {
        l[i] = l[i].yeni(capaMetni(s), s.resim, s.olcek);
      }
      capalar = l;
    });
    CapaDeposu.kaydet(widget.kimlik, capalar);
  }

  // ağacın önündeyken: çapalar ağacın ekran dikdörtgenine oranlı durur (dönünce/yaklaşınca kaymaz), ağaç başına ayrı saklanır
  Widget? _agacCapalari(int i) {
    final r = cizim.where((c) => c.s.idx == i).map((c) => c.r).firstOrNull;
    if (r == null) return null;
    final a = 'c${widget.kimlik}_3d_agac$i';
    return Positioned.fill(child: CapaKatman(key: ValueKey(a), anahtar: a, alan: r));
  }

  List<Widget> _capaWidgetleri() {
    final out = <Widget>[];
    for (var i = 0; i < capalar.length; i++) {
      final cp = capalar[i], c = kamera(cp.x, cp.z), d = c.dy;
      if (d < 0.6 || d > 30) continue;
      final x = widget.W / 2 + c.dx / d * F, y = ufuk + (_goz - 1.1) / d * F;
      if (x < -40 || x > widget.W + 40 || y < widget.pad.top + 60 || y > widget.H - widget.pad.bottom - 20) continue;
      out.add(Positioned(left: x - 60, top: y - 24, width: 120, child: Center(
          child: CapaDugme(
            metin: cp.metin,
            bayt: cp.bayt,
            olcek: cp.olcek,
            onTap: () => _capaDuzenle(i),
            onOlcek: (v) => setState(() => cp.olcek = v),
            onOlcekBitti: () => CapaDeposu.kaydet(widget.kimlik, capalar),
          ))));
    }
    return out;
  }

  List<_Cizim> _sahne() {
    final W = widget.W, f = F, yH = ufuk, out = <_Cizim>[];
    for (final s in agaclar) {
      final c = kamera(s.x, s.z), d = c.dy;
      if (d < _yakin || d > _gorus) continue;
      final h = _agacH / d * f * nesneOlcek.al(widget.kimlik, s.idx), w = h * 0.75, x = W / 2 + c.dx / d * f, y = yH + _goz / d * f;
      if (x + w / 2 < 0 || x - w / 2 > W) continue;
      out.add(_Cizim(s, Rect.fromLTWH(x - w / 2, y - h * 0.99, w, h), d)); // görselde ağacın dibi alttan %1 yukarıda
    }
    out.sort((a, b) => b.d.compareTo(a.d)); // uzaktan yakına
    return out;
  }

  // önünde ve uzanabileceği mesafedeki ağaç
  int get yakinAgac {
    var best = -1;
    var bd = _uzan;
    for (final a in agaclar) {
      final c = kamera(a.x, a.z), l = Offset(k.x - a.x, k.z - a.z).distance;
      if (l < bd && c.dy > 0.5 && (c.dx / c.dy).abs() < 0.7) {
        best = a.idx;
        bd = l;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final W = widget.W, H = widget.H, pad = widget.pad;
    cizim = _sahne();
    final yk = yakinAgac;
    final ayetler = yk >= 0 && hedef == null ? _ayetBaslari(yk, W, H, pad) : const <Widget>[];
    final levhalar = <Widget>[];
    for (var n = 0; ayetler.isEmpty && n < cizim.length; n++) {
      final c = cizim[n], i = c.s.idx;
      if (c.d > 14) continue;
      final top = math.max(pad.top + 66, c.r.top - 34);
      if (top > H - pad.bottom - 200) continue;
      final cx = c.r.center.dx.clamp(88.0, W - 88), nokta = Offset(cx, top + 14);
      // öndeki bir ağacın tacının arkasında kalan levhayı gösterme
      final ortu = cizim.skip(n + 1).any((o) => o.d < c.d - 0.5 && Rect.fromLTRB(o.r.left + o.r.width * 0.15, o.r.top + o.r.height * 0.1, o.r.right - o.r.width * 0.15, o.r.bottom).contains(nokta));
      if (ortu) continue;
      levhalar.add(
        Positioned(
          left: cx - 80,
          top: top,
          width: 160,
          child: Center(
            child: GestureDetector(onTap: () => _sec(i), child: _Levha('${i + 1} · ${widget.ad(i)}', i == yk)),
          ),
        ),
      );
    }
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (g) => _dokun(g.localPosition, yuru: false),
            onDoubleTapDown: (g) => _ciftYer = g.localPosition,
            onDoubleTap: () => _dokun(_ciftYer), // yolda ilerleme: çift dokunuş
            onLongPressStart: yk < 0 ? (g) => _capaBirak(g.localPosition) : null, // basılı tutulan yere çapa (ağaç önündeyken ağaca oranlı çapa katmanı)
            // tek parmak: yana kaydırınca dönülür (dünyayı tutup çevirir gibi); iki parmak: yakınlaş / uzaklaş
            onScaleEnd: (d) {
              if (!_ikiParmak) _odakla();
              _ikiParmak = false;
            },
            onScaleStart: (_) {
              hedef = null;
              _ikiParmak = false;
              _yaw0 = k.yaw;
              _ipucuGoruldu = true;
              zumBas = k.zum;
            },
            onScaleUpdate: (g) => setState(() {
              if (g.pointerCount >= 2) {
                _ikiParmak = true;
                k.zum = (zumBas * g.scale).clamp(0.4, 3.0); // iki parmak yaklaşınca yakınlaşır, birbirine çekince geriye (geniş görüş) açılır
              } else {
                k.yaw = _aci(k.yaw - g.focalPointDelta.dx / F);
              }
            }),
            child: CustomPaint(painter: _Dunya(this)),
          ),
        ),
        ...levhalar,
        ..._capaWidgetleri(),
        ...ayetler,
        if (yk >= 0 && hedef == null) ?_agacCapalari(yk),
        if (yk < 0)
          Positioned(
            left: 12,
            bottom: pad.bottom + 14,
            child: Bas(
              onTap: _capaBirak,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: const Color(0xCC1B2236), shape: BoxShape.circle, border: Border.all(color: R.gold, width: 1.5)),
                child: const Center(child: Text('📌', style: TextStyle(fontSize: 20))),
              ),
            ),
          ),
        if (!hazir) const Center(child: CircularProgressIndicator(color: Colors.white)),
        Positioned(
          right: 12,
          top: pad.top + 66,
          child: IgnorePointer(
            child: CustomPaint(size: const Size(44, 120), painter: _Harita(this, yk)),
          ),
        ),
        if (!_ipucuGoruldu && ayetler.isEmpty)
          Positioned(
            left: 0,
            right: 0,
            top: pad.top + 66,
            child: IgnorePointer(
              child: Center(
                child: Cam(
                  radius: 18,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: Text('Yere çift dokun: yürü · kaydır: bak · iki parmak: yakınlaş', style: ts(Colors.white, 13)),
                ),
              ),
            ),
          ),
        if (yk >= 0)
          Positioned(
            left: 12,
            right: 12,
            bottom: pad.bottom + 14,
            child: Center(
              child: SizedBox(width: math.min(W - 24, 420), child: _girisKarti(yk, ayetler.isNotEmpty)),
            ),
          ),
      ],
    );
  }

  // ağacın önündeyken sayfanın TÜM ayet başları: ilki tepede, sonrakiler sağ-sol sırayla aşağı (ağaç sayfasındaki gibi).
  // Satır yüksekliği ayet sayısına göre küçülür; ikinci ağaç ekranı yok.
  List<Widget> _ayetBaslari(int i, double W, double H, EdgeInsets pad) {
    final page = widget.pages[i];
    final mt = widget.metinler?.call(i);
    if (mt == null ? (page.kind != 'ayat' || page.ayat.isEmpty) : mt.isEmpty) return const [];
    final r = cizim.where((c) => c.s.idx == i).map((c) => c.r).firstOrNull;
    if (r == null) return const [];
    final oz = widget.ozel(i);
    final secili = [
      for (var j = 0; j < (mt?.length ?? page.ayat.length); j++)
        if (mt != null || !oz || page.ayat[j].no == 1) j,
    ];
    final n = secili.length, satir = 1 + n ~/ 2;
    // yerleşim tamamen ağacın ekrandaki boyutuna oranlı: etiketler ağaca basılmış gibi, bakış dönünce
    // ya da yaklaşıp uzaklaşınca ağaçla birlikte kayar ve büyüyüp küçülür
    if (r.height < 160) return const [];
    // ayet başları ağacın görselini örtmesin: tacın biraz üstünden başlar, gövdenin üst yarısında biter (alt kısım ve nesne görünür kalır)
    final ust = r.top - r.height * 0.12, alt = r.top + r.height * 0.62, ara = r.width * 0.01;
    final sh = (alt - ust) / satir, lh = math.min(r.height * 0.1, sh - r.height * 0.012), fd = math.min(lh * 0.9, r.width * 0.11);
    final cx = r.center.dx, lw = r.width * 0.5 - ara;
    // etiketler ve renk daireleri yanlara açılır: bitki/ağaç/nesne ortada net görünür (ekran kenarına taşmadan)
    final kay = math.max(0.0, math.min(r.width * 0.30, math.min(cx - r.width * 0.5 - 6, widget.W - 6 - (cx + r.width * 0.5))));
    final out = <Widget>[];
    for (var m = 0; m < n; m++) {
      final j = secili[m], s = (m + 1) ~/ 2;
      // Kayısı: iki etiket tacın ortasında alt alta; diğerleri ilki tepede, sonra sağ-sol sırayla
      final y = oz ? r.top + r.height * (0.34 + m * 0.15) : ust + s * sh + (sh - lh) / 2;
      final yan = oz || m == 0 ? 0 : (m.isOdd ? 1 : -1); // 0 orta, 1 sağ, -1 sol
      final left = yan == 0 ? cx - lw / 2 : (yan > 0 ? cx + r.width * 0.5 - lw + kay : cx - r.width * 0.5 - kay);
      final renk = oz ? 2 : (mt != null ? mt[j].renk.clamp(0, 4) : page.renkOf(j)); // Kayısı'da sarı
      final meyve = Container(
        width: fd,
        height: fd,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [Color.lerp(fruitCol[renk], Colors.white, 0.28)!, fruitCol[renk]], radius: 0.8), // yalnızca düz renk: ayet rengi (içinde resim yok)
          border: Border.all(color: renk == 0 ? const Color(0xE6EBEBEB) : fruitCol[renk], width: renk == 0 ? 4.5 : 3), // halka içe doğru kalınlaşır (daire boyu sabit, ayete yaklaşmaz)
        ),
      );
      final etiket = Expanded(
        child: mt == null
            ? AyetEtiket(page.ayat[j].start.path, double.infinity, lh, border: fruitCol[renk], radius: 12)
            : Container(
                height: lh,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(color: R.cream, borderRadius: BorderRadius.circular(12), border: Border.all(color: fruitCol[renk], width: 4)),
                child: FittedBox(fit: BoxFit.scaleDown, child: Text(mt[j].metin, maxLines: 1, style: ts(R.ink, 40, FontWeight.w800))),
              ),
      );
      out.add(
        Positioned(
          left: left,
          top: y,
          width: lw,
          height: lh,
          child: Bas(
            onTap: () => widget.onAyet(i, j),
            child: Row(
              children: yan < 0 ? [etiket, SizedBox(width: ara), meyve] : [meyve, SizedBox(width: ara), etiket],
            ),
          ),
        ),
      );
    }
    return out;
  }

  Widget _girisKarti(int i, bool sade) {
    final p = widget.pages[i];
    final st = !sade && p.kind == 'ayat' && p.ayat.isNotEmpty ? p.ayat.first.start : null;
    return Bas(
      onTap: () => widget.onOpen(i),
      child: Cam(
        radius: 22,
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${i + 1} · ${widget.ad(i)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(Colors.white, 14, FontWeight.w700)),
                  if (widget.altYazi != null)
                    Text(widget.altYazi!(i), style: ts(R.sub, 12, FontWeight.w500))
                  else if (sade)
                    Text(widget.ozel(i) ? 'Fâtiha · Bakara · ${widget.birim} sayfasını aç' : '${p.ayat.length} ayet · ${widget.birim} sayfasını aç', style: ts(R.sub, 12, FontWeight.w500))
                  else ...[
                    const SizedBox(height: 4),
                    st != null ? AyetEtiket(st.path, double.infinity, 34, radius: 10) : Text('Fatiha · Bakara', style: ts(R.sub, 12.5)),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 6),
            // resmi küçült / büyüt (yalnız bu nesne; dokununca 1×)
            for (final e in const [(-0.1, Icons.remove_rounded), (0.1, Icons.add_rounded)]) ...[
              Bas(
                onTap: () async {
                  await nesneOlcek.ayarla(widget.kimlik, i, nesneOlcek.al(widget.kimlik, i) + e.$1);
                  if (mounted) setState(() {});
                },
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(color: const Color(0x33FFFFFF), shape: BoxShape.circle, border: Border.all(color: R.glassLine)),
                  child: Icon(e.$2, color: Colors.white, size: 20),
                ),
              ),
              const SizedBox(width: 4),
            ],
            Bas(
              onTap: () async {
                await nesneOlcek.ayarla(widget.kimlik, i, 1.0);
                if (mounted) setState(() {});
              },
              child: SizedBox(width: 38, child: Text('${(nesneOlcek.al(widget.kimlik, i) * 100).round()}%', textAlign: TextAlign.center, style: ts(R.sub, 11.5, FontWeight.w600))),
            ),
            const SizedBox(width: 4),
            if (widget.onIc != null) ...[
              Bas(
                onTap: () => widget.onIc!(i),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  decoration: BoxDecoration(color: R.gold, borderRadius: BorderRadius.circular(16)),
                  child: Text('İçeri gir', style: ts(const Color(0xFF222222), 12.5, FontWeight.w800)),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(color: R.primary, shape: BoxShape.circle),
              child: const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 22),
            ),
          ],
        ),
      ),
    );
  }
}

// ağacın üstündeki ad levhası
class _Levha extends StatelessWidget {
  final String t;
  final bool on;
  const _Levha(this.t, this.on);
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: const Color(0xB30A0F1C),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: on ? R.gold : R.glassLine, width: on ? 1.6 : 1),
    ),
    child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(Colors.white, 12.5, FontWeight.w700)),
  );
}

// ---------------------------------------------------------------- sahne ayarları (konsepte göre gökyüzü, ufuk, zemin tonu, sınır, süsler)
class _Ayar {
  final Color gokUst, gokAlt, uzak, orta, koruA, koruB, sis, zeminTon, cimTon;
  final double bulut, cimOran, golge;
  final bool yildiz, deniz, tarh, kir, dere, cim, piramit;
  final String sinir; // çit yerine alan sınırı: '' | 'kaya' | 'agac' | 'kamis' | 'bugday' | 'cali' | 'hurma' | 'sutun'
  final String siluet; // ufuk yapıları: '' | 'cami' | 'kale' | 'dag' | 'mesa' | 'orman'
  final Color? zemRenk; // zemin dokusunun rengini bu tona çevirir (parlaklık korunur): kum, taş...
  final String doku, pano; // sahneye özel zemin dokusu seti ve ufuk panoraması (assets/doku/<ad>_*); boşsa varsayılan kodla çizim
  final String cit; // 'cit' (beyaz çit) | 'ahsap' (kırsal ahşap çit) | 'tas' (alçak taş duvar) | 'yok'
  const _Ayar({
    this.gokUst = const Color(0xFF5FA6DE),
    this.gokAlt = const Color(0xFFD9ECF4),
    this.uzak = const Color(0xFFAFCBC8),
    this.orta = const Color(0xFF8DB596),
    this.koruA = const Color(0xFF6E9C69),
    this.koruB = const Color(0xFF4A7A45),
    this.sis = const Color(0xFFB0D0B6),
    this.zeminTon = const Color(0x00000000),
    this.cimTon = const Color(0xFF3F7A2C),
    this.cimOran = 0,
    this.bulut = 1,
    this.golge = 1,
    this.yildiz = false,
    this.deniz = false,
    this.tarh = true,
    this.kir = false,
    this.dere = false,
    this.cim = true,
    this.piramit = false,
    this.siluet = '',
    this.sinir = '',
    this.zemRenk,
    this.cit = 'cit',
    this.doku = '',
    this.pano = '',
  });
}

const _ayarlar = <String, _Ayar>{
  // 1. cüz: meyve bahçesi — otlak ile aynı Gemini panorama/zemin/taş duvar/orman seti
  'bahce': _Ayar(tarh: false, cit: 'tas', doku: 'otlak', pano: 'otlak'),
  'kus': _Ayar(cit: 'tas', dere: true, tarh: false, doku: 'kus', pano: 'kus'),
  'cayir': _Ayar(doku: 'cayir', pano: 'cayir', cit: 'tas', tarh: false),
  // 6. cüz: kıssalardaki hayvanlar — gür orman
  'orman': _Ayar(doku: 'orman', pano: 'orman', cit: 'tas', tarh: false),
  // 7. cüz: gök cisimleri — gece göğü, sabit yıldızlar ve hilal
  'gok': _Ayar(doku: 'uzay', pano: 'uzay', cit: 'yok', tarh: false),
  // 8. cüz: sürü hayvanları — sabah otlağı
  'otlak': _Ayar(gokUst: Color(0xFF6FB1E6), gokAlt: Color(0xFFFCE9C0), uzak: Color(0xFFC9C79F), orta: Color(0xFFA9B97C), koruA: Color(0xFF86A55C), koruB: Color(0xFF5F8A42), sis: Color(0xFFD6D6AA), zeminTon: Color(0xFFFFF0C8), tarh: false, cit: 'tas', doku: 'otlak', pano: 'otlak'),
  // 9. ve 12. cüz: mekânlar, Yûsuf — çöl ve kayalık vadi
  'col': _Ayar(gokUst: Color(0xFF7AB6E6), gokAlt: Color(0xFFF6E2BE), uzak: Color(0xFFD8B98F), orta: Color(0xFFC49A6B), koruA: Color(0xFFB07E52), koruB: Color(0xFF93663F), sis: Color(0xFFE8C896), zeminTon: Color(0xFFE8C99A), cimTon: Color(0xFFC9A56A), cimOran: 0.75, bulut: 0.5, tarh: false, cit: 'yok', siluet: 'mesa', zemRenk: Color(0xFFD9B070), sinir: 'kaya'),
  // 10. cüz: atlar — altın başaklı ova
  'ova': _Ayar(doku: 'ova', pano: 'ova', cit: 'tas', tarh: false),
  // 11. cüz: deniz canlıları — kumsal ve açık deniz
  'sahil': _Ayar(gokUst: Color(0xFF4FA8E8), gokAlt: Color(0xFFDFF1F7), uzak: Color(0xFF5AB0D0), orta: Color(0xFF2F8FB8), sis: Color(0xFFBEE1EB), zeminTon: Color(0xFFF3E6C0), cimTon: Color(0xFFE9D6A4), cimOran: 0.9, deniz: true, tarh: false, cit: 'yok', zemRenk: Color(0xFFF0DEA6), sinir: 'kaya'),
  // 13. cüz: su ve hava olayları — bulutlu vadi, dereler
  'vadi': _Ayar(doku: 'vadi', pano: 'vadi', cit: 'tas', tarh: false),
  // 14. cüz: Nahl'in nimetleri — bal rengi sabah çayırı
  'nahl': _Ayar(doku: 'nahl', pano: 'nahl', cit: 'tas', tarh: false),
  // 15. cüz: Kehf ve İsrâ — dağ eteği, şafak
  'dag': _Ayar(doku: 'dag', pano: 'dag', cit: 'tas', tarh: false),
  'buzul': _Ayar(doku: 'buzul', pano: 'buzul', cit: 'tas', tarh: false),
  // 12. cüz: Yûsuf'un Mısır'ı — piramitler, dikilitaş, hurma ve kum tepeleri (hepsi sabit)
  'misir': _Ayar(gokUst: Color(0xFF6FB0E4), gokAlt: Color(0xFFFBE6BC), uzak: Color(0xFFE2C79A), orta: Color(0xFFD2AA72), koruA: Color(0xFFC79B62), koruB: Color(0xFFAE814B), sis: Color(0xFFEBD0A0), zeminTon: Color(0xFFEBCF9C), cimTon: Color(0xFFD2AE70), cimOran: 0.75, bulut: 0.3, tarh: false, piramit: true, cit: 'yok', zemRenk: Color(0xFFD9B070), sinir: 'hurma'),
  // 16–30. cüzler: avlu (cami/medeniyet), kale (sur ve kuleler), cennet (bahçe, sular)
  'avlu': _Ayar(doku: 'avlu', pano: 'avlu', cit: 'tas', tarh: false),
  'kale': _Ayar(doku: 'kale', pano: 'kale', cit: 'tas', tarh: false),
  'cennet': _Ayar(doku: 'cennet', pano: 'cennet', cit: 'tas', tarh: false),
};

_Ayar _ayarOf(String sahne) => _ayarlar[sahne] ?? const _Ayar();

// ---------------------------------------------------------------- sahne çizimi
// üçgen yığını: çim yaprakları, çit tahtaları tek çağrıda çizilir
class _Ucgen {
  final pos = <double>[];
  final col = <int>[];
  void ekle(Offset a, Offset b, Offset c, Color ca, Color cb, Color cc) {
    pos.addAll([a.dx, a.dy, b.dx, b.dy, c.dx, c.dy]);
    col.addAll([ca.toARGB32(), cb.toARGB32(), cc.toARGB32()]);
  }

  void dortgen(Offset a, Offset b, Offset c, Offset d, Color alt, Color ust) {
    ekle(a, b, c, alt, alt, ust);
    ekle(a, c, d, alt, ust, ust);
  }

  void ciz(Canvas cv) {
    if (pos.isEmpty) return;
    cv.drawVertices(ui.Vertices.raw(VertexMode.triangles, Float32List.fromList(pos), colors: Int32List.fromList(col)), BlendMode.dst, Paint());
  }
}

class _Dunya extends CustomPainter {
  final _Bahce3BState s;
  _Dunya(this.s);

  @override
  void paint(Canvas c, Size size) {
    final W = size.width, H = size.height, yH = s.ufuk, f = s.F, k = s.k, olc = H / 800;
    final p = Paint();
    Offset ekran(Offset o, [double y = 0]) => Offset(W / 2 + o.dx / o.dy * f, yH + (_goz - y) / o.dy * f);

    // yerdeki çokgeni kameranın önünden keserek ekrana düşür
    Path? zemin(List<Offset> dunya, [double y = 0]) {
      final cs = [for (final q in dunya) s.kamera(q.dx, q.dy)];
      final out = <Offset>[];
      for (var i = 0; i < cs.length; i++) {
        final a = cs[i], b = cs[(i + 1) % cs.length], ai = a.dy >= _yakin, bi = b.dy >= _yakin;
        if (ai) out.add(a);
        if (ai != bi) {
          final t = (_yakin - a.dy) / (b.dy - a.dy);
          out.add(Offset(a.dx + (b.dx - a.dx) * t, _yakin));
        }
      }
      if (out.length < 3) return null;
      return Path()..addPolygon([for (final o in out) ekran(o, y)], true);
    }

    void zeminCiz(List<Offset> dunya, Paint boya, [double y = 0]) {
      final z = zemin(dunya, y);
      if (z != null) c.drawPath(z, boya);
    }

    final z0 = _citZ0, z1 = s.citZ1;

    final magara = s.widget.sahne == 'magara', ay = _ayarOf(s.widget.sahne);
    if (magara) {
      // ---- maden mağarası: tavan, kaya duvarlar, çakıllı zemin, raylar, ahşap destekler ve fenerler (sabit ışık)
      const tavan = 5.6, koyu = Color(0xFF0B0806);
      Color sis(Color col, double d) => Color.lerp(col, koyu, ((d - 4) / 26).clamp(0.0, 0.9))!;
      c.drawRect(Offset.zero & size, p..color = koyu);
      final tum = [Offset(-_citX, z0), Offset(_citX, z0), Offset(_citX, z1), Offset(-_citX, z1)];
      zeminCiz(tum, Paint()..shader = ui.Gradient.linear(Offset(0, yH), Offset.zero, const [koyu, Color(0xFF3B2E25)]), tavan);
      zeminCiz(tum, Paint()..shader = ui.Gradient.linear(Offset(0, yH), Offset(0, H), const [koyu, Color(0xFF5A4636)]));

      // kaya duvarlar: 1,2 m'lik dilimler, üç kat taş; her taşın tonu farklı, uzakta karanlığa karışır
      final duvar = _Ucgen();
      void duvarCiz(Offset a, Offset b, double golge) {
        final l = (b - a).distance, yon = (b - a) / l;
        const adim = 1.2, kat = [0.0, 1.5, 3.4, tavan];
        for (var t = 0.0; t < l - 0.01; t += adim) {
          final p0 = a + yon * t, p1 = a + yon * math.min(t + adim, l);
          var q0 = s.kamera(p0.dx, p0.dy), q1 = s.kamera(p1.dx, p1.dy);
          if (q0.dy < _yakin && q1.dy < _yakin) continue;
          if (q0.dy < _yakin) q0 = Offset(q0.dx + (q1.dx - q0.dx) * (_yakin - q0.dy) / (q1.dy - q0.dy), _yakin);
          if (q1.dy < _yakin) q1 = Offset(q1.dx + (q0.dx - q1.dx) * (_yakin - q1.dy) / (q0.dy - q1.dy), _yakin);
          if (math.min(q0.dy, q1.dy) > _gorus) continue;
          final e0 = ekran(q0).dx, e1 = ekran(q1).dx;
          if (math.max(e0, e1) < 0 || math.min(e0, e1) > W) continue;
          final d = (q0.dy + q1.dy) / 2, ti = ((p0.dx + p0.dy) * 10).round();
          for (var r = 0; r < 3; r++) {
            final ton = Color.lerp(const Color(0xFF3A2F27), const Color(0xFF6E5C4B), _h(ti, r, 51))!;
            duvar.dortgen(
              ekran(q0, kat[r]),
              ekran(q1, kat[r]),
              ekran(q1, kat[r + 1]),
              ekran(q0, kat[r + 1]),
              sis(Color.lerp(ton, Colors.black, golge + 0.15)!, d),
              sis(Color.lerp(ton, Colors.black, golge)!, d),
            );
          }
        }
      }

      duvarCiz(Offset(-_citX, z0), Offset(_citX, z0), 0.25);
      duvarCiz(Offset(_citX, z0), Offset(_citX, z1), 0.1);
      duvarCiz(Offset(_citX, z1), Offset(-_citX, z1), 0.25);
      duvarCiz(Offset(-_citX, z1), Offset(-_citX, z0), 0.1);
      duvar.ciz(c);

      // çakıllar: yerde yatan küçük üçgen taşlar
      final cakil = _Ucgen();
      void cakillar(double hucre, double r1, int tohum) {
        final i0 = ((k.x - r1) / hucre).floor(), i1 = ((k.x + r1) / hucre).ceil(), j0 = ((k.z - r1) / hucre).floor(), j1 = ((k.z + r1) / hucre).ceil();
        for (var i = i0; i <= i1; i++) {
          for (var j = j0; j <= j1; j++) {
            final x = (i + _h(i, j, tohum)) * hucre, z = (j + _h(i, j, tohum + 1)) * hucre;
            if (x.abs() > _citX - 0.1 || z < z0 || z > z1) continue;
            final o = s.kamera(x, z);
            if (o.dy < 0.9 || o.dy > r1) continue;
            final e = ekran(o);
            if (e.dx < -20 || e.dx > W + 20 || e.dy > H + 20) continue;
            final rr = hucre * (0.1 + 0.16 * _h(i, j, tohum + 2)), a0 = _h(i, j, tohum + 3) * 6.28;
            final ks = [for (var m = 0; m < 3; m++) ekran(s.kamera(x + math.cos(a0 + m * 2.1) * rr, z + math.sin(a0 + m * 2.1) * rr), 0.01)];
            final ton = sis(Color.lerp(const Color(0xFF3E342B), const Color(0xFF7A6A58), _h(i, j, tohum + 4))!, o.dy);
            cakil.ekle(ks[0], ks[1], ks[2], ton, ton, Color.lerp(ton, Colors.white, 0.12)!);
          }
        }
      }

      cakillar(0.2, 8, 61);
      cakillar(0.45, 20, 71);
      cakil.ciz(c);

      // raylar ve traversler
      for (var z = z0 + 0.4; z < z1 - 0.4; z += 0.75) {
        if ((z - k.z).abs() > _gorus) continue;
        zeminCiz([Offset(-0.85, z), Offset(0.85, z), Offset(0.85, z + 0.22), Offset(-0.85, z + 0.22)], p..color = sis(const Color(0xFF5A3B22), s.kamera(0, z).dy.abs()), 0.05);
      }
      for (final x in const [-0.5, 0.5]) {
        for (var z = z0 + 0.4; z < z1 - 0.4; z += 1.5) {
          if ((z - k.z).abs() > _gorus) continue;
          zeminCiz([Offset(x - 0.035, z), Offset(x + 0.035, z), Offset(x + 0.035, z + 1.5), Offset(x - 0.035, z + 1.5)], p..color = sis(const Color(0xFFB9C0C6), s.kamera(x, z).dy.abs()), 0.12);
        }
      }

      // ahşap destek çerçeveleri ve fenerler (yanıp sönmez)
      for (var z = z0 + 3.0; z < z1 - 1; z += 6.0) {
        final o = s.kamera(0, z);
        if (o.dy > _gorus) continue;
        Path? yuz(double xa, double xb, double ya, double yb) {
          final a = s.kamera(xa, z), b = s.kamera(xb, z);
          if (a.dy < _yakin || b.dy < _yakin) return null;
          return Path()..addPolygon([ekran(a, ya), ekran(b, ya), ekran(b, yb), ekran(a, yb)], true);
        }

        final tahta = sis(const Color(0xFF7A5230), o.dy.abs());
        for (final sg in const [-1.0, 1.0]) {
          final dikme = yuz(sg * (_citX - 0.5), sg * (_citX - 0.18), 0, 4.95);
          if (dikme != null) c.drawPath(dikme, p..color = tahta);
          final f0 = s.kamera(sg * (_citX - 0.65), z - 0.15);
          if (f0.dy > _yakin) {
            final e = ekran(f0, 2.7), r = 1.6 / f0.dy * f;
            c.drawCircle(e, r, Paint()..shader = ui.Gradient.radial(e, r, [const Color(0x66FFC266), const Color(0x00FFC266)]));
            final lr = Rect.fromCenter(center: e, width: 0.16 / f0.dy * f, height: 0.24 / f0.dy * f);
            c.drawRRect(RRect.fromRectAndRadius(lr, Radius.circular(lr.width * 0.2)), p..color = const Color(0xFF2B1D12));
            c.drawRect(lr.deflate(lr.width * 0.18), p..color = const Color(0xFFFFE7A8));
          }
        }
        final kiris = yuz(-_citX, _citX, 4.85, 5.3);
        if (kiris != null) c.drawPath(kiris, p..color = Color.lerp(tahta, Colors.black, 0.15)!);
      }
    } else {
      // gökyüzü, uzak tepeler ve çitin ötesindeki koru (sonsuz uzakta: yalnızca bakış yönüyle kayar)
      final panoIm = (ay.pano.isEmpty) ? null : _Pano.resimler[ay.pano];
      if (panoIm != null) {
        _Pano.ciz(c, panoIm, W, yH, f, k.yaw, _Zemin.setler[ay.doku]?.ufuk ?? 0.8234);
      } else {
      c.drawRect(Rect.fromLTRB(0, 0, W, yH + 1), Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, yH), [ay.gokUst, ay.gokAlt]));
      // yumuşak bulutlar: gökte sabit yönlerde; yalnızca bakış yönüyle kayar (kendi başına hareket etmez)
      void bulut(double az, double el, double gen, double al) {
        final da = _aci(az - k.yaw);
        if (da.abs() > 1.35) return;
        final cx = W / 2 + f * math.tan(da), cy = yH - f * math.tan(el), w = gen * olc * k.zum;
        for (final o in const [Offset(0, 0), Offset(0.34, 0.05), Offset(-0.36, 0.06), Offset(0.12, -0.1), Offset(-0.14, -0.07)]) {
          final r = Rect.fromCenter(center: Offset(cx + o.dx * w, cy + o.dy * w * 0.5), width: w * (0.9 - o.dy), height: w * 0.34);
          c.drawOval(r, Paint()..shader = ui.Gradient.radial(r.center, r.width / 2, [Color.fromRGBO(255, 255, 255, math.min(1.0, al * ay.bulut)), const Color(0x00FFFFFF)], const [0.0, 1.0], TileMode.clamp, _elips(r.center, r.height / r.width), null));
        }
      }

      if (ay.bulut > 0) for (final b in const [(0.35, 0.34, 230.0, 0.62), (-0.7, 0.45, 280.0, 0.55), (1.0, 0.27, 190.0, 0.5), (-1.15, 0.31, 210.0, 0.5), (0.0, 0.52, 250.0, 0.42), (2.4, 0.3, 240.0, 0.5), (-2.3, 0.4, 260.0, 0.5), (3.0, 0.25, 200.0, 0.45)]) {
        bulut(b.$1, b.$2, b.$3, b.$4);
      }
      if (ay.yildiz) {
        // sabit yıldızlar ve hilal: gökte sabit yönlerde, yalnızca bakış yönüyle kayar (kıpırdamaz, parlayıp sönmez)
        for (var i = 0; i < 190; i++) {
          final az = (_h(i, 1, 301) * 2 - 1) * math.pi, el = 0.02 + _h(i, 2, 302) * 1.15, da = _aci(az - k.yaw);
          if (da.abs() > 1.35) continue;
          final cx = W / 2 + f * math.tan(da), cy = yH - f * math.tan(el);
          if (cy < 0 || cy > yH) continue;
          final r = (0.5 + 1.4 * _h(i, 3, 303)) * olc;
          c.drawCircle(Offset(cx, cy), r, Paint()..color = Color.fromRGBO(255, 252, 240, 0.4 + 0.55 * _h(i, 4, 304)));
        }
        final dm = _aci(0.55 - k.yaw);
        if (dm.abs() < 1.35) {
          final mc = Offset(W / 2 + f * math.tan(dm), yH - f * math.tan(0.62)), mr = 30 * olc * k.zum;
          c.drawCircle(mc, mr * 3.2, Paint()..shader = ui.Gradient.radial(mc, mr * 3.2, const [Color(0x40FFF6D0), Color(0x00FFF6D0)]));
          c.drawCircle(mc, mr, Paint()..color = const Color(0xFFF8F2D6));
          final sk = Color.lerp(ay.gokUst, ay.gokAlt, (mc.dy / yH).clamp(0.0, 1.0))!;
          c.drawCircle(mc.translate(mr * 0.42, -mr * 0.12), mr * 0.94, Paint()..color = sk);
        }
      }
      void ufukCiz(double Function(double t) yuk, Color col) {
        final path = Path()..moveTo(0, yH + 1);
        for (double x = 0; x <= W + 3; x += 3) {
          path.lineTo(x, yH - yuk(k.yaw + math.atan((x - W / 2) / f)) * olc);
        }
        path
          ..lineTo(W, yH + 1)
          ..close();
        c.drawPath(path, p..color = col);
      }

      if (ay.deniz) {
        ufukCiz((t) => 9, ay.uzak);
        ufukCiz((t) => 3.5, ay.orta);
      } else {
        ufukCiz((t) => 34 + 16 * math.sin(3 * t) + 9 * math.sin(7 * t + 1) + 4 * math.sin(13 * t + 2), ay.uzak);
        // konsepte göre ufuk yapıları (hepsi gökte sabit yönlerde; yalnızca bakış yönüyle kayar)
        if (ay.siluet == 'dag') {
          ufukCiz((t) => 40 + 85 * (1 - math.sin(2.1 * t + 0.5).abs()) * (0.65 + 0.35 * math.sin(5 * t + 1)), ay.uzak);
          ufukCiz((t) => 22 + 48 * (1 - math.sin(3.3 * t + 2).abs()) * (0.6 + 0.4 * math.sin(7 * t)), ay.orta);
        } else if (ay.siluet == 'mesa') {
          ufukCiz((t) => 26 + 58 * math.min(1.0, math.max(0.0, 6 * (math.sin(2.2 * t + 1) - 0.55))), Color.lerp(ay.uzak, const Color(0xFFB07048), 0.5)!);
          ufukCiz((t) => 20 + 36 * math.min(1.0, math.max(0.0, 6 * (math.sin(3.4 * t + 4) - 0.6))), Color.lerp(ay.orta, const Color(0xFFA0623C), 0.4)!);
        } else if (ay.siluet == 'kale') {
          ufukCiz((t) => 44, Color.lerp(ay.uzak, const Color(0xFF6F6454), 0.35)!);
          for (var i = 0; i < 9; i++) {
            final az = (i / 9) * 2 * math.pi - math.pi + 0.2, da = _aci(az - k.yaw);
            if (da.abs() > 1.4) continue;
            final cx = W / 2 + f * math.tan(da), hw = f * 0.028, taban = yH - 40 * olc, tepe = taban - f * (0.11 + 0.05 * _h(i, 1, 421));
            final govde = Color.lerp(ay.uzak, const Color(0xFF6F6454), 0.5)!;
            c.drawRect(Rect.fromLTRB(cx - hw, tepe, cx + hw, taban + 8 * olc), Paint()..color = govde);
            for (var j = 0; j < 3; j++) {
              c.drawRect(Rect.fromLTWH(cx - hw + j * hw * 0.78, tepe - hw * 0.45, hw * 0.44, hw * 0.45), Paint()..color = govde);
            }
          }
        } else if (ay.siluet == 'cami') {
          for (var i = 0; i < 8; i++) {
            final az = (i / 8) * 2 * math.pi - math.pi + 0.3 * _h(i, 2, 422), da = _aci(az - k.yaw);
            if (da.abs() > 1.4) continue;
            final cx = W / 2 + f * math.tan(da), hw = f * (0.05 + 0.03 * _h(i, 3, 423)), taban = yH - 6 * olc;
            final govde = const Color(0xFFD9C8A2), kubbe = const Color(0xFFB9A57F);
            c.drawRect(Rect.fromLTRB(cx - hw, taban - hw * 0.9, cx + hw, taban + 4 * olc), Paint()..color = govde);
            c.drawArc(Rect.fromCenter(center: Offset(cx, taban - hw * 0.9), width: hw * 1.7, height: hw * 1.7), math.pi, math.pi, true, Paint()..color = kubbe);
            final mx = cx + hw * 1.25, mh = hw * 3.0, mw = hw * 0.16;
            c.drawRect(Rect.fromLTRB(mx - mw, taban - mh, mx + mw, taban + 4 * olc), Paint()..color = govde);
            c.drawPath(Path()..moveTo(mx - mw * 1.6, taban - mh)..lineTo(mx, taban - mh - hw * 0.7)..lineTo(mx + mw * 1.6, taban - mh)..close(), Paint()..color = kubbe);
          }
        }
        if (ay.piramit) {
          // uzakta sabit piramitler ve dikilitaş: gökte sabit yönlerde, yalnızca bakış yönüyle kayar
          void piramit(double az, double yarim, Color aydin, Color golge) {
            final da = _aci(az - k.yaw);
            if (da.abs() > 1.4) return;
            final cx = W / 2 + f * math.tan(da), hw = f * math.tan(yarim), taban = yH - 8 * olc, tepe = taban - hw * 0.95;
            c.drawPath(Path()..moveTo(cx - hw, taban)..lineTo(cx, tepe)..lineTo(cx, taban)..close(), Paint()..color = aydin);
            c.drawPath(Path()..moveTo(cx, tepe)..lineTo(cx + hw, taban)..lineTo(cx, taban)..close(), Paint()..color = golge);
          }

          const aydin = Color(0xFFF2D49A), golge = Color(0xFFBB8F5C);
          for (final q in const [(0.45, 0.27), (1.0, 0.17), (0.1, 0.12), (-1.7, 0.22), (2.45, 0.25), (-2.75, 0.15), (1.9, 0.1)]) {
            piramit(q.$1, q.$2, aydin, golge);
          }
          final dd = _aci(-0.85 - k.yaw);
          if (dd.abs() < 1.4) {
            // dikilitaş
            final cx = W / 2 + f * math.tan(dd), hw = f * 0.012, taban = yH - 8 * olc, tepe = taban - f * 0.22;
            c.drawPath(Path()..moveTo(cx - hw, taban)..lineTo(cx - hw * 0.7, tepe + hw * 2.2)..lineTo(cx, tepe)..lineTo(cx + hw * 0.7, tepe + hw * 2.2)..lineTo(cx + hw, taban)..close(), Paint()..color = const Color(0xFFD8B27A));
          }
        }
        ufukCiz((t) => 20 + 10 * math.sin(2 * t + 2) + 6 * math.sin(9 * t), ay.orta);
      }
      double koru(double t, int a, int b, double ph) {
        final u = math.sin(a * t + ph), v = math.sin(b * t + 2 * ph);
        return 18 + 14 * u * u + 9 * v * v;
      }

      // çitin ötesi: iki kat sık koru (uzaktaki açık, yakındaki koyu)
      if (!ay.deniz && ay.piramit) {
        // çitin ötesi: alçak kum tepeleri ve sabit hurma ağaçları
        ufukCiz((t) => 12 + 7 * math.sin(4 * t + 0.5) + 4 * math.sin(11 * t), ay.koruA);
        for (var i = 0; i < 26; i++) {
          final az = (i / 26) * 2 * math.pi - math.pi + 0.07 * math.sin(i * 7.0), da = _aci(az - k.yaw);
          if (da.abs() > 1.4) continue;
          final cx = W / 2 + f * math.tan(da), boy = (46 + 22 * _h(i, 1, 411)) * olc, taban = yH - 3 * olc, tepe = taban - boy;
          final yaprak = Paint()..color = const Color(0xFF4E6B33)..style = PaintingStyle.stroke..strokeWidth = 2.2 * olc..strokeCap = StrokeCap.round;
          c.drawLine(Offset(cx, taban), Offset(cx + 2 * olc, tepe), Paint()..color = const Color(0xFF6B4A2B)..strokeWidth = 3 * olc);
          for (var j = 0; j < 7; j++) {
            final an = -math.pi + (j + 0.5) * math.pi / 7, ux = math.cos(an), uy = math.sin(an);
            final uc = Offset(cx + 2 * olc, tepe);
            c.drawPath(Path()..moveTo(uc.dx, uc.dy)..quadraticBezierTo(uc.dx + ux * 14 * olc, uc.dy + uy * 16 * olc - 4 * olc, uc.dx + ux * 24 * olc, uc.dy + uy * 10 * olc + 12 * olc), yaprak);
          }
        }
        ufukCiz((t) => 6 + 4 * math.sin(6 * t + 1.3), ay.koruB);
      } else if (!ay.deniz && ay.siluet == 'orman') {
        // sık çam sıraları (uzaktaki açık, yakındaki koyu)
        double cam(double t, double sik, double ph) {
          final fr = (t * sik / (2 * math.pi) + ph) % 1.0;
          return 1 - (2 * fr - 1).abs();
        }

        ufukCiz((t) => 22 + 34 * cam(t, 61, 0.2) + 10 * math.sin(3 * t), ay.koruA);
        ufukCiz((t) => 12 + 30 * cam(t, 83, 0.6) + 6 * math.sin(5 * t + 1), ay.koruB);
      } else if (!ay.deniz) {
        ufukCiz((t) => koru(t, 37, 61, 0.5) + 14, ay.koruA);
        ufukCiz((t) => koru(t, 53, 89, 1.3), ay.koruB);
      }
      }

      if (_Zemin.hazir) {
        final zs = _Zemin.setler[ay.doku];
        final otlak = zs != null && ay.pano.isNotEmpty;
        // gerçek doku: çim + taş yol + toprak tarh, perspektif doğru (gölgelendirici)
        final sh = _Zemin.prog!.fragmentShader()
          ..setFloat(0, W)
          ..setFloat(1, H)
          ..setFloat(2, yH)
          ..setFloat(3, f)
          ..setFloat(4, _goz)
          ..setFloat(5, math.cos(k.yaw))
          ..setFloat(6, math.sin(k.yaw))
          ..setFloat(7, k.x)
          ..setFloat(8, k.z)
          ..setFloat(9, _citX)
          ..setFloat(10, z0)
          ..setFloat(11, z1)
          ..setFloat(12, _yolW)
          ..setFloat(13, zs != null ? zs.sayi('cimOrt', 0) : 0.2170)
          ..setFloat(14, zs != null ? zs.sayi('cimOrt', 1) : 0.4078)
          ..setFloat(15, zs != null ? zs.sayi('cimOrt', 2) : 0.1253)
          ..setFloat(16, zs != null ? zs.sayi('yolOrt', 0) : 0.5974)
          ..setFloat(17, zs != null ? zs.sayi('yolOrt', 1) : 0.5554)
          ..setFloat(18, zs != null ? zs.sayi('yolOrt', 2) : 0.4720)
          ..setFloat(19, zs != null ? zs.sayi('sis', 0) : 0.60)
          ..setFloat(20, zs != null ? zs.sayi('sis', 1) : 0.78)
          ..setFloat(21, zs != null ? zs.sayi('sis', 2) : 0.50)
          ..setFloat(22, otlak ? zs.sisMax : 0.9)
          ..setFloat(23, otlak ? zs.kivrim : 0.0)
          ..setFloat(24, zs != null ? 1.0 : 1.12)
          ..setFloat(25, zs != null ? 1.0 : 1.1)
          ..setFloat(26, zs != null ? 0.96 : 0.82)
          ..setFloat(27, zs != null ? 0.0 : 1.0)
          ..setFloat(28, (ay.doku == 'uzay' || ay.doku == 'buzul' || ay.doku == 'avlu' || ay.doku == 'kale') ? 0.0 : 1.0)
          ..setImageSampler(0, zs?.gI ?? _Zemin.gI!)
          ..setImageSampler(1, zs?.gK ?? _Zemin.gK!)
          ..setImageSampler(2, zs?.pI ?? _Zemin.pI!)
          ..setImageSampler(3, zs?.pK ?? _Zemin.pK!);
        c.drawRect(Rect.fromLTRB(0, yH, W, H), Paint()..shader = sh);
      } else {
      // çitin dışındaki çayır
      c.drawRect(Rect.fromLTRB(0, yH, W, H), Paint()..shader = ui.Gradient.linear(Offset(0, yH), Offset(0, H), const [Color(0xFF8FB46A), Color(0xFF6E9A4C)]));

      // bahçe çimi (biçilmiş): uzakta açık, yakında koyu; yol boyunca açık-koyu şeritler
      zeminCiz([
        Offset(-_citX, z0),
        Offset(_citX, z0),
        Offset(_citX, z1),
        Offset(-_citX, z1),
      ], Paint()..shader = ui.Gradient.linear(Offset(0, yH), Offset(0, H), const [Color(0xFF8DBE62), Color(0xFF3E7B2E)]));
      for (var i = 0; i < 5; i++) {
        final x0 = _yolW + i * 1.15, x1 = x0 + 1.15;
        final col = i % 2 == 0 ? const Color(0x1AFFFFE0) : const Color(0x14000000);
        for (final sg in const [-1.0, 1.0]) {
          zeminCiz([Offset(sg * x0, z0), Offset(sg * x1, z0), Offset(sg * x1, z1), Offset(sg * x0, z1)], p..color = col);
        }
      }
      // çitin dibindeki çiçek tarhları
      for (final sg in const [-1.0, 1.0]) {
        zeminCiz([
          Offset(sg * (_citX - 1.0), z0 + 1),
          Offset(sg * (_citX - 0.15), z0 + 1),
          Offset(sg * (_citX - 0.15), z1 - 1),
          Offset(sg * (_citX - 1.0), z1 - 1),
        ], p..color = const Color(0xFF6B4A33));
      }

      // taş döşeli yol
      for (var z = z0; z < z1; z += 1.2) {
        if ((z - k.z).abs() > _gorus) continue;
        final koyu = ((z - z0) / 1.2).round() % 2 == 0;
        zeminCiz([Offset(-_yolW, z), Offset(_yolW, z), Offset(_yolW, z + 1.14), Offset(-_yolW, z + 1.14)], p..color = koyu ? const Color(0xFFD5BE90) : const Color(0xFFDFCAA0));
      }
      }

      if (ay.zemRenk != null) {
        // çim dokusu kum/taşa döner: önce renk (doku ayrıntısı korunur), sonra aynı tonla açılır (koyu yeşilin çamurlaşmaması için)
        c.drawRect(Rect.fromLTRB(0, yH, W, H), Paint()..color = ay.zemRenk!..blendMode = BlendMode.color);
        c.drawRect(Rect.fromLTRB(0, yH, W, H), Paint()..color = ay.zemRenk!.withValues(alpha: 0.42));
      }
      if (ay.zeminTon.a > 0 && ay.zemRenk == null) c.drawRect(Rect.fromLTRB(0, yH, W, H), Paint()..color = ay.zeminTon..blendMode = BlendMode.multiply); // konsepte göre zemin rengi

      if (ay.dere) {
        // 3. cüz: duvarın önünde iki yanda sabit dere (taş kenarlı); su hareket etmez
        for (final sg in const [-1.0, 1.0]) {
          Offset q(double x, double z) => Offset(sg * x, z);
          zeminCiz([q(_citX - 2.35, z0), q(_citX - 1.05, z0), q(_citX - 1.05, z1), q(_citX - 2.35, z1)], Paint()..color = const Color(0xFF8C8372), 0.01);
          zeminCiz([q(_citX - 2.2, z0), q(_citX - 1.2, z0), q(_citX - 1.2, z1), q(_citX - 2.2, z1)], Paint()..shader = ui.Gradient.linear(Offset(0, yH), Offset(0, H), const [Color(0xFFBFE3EE), Color(0xFF2F7FA6)]), 0.02);
          for (final dx in const [1.9, 1.6, 1.35]) {
            zeminCiz([q(_citX - dx, z0), q(_citX - dx + 0.04, z0), q(_citX - dx + 0.04, z1), q(_citX - dx, z1)], p..color = const Color(0x33FFFFFF), 0.03);
          }
          for (var z = z0 + 0.3; z < z1; z += 0.9) {
            if ((z - k.z).abs() > _gorus) continue;
            final j = _h(z.round(), sg.toInt(), 77);
            zeminCiz([q(_citX - 2.35, z), q(_citX - 2.2, z), q(_citX - 2.2, z + 0.5 + j * 0.3), q(_citX - 2.35, z + 0.5 + j * 0.3)], p..color = Color.lerp(const Color(0xFF9B9282), const Color(0xFFC2B8A4), j)!, 0.04);
            zeminCiz([q(_citX - 1.2, z + 0.4), q(_citX - 1.05, z + 0.4), q(_citX - 1.05, z + 0.9 + j * 0.2), q(_citX - 1.2, z + 0.9 + j * 0.2)], p..color = Color.lerp(const Color(0xFF9B9282), const Color(0xFFC2B8A4), 1 - j)!, 0.04);
          }
        }
      }

      // çim yaprakları: yakında sık ve uzun, uzaklaştıkça seyrek; ufka doğru kaybolur
      final ot = _Ucgen();
      void cimler(double hucre, double r0, double r1, int tohum) {
        if (ay.doku == 'uzay' || ay.doku == 'buzul' || ay.doku == 'avlu' || ay.doku == 'kale') return; // uzayda/buzulda çim yaprağı yok
        final i0 = ((k.x - r1) / hucre).floor(), i1 = ((k.x + r1) / hucre).ceil(), j0 = ((k.z - r1) / hucre).floor(), j1 = ((k.z + r1) / hucre).ceil();
        for (var i = i0; i <= i1; i++) {
          for (var j = j0; j <= j1; j++) {
            final x = (i + _h(i, j, tohum)) * hucre, z = (j + _h(i, j, tohum + 1)) * hucre;
            if (x.abs() < _yolW + 0.05 || x.abs() > _citX - 1.05 || z < z0 || z > z1) continue;
            if (ay.dere && x.abs() > _citX - 2.5) continue;
            final o = s.kamera(x, z);
            if (o.dy < math.max(r0, 0.9) || o.dy > r1) continue;
            final e = ekran(o);
            if (e.dx < -20 || e.dx > W + 20 || e.dy > H + 30) continue;
            final hh = 0.045 + 0.07 * _h(i, j, tohum + 2), ww = 0.016 / o.dy * f; // biçilmiş çim boyu
            final ux = x + (_h(i, j, tohum + 3) - 0.5) * 0.06, uz = z + (_h(i, j, tohum + 4) - 0.5) * 0.06;
            final u = ekran(s.kamera(ux, uz), hh);
            final ton = _h(i, j, tohum + 5), sis = (1 - (o.dy - r0) / (r1 - r0)).clamp(0.0, 1.0);
            final alt = Color.lerp(Color.lerp(const Color(0xFF2D5E22), const Color(0xFF3F7A2C), ton)!, ay.cimTon, ay.cimOran)!.withValues(alpha: 0.9 * sis);
            final ust = Color.lerp(Color.lerp(const Color(0xFF7DB04F), const Color(0xFFB5D27A), ton)!, ay.cimTon, ay.cimOran)!.withValues(alpha: 0.9 * sis);
            ot.ekle(Offset(e.dx - ww, e.dy), Offset(e.dx + ww, e.dy), u, alt, alt, ust);
          }
        }
      }

      if (ay.cim) {
        cimler(0.11, 0.9, 5.0, 11);
        cimler(0.24, 4.5, 12.0, 21);
        cimler(0.5, 11.0, 22.0, 41);
      }
      ot.ciz(c);

      if (ay.kir) {
        // 4. cüz: çayır — çimin arasında sabit kır çiçekleri (hiçbiri kıpırdamaz)
        const renkler = [Color(0xFFFFE15A), Color(0xFFF8F8F4), Color(0xFFF08AB4), Color(0xFFFFB23E), Color(0xFF9C7BE0), Color(0xFFFF6B5E), Color(0xFF7FB5F0)];
        void kir(double hucre, double r0, double r1, int tohum) {
          final i0 = ((k.x - r1) / hucre).floor(), i1 = ((k.x + r1) / hucre).ceil(), j0 = ((k.z - r1) / hucre).floor(), j1 = ((k.z + r1) / hucre).ceil();
          for (var i = i0; i <= i1; i++) {
            for (var j = j0; j <= j1; j++) {
              if (_h(i, j, tohum + 6) > 0.62) continue;
              final x = (i + _h(i, j, tohum)) * hucre, z = (j + _h(i, j, tohum + 1)) * hucre;
              if (x.abs() < _yolW + 0.12 || x.abs() > _citX - 1.1 || z < z0 + 0.5 || z > z1 - 0.5) continue;
              final o = s.kamera(x, z);
              if (o.dy < math.max(r0, 0.9) || o.dy > r1) continue;
              final e = ekran(o);
              if (e.dx < -20 || e.dx > W + 20 || e.dy > H + 30) continue;
              final hh = 0.10 + 0.16 * _h(i, j, tohum + 2), u = ekran(o, hh);
              final sis = (1 - (o.dy - r0) / (r1 - r0)).clamp(0.0, 1.0);
              final r = math.min(0.04 / o.dy * f, 6.0);
              c.drawLine(e, u, Paint()..color = const Color(0xFF3F7A2C).withValues(alpha: 0.9 * sis)..strokeWidth = math.max(1.0, r * 0.35));
              final renk = renkler[(_h(i, j, tohum + 3) * renkler.length).floor() % renkler.length].withValues(alpha: 0.95 * sis);
              c.drawCircle(u, r, p..color = renk);
              c.drawCircle(u, r * 0.38, p..color = const Color(0xFFF2B01E).withValues(alpha: 0.95 * sis));
            }
          }
        }

        kir(0.42, 0.9, 6.0, 51);
        kir(0.8, 5.0, 14.0, 61);
        kir(1.4, 12.0, 24.0, 71);
      }

      // çiçekler (tarhlarda)
      if (ay.tarh) for (final sg in const [-1.0, 1.0]) {
        for (var j = (z0 + 1) ~/ 0.3; j < (z1 - 1) / 0.3; j++) {
          for (var i = 0; i < 3; i++) {
            final x = sg * (_citX - 0.9 + i * 0.26 + _h(i, j, 31) * 0.12), z = j * 0.3 + _h(i, j, 32) * 0.2;
            final o = s.kamera(x, z);
            if (o.dy < 0.9 || o.dy > 30) continue;
            final e = ekran(o, 0.25 + 0.15 * _h(i, j, 33));
            if (e.dx < -10 || e.dx > W + 10) continue;
            final r = math.min(0.07 / o.dy * f, 10.0);
            c.drawOval(Rect.fromCenter(center: e.translate(0, r * 0.9), width: r * 2.6, height: r * 1.4), p..color = const Color(0xFF2F6B28));
            c.drawCircle(e, r, p..color = const [Color(0xFFE53935), Color(0xFFFFD54F), Color(0xFFF8F8F8), Color(0xFFEC77AB), Color(0xFF7E57C2)][(_h(i, j, 34) * 5).floor() % 5]);
          }
        }
      }

      final ormanL = _Orman.setler[ay.doku] ?? const <ui.Image>[];
      if (ay.pano.isNotEmpty && ormanL.isNotEmpty && _Zemin.setler[ay.doku] != null) {
        // duvarın ötesindeki seyrek orman: sabit konumlar (hücre karması), uzakta sis; duvar bunların önünde çizilir
        const hucre = 6.5, yaricap = 48.0;
        final liste = <(double, double, double, int, double)>[]; // derinlik, ekran x, ekran taban y, ağaç no, boy
        final i0 = ((k.x - yaricap) / hucre).floor(), i1 = ((k.x + yaricap) / hucre).ceil(), j0 = ((k.z - yaricap) / hucre).floor(), j1 = ((k.z + yaricap) / hucre).ceil();
        for (var i = i0; i <= i1; i++) {
          for (var j = j0; j <= j1; j++) {
            // doğal orman: iri ölçekli gürültü ile öbekler ve boşluklar (aynı sıklıkta dizilmez)
            final grup = 0.5 * _h(i ~/ 3, j ~/ 3, 621) + 0.5 * _h((i + 1) ~/ 2, (j + 1) ~/ 2, 622);
            if (_h(i, j, 611) > 0.18 + 0.5 * grup) continue;
            final x = (i + 0.15 + 0.7 * _h(i, j, 612)) * hucre, z = (j + 0.15 + 0.7 * _h(i, j, 613)) * hucre;
            if (x.abs() < _citX + 1.6 && z > z0 - 1.6 && z < z1 + 1.6) continue; // bahçenin ve duvarın içine girme
            final q = s.kamera(x, z);
            if (q.dy < 1.0 || q.dy > yaricap) continue;
            final no = (_h(i, j, 614) * ormanL.length).floor() % ormanL.length;
            final boy = 5.0 + 6.5 * _h(i, j, 615) * _h(i, j, 616);
            final e = ekran(q);
            if (e.dx < -300 || e.dx > W + 300) continue;
            liste.add((q.dy, e.dx, ekran(q).dy, no, boy + (_h(i, j, 617) > 0.5 ? 1000 : 0)));
          }
        }
        liste.sort((a, b) => b.$1.compareTo(a.$1)); // uzaktan yakına
        for (final t in liste) {
          final im = ormanL[t.$4], ayna = t.$5 >= 1000, bo = t.$5 % 1000;
          final alt = t.$3, ust = yH + (_goz - bo) / t.$1 * f, yuk = alt - ust, gen = yuk * im.width / im.height;
          final sisA = (1 - math.exp(-t.$1 * 0.03)).clamp(0.0, 0.85);
          c.save();
          if (ayna) {
            c.translate(t.$2, 0);
            c.scale(-1, 1);
            c.translate(-t.$2, 0);
          }
          c.drawImageRect(
            im,
            Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble()),
            Rect.fromLTRB(t.$2 - gen / 2, ust, t.$2 + gen / 2, alt),
            Paint()
              ..filterQuality = FilterQuality.medium
              ..colorFilter = ColorFilter.mode(Color.fromRGBO((_Zemin.setler[ay.doku]!.sayi('sis', 0) * 255).round(), (_Zemin.setler[ay.doku]!.sayi('sis', 1) * 255).round(), (_Zemin.setler[ay.doku]!.sayi('sis', 2) * 255).round(), sisA), BlendMode.srcATop),
          );
          c.restore();
        }
      }

      // çit: kazıklar, iki kuşak ve sivri uçlu tahtalar (ağaçlar hep çitin içinde: önce çit, sonra ağaçlar)
      final cit = _Ucgen();
      final dP = <double>[], dT = <double>[], dC = <int>[], sP = <double>[], sC = <int>[]; // doku kaplı duvar: konum, doku koordinatı, ton; sis katmanı
      void kenar(Offset a, Offset b) {
        final l = (b - a).distance, yon = (b - a) / l, adim = 0.3, tw = 0.11;
        final golge = yon.dx.abs() > 0.5 ? 0.0 : 0.08; // yan çitler biraz koyu
        final ahsap = ay.cit == 'ahsap';
        final tahta = Color.lerp(ahsap ? const Color(0xFF8B6B47) : const Color(0xFFF1EBDD), const Color(0xFF8A8577), golge)!, tahtaUst = Color.lerp(ahsap ? const Color(0xFFA9835A) : const Color(0xFFFFFCF4), const Color(0xFF8A8577), golge)!;
        if (ay.cit == 'tas') {
          final bahce = ay.pano.isNotEmpty; // bahçe duvarı: daha yüksek, harçlı, sıralı (kaymalı) taş sıraları
          final hw = bahce ? 1.1 : 0.62, sira = bahce ? 4 : 2, bl = bahce ? 0.62 : 0.55;
          final dim = bahce ? _Duvar.setler[ay.doku] : null;
          if (dim != null) {
            // gerçek taş dokusu: 0,4 m'lik dilimler (perspektif hatası küçük kalsın), uzakta sis katmanı
            final tw = dim.width.toDouble(), th = dim.height.toDouble();
            final ton = yon.dx.abs() > 0.5 ? 0xFFFFFFFF : 0xFFE4E0D6;
            for (var t = 0.0; t < l - 0.01; t += 0.4) {
              final tt = math.min(t + 0.4, l), p0 = a + yon * t, p1 = a + yon * tt;
              final q0 = s.kamera(p0.dx, p0.dy), q1 = s.kamera(p1.dx, p1.dy);
              if (q0.dy < _yakin || q1.dy < _yakin || math.min(q0.dy, q1.dy) > _gorus) continue;
              final ex = ekran(q0).dx;
              if (ex < -80 || ex > W + 80) continue;
              final A = ekran(q0), B = ekran(q1), C = ekran(q1, hw), D = ekran(q0, hw);
              final u0 = t / _Duvar.boy * tw, u1 = tt / _Duvar.boy * tw;
              dP.addAll([A.dx, A.dy, B.dx, B.dy, C.dx, C.dy, A.dx, A.dy, C.dx, C.dy, D.dx, D.dy]);
              dT.addAll([u0, th, u1, th, u1, 0, u0, th, u1, 0, u0, 0]);
              dC.addAll([ton, ton, ton, ton, ton, ton]);
              int sis(double d) => Color.fromRGBO(204, 198, 158, (1 - math.exp(-d * 0.03)).clamp(0.0, 0.92)).toARGB32();
              final s0 = sis(q0.dy), s1 = sis(q1.dy);
              sP.addAll([A.dx, A.dy, B.dx, B.dy, C.dx, C.dy, A.dx, A.dy, C.dx, C.dy, D.dx, D.dy]);
              sC.addAll([s0, s1, s1, s0, s1, s0]);
            }
            return;
          }
          for (var t = 0.0; t < l - 0.01; t += bl) {
            final p0 = a + yon * t, p1 = a + yon * math.min(t + bl, l);
            final q0 = s.kamera(p0.dx, p0.dy), q1 = s.kamera(p1.dx, p1.dy);
            if (q0.dy < _yakin || q1.dy < _yakin || math.min(q0.dy, q1.dy) > _gorus) continue;
            final ex = ekran(q0).dx;
            if (ex < -80 || ex > W + 80) continue;
            final ti = ((p0.dx + p0.dy) * 5).round();
            if (bahce) {
              // harç: duvarın tamamı koyu, üstüne taşlar
              cit.dortgen(ekran(q0), ekran(q1), ekran(q1, hw), ekran(q0, hw), const Color(0xFF6E665A), const Color(0xFF857D6E));
              for (var r = 0; r < sira; r++) {
                final kay = (r % 2) * 0.5, u0 = (t - kay * bl).clamp(0.0, l), u1 = (t - kay * bl + bl).clamp(0.0, l);
                final y0 = hw * r / sira + 0.015, y1 = hw * (r + 1) / sira - 0.015;
                if (u1 - u0 < 0.1) continue;
                final b0 = a + yon * (u0 + 0.02), b1 = a + yon * (u1 - 0.02);
                final w0 = s.kamera(b0.dx, b0.dy), w1 = s.kamera(b1.dx, b1.dy);
                if (w0.dy < _yakin || w1.dy < _yakin) continue;
                final ton = Color.lerp(const Color(0xFFB4A98F), const Color(0xFFDCD2BA), _h(ti + (kay * 3).round(), r, 91))!;
                cit.dortgen(ekran(w0, y0), ekran(w1, y0), ekran(w1, y1), ekran(w0, y1), Color.lerp(ton, Colors.black, 0.14 + golge)!, ton);
              }
            } else {
              for (var r = 0; r < sira; r++) {
                final ton = Color.lerp(const Color(0xFFA89E8A), const Color(0xFFD2C8B2), _h(ti, r, 91))!;
                cit.dortgen(ekran(q0, hw * r / sira), ekran(q1, hw * r / sira), ekran(q1, hw * (r + 1) / sira), ekran(q0, hw * (r + 1) / sira), Color.lerp(ton, Colors.black, 0.16 + golge)!, ton);
              }
            }
            cit.dortgen(ekran(q0, hw), ekran(q1, hw), ekran(q1, hw + 0.08), ekran(q0, hw + 0.08), const Color(0xFFDCD3BF), const Color(0xFFE8E0CD));
          }
          return;
        }
        for (var t = 0.0; t < l - 0.01; t += adim) {
          final m = a + yon * (t + adim / 2), sol = m - yon * (tw / 2), sag = m + yon * (tw / 2);
          final ks = s.kamera(sol.dx, sol.dy), kg = s.kamera(sag.dx, sag.dy);
          if (ks.dy < _yakin || kg.dy < _yakin || ks.dy > _gorus) continue;
          final ex = ekran(ks).dx;
          if (ex < -50 || ex > W + 50) continue;
          final kazik = ((t + adim / 2) / adim).round() % 6 == 0;
          final hh = kazik ? _citH + 0.12 : _citH, km = s.kamera(m.dx, m.dy);
          cit.dortgen(ekran(ks), ekran(kg), ekran(kg, hh - 0.1), ekran(ks, hh - 0.1), tahta, tahtaUst);
          cit.ekle(ekran(ks, hh - 0.1), ekran(kg, hh - 0.1), ekran(km, hh), tahtaUst, tahtaUst, tahtaUst);
          // kuşaklar (tahtaların arasından geçen yatay çıtalar)
          final ileri = a + yon * (t + adim), ki = s.kamera(ileri.dx, ileri.dy);
          if (ki.dy >= _yakin) {
            for (final y in const [0.32, 0.72]) {
              cit.dortgen(ekran(ks, y), ekran(ki, y), ekran(ki, y + 0.08), ekran(ks, y + 0.08), ahsap ? const Color(0xFF7A5C3C) : const Color(0xFFCFC6B2), ahsap ? const Color(0xFF94734C) : const Color(0xFFE2DACA));
            }
          }
        }
      }


      // alan sınırı çit yerine konsepte uygun nesnelerle (kaya, çam, kamış, buğday, çalı, hurma, sütun): sabit, kıpırdamaz
      if (ay.sinir.isNotEmpty) {
        final nesneler = <(Offset, double, int)>[]; // (kamera, tohum, sıra)
        final adim = switch (ay.sinir) { 'kaya' => 1.7, 'agac' => 2.4, 'kamis' => 0.9, 'bugday' => 0.55, 'cali' => 1.5, 'hurma' => 3.2, _ => 3.0 };
        var no = 0;
        void kenarda(Offset a, Offset b) {
          final l = (b - a).distance, yon = (b - a) / l;
          for (var t = 0.0, i = 0; t < l; t += adim, i++) {
            final h1 = _h(i, no, 501), h2 = _h(i, no, 502);
            final m = a + yon * (t + adim * 0.4 * h1) + Offset((h2 - 0.5) * 0.5, (h1 - 0.5) * 0.5);
            final o = s.kamera(m.dx, m.dy);
            no++;
            if (o.dy < 0.8 || o.dy > 38) continue;
            final ex = W / 2 + o.dx / o.dy * f;
            if (ex < -160 || ex > W + 160) continue;
            nesneler.add((o, _h(i, no, 503), no));
          }
        }

        kenarda(Offset(-_citX, z0), Offset(_citX, z0));
        kenarda(Offset(_citX, z0), Offset(_citX, z1));
        kenarda(Offset(_citX, z1), Offset(-_citX, z1));
        kenarda(Offset(-_citX, z1), Offset(-_citX, z0));
        nesneler.sort((a, b) => b.$1.dy.compareTo(a.$1.dy));
        for (final (o, hz, sr) in nesneler) {
          final e = ekran(o), u = f / o.dy, sis = (1 - (o.dy - 22) / 16).clamp(0.0, 1.0);
          Color havali(Color col) => Color.lerp(col, ay.sis, (o.dy / 45).clamp(0.0, 0.5))!.withValues(alpha: sis);
          final cizgi = Paint()..strokeCap = StrokeCap.round..style = PaintingStyle.stroke;
          switch (ay.sinir) {
            case 'kaya':
              final w = (0.55 + 0.75 * hz) * u, hg = w * (0.55 + 0.25 * _h(sr, 1, 511));
              final ton = Color.lerp(ay.orta, const Color(0xFF3A3328), 0.35 + 0.2 * hz)!;
              c.drawOval(Rect.fromCenter(center: e.translate(w * 0.12, 0), width: w * 1.25, height: w * 0.22), Paint()..color = const Color(0x33000000));
              final yol = Path();
              for (var j = 0; j < 9; j++) {
                final an = math.pi + j * math.pi / 8, r = 1 + 0.12 * (_h(sr, j, 512) - 0.5);
                final pt = Offset(e.dx + math.cos(an) * w * 0.5 * r, e.dy + math.sin(an) * hg * r);
                j == 0 ? yol.moveTo(pt.dx, pt.dy) : yol.lineTo(pt.dx, pt.dy);
              }
              yol.close();
              c.drawPath(yol, Paint()..color = havali(ton));
              c.drawOval(Rect.fromCenter(center: e.translate(-w * 0.12, -hg * 0.55), width: w * 0.5, height: hg * 0.4), Paint()..color = havali(Color.lerp(ton, Colors.white, 0.3)!));
            case 'agac':
              final hh = (1.6 + 1.2 * hz) * u, gw = hh * 0.32;
              c.drawOval(Rect.fromCenter(center: e.translate(hh * 0.12, 0), width: gw * 1.6, height: gw * 0.3), Paint()..color = const Color(0x33000000));
              c.drawRect(Rect.fromLTRB(e.dx - gw * 0.07, e.dy - hh * 0.22, e.dx + gw * 0.07, e.dy), Paint()..color = havali(const Color(0xFF5B3F26)));
              for (var j = 0; j < 3; j++) {
                final yb = e.dy - hh * (0.14 + 0.24 * j), yt = yb - hh * 0.42, ww = gw * (1 - 0.22 * j);
                c.drawPath(Path()..moveTo(e.dx - ww, yb)..lineTo(e.dx, yt)..lineTo(e.dx + ww, yb)..close(), Paint()..color = havali(Color.lerp(ay.koruB, const Color(0xFF123A1E), 0.35 + 0.1 * j)!));
                c.drawPath(Path()..moveTo(e.dx - ww, yb)..lineTo(e.dx, yt)..lineTo(e.dx, yb)..close(), Paint()..color = havali(Color.lerp(ay.koruA, const Color(0xFF1E5A2C), 0.3)!).withValues(alpha: 0.5 * sis));
              }
            case 'kamis':
              for (var j = 0; j < 6; j++) {
                final bx = e.dx + (j - 2.5) * 0.06 * u, boy = (1.1 + 0.8 * _h(sr, j, 513)) * u, egim = (_h(sr, j, 514) - 0.5) * 0.25 * u;
                c.drawLine(Offset(bx, e.dy), Offset(bx + egim, e.dy - boy), cizgi..color = havali(const Color(0xFF7C8A47))..strokeWidth = math.max(1.0, 0.035 * u));
                c.drawOval(Rect.fromCenter(center: Offset(bx + egim, e.dy - boy), width: 0.07 * u, height: 0.2 * u), Paint()..color = havali(const Color(0xFF6B4A2B)));
              }
            case 'bugday':
              for (var j = 0; j < 5; j++) {
                final bx = e.dx + (j - 2) * 0.1 * u, boy = (0.85 + 0.25 * _h(sr, j, 515)) * u, egim = (_h(sr, j, 516) - 0.5) * 0.12 * u;
                c.drawLine(Offset(bx, e.dy), Offset(bx + egim, e.dy - boy), cizgi..color = havali(const Color(0xFFC9A646))..strokeWidth = math.max(1.0, 0.025 * u));
                c.drawOval(Rect.fromCenter(center: Offset(bx + egim, e.dy - boy - 0.06 * u), width: 0.07 * u, height: 0.2 * u), Paint()..color = havali(const Color(0xFFE6BE55)));
              }
            case 'cali':
              final w = (0.7 + 0.6 * hz) * u;
              c.drawOval(Rect.fromCenter(center: e.translate(w * 0.1, 0), width: w * 1.5, height: w * 0.25), Paint()..color = const Color(0x2E000000));
              for (var j = 0; j < 4; j++) {
                final ox = (j - 1.5) * w * 0.28, oy = -w * (0.28 + 0.12 * _h(sr, j, 517)), r = w * (0.3 + 0.08 * _h(sr, j, 518));
                c.drawCircle(Offset(e.dx + ox, e.dy + oy), r, Paint()..color = havali(Color.lerp(ay.koruA, const Color(0xFF2F6B28), 0.35 + 0.1 * j)!));
              }
              for (var j = 0; j < 5; j++) {
                const ren = [Color(0xFFE53935), Color(0xFFFFD54F), Color(0xFFF8F8F8), Color(0xFFEC77AB), Color(0xFF7E57C2)];
                c.drawCircle(Offset(e.dx + (_h(sr, j, 519) - 0.5) * w * 1.0, e.dy - w * (0.2 + 0.4 * _h(sr, j, 520))), math.max(1.0, 0.045 * u), Paint()..color = havali(ren[(sr + j) % 5]));
              }
            case 'hurma':
              final hh = (2.6 + 0.8 * hz) * u, tepe = Offset(e.dx + 0.1 * u, e.dy - hh);
              c.drawLine(e, tepe, cizgi..color = havali(const Color(0xFF6B4A2B))..strokeWidth = math.max(2.0, 0.16 * u));
              for (var j = 0; j < 7; j++) {
                final an = -math.pi + (j + 0.5) * math.pi / 7, ux = math.cos(an), uy = math.sin(an);
                c.drawPath(Path()..moveTo(tepe.dx, tepe.dy)..quadraticBezierTo(tepe.dx + ux * 0.7 * u, tepe.dy + uy * 0.8 * u - 0.2 * u, tepe.dx + ux * 1.2 * u, tepe.dy + uy * 0.5 * u + 0.6 * u), cizgi..color = havali(const Color(0xFF4E6B33))..strokeWidth = math.max(1.5, 0.1 * u));
              }
            case 'sutun':
              final hh = 2.4 * u, w = 0.36 * u, krem = const Color(0xFFE9DEC4);
              c.drawRect(Rect.fromLTRB(e.dx - w * 0.75, e.dy - 0.16 * u, e.dx + w * 0.75, e.dy), Paint()..color = havali(const Color(0xFFCFC2A2)));
              c.drawRect(Rect.fromLTRB(e.dx - w / 2, e.dy - hh, e.dx, e.dy - 0.16 * u), Paint()..color = havali(krem));
              c.drawRect(Rect.fromLTRB(e.dx, e.dy - hh, e.dx + w / 2, e.dy - 0.16 * u), Paint()..color = havali(Color.lerp(krem, Colors.black, 0.16)!));
              c.drawRect(Rect.fromLTRB(e.dx - w * 0.8, e.dy - hh - 0.2 * u, e.dx + w * 0.8, e.dy - hh), Paint()..color = havali(const Color(0xFFD9CBA8)));
          }
        }
      }

      if (ay.cit != 'yok') {
        kenar(Offset(-_citX, z0), Offset(_citX, z0));
        kenar(Offset(_citX, z0), Offset(_citX, z1));
        kenar(Offset(_citX, z1), Offset(-_citX, z1));
        kenar(Offset(-_citX, z1), Offset(-_citX, z0));
        cit.ciz(c);
        if (dP.isNotEmpty) {
          final dim = _Duvar.setler[ay.doku]!;
          c.drawVertices(
            ui.Vertices.raw(VertexMode.triangles, Float32List.fromList(dP), textureCoordinates: Float32List.fromList(dT), colors: Int32List.fromList(dC)),
            BlendMode.modulate,
            Paint()..shader = ui.ImageShader(dim, TileMode.repeated, TileMode.clamp, Matrix4.identity().storage, filterQuality: FilterQuality.medium),
          );
          c.drawVertices(ui.Vertices.raw(VertexMode.triangles, Float32List.fromList(sP), colors: Int32List.fromList(sC)), BlendMode.dst, Paint());
        }
      }
    }

    // gidilen yer işareti (sabit halka)
    if (s.hedef != null && s.hedefIdx < 0 && s.bakHedef == null) {
      final o = s.kamera(s.hedef!.dx, s.hedef!.dy);
      if (o.dy > _yakin) {
        final e = ekran(o), r = 0.35 / o.dy * f;
        c.drawOval(
          Rect.fromCenter(center: e, width: 2 * r, height: 2 * r * math.min(1.0, _goz / o.dy)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..color = const Color(0xCCFFFFFF),
        );
      }
    }

    // ağaçlar (uzaktan yakına)
    final yk = s.yakinAgac;
    if (!magara) {
      // ağaç gölgeleri: güneş solda-önde sabit; ağacın silueti yere yatırılıp sağ-arkaya uzatılır (dünyaya sabit, kamerayla kaymaz)
      const gx = 0.62, gz = 0.78, uzun = 0.84 * _agacH, yari = 1.5;
      for (final d in s.cizim) {
        if (d.d > 45) continue;
        final im = d.s.src == null ? null : _resimler[d.s.src];
        if (im == null) continue;
        final kb = [
          s.kamera(d.s.x - yari, d.s.z),
          s.kamera(d.s.x + yari, d.s.z),
          s.kamera(d.s.x - yari + gx * uzun, d.s.z + gz * uzun),
        ];
        if (kb.any((o) => o.dy < 0.5)) continue;
        final bl = ekran(kb[0]), br = ekran(kb[1]), tl = ekran(kb[2]);
        final iw = im.width.toDouble(), ih = im.height.toDouble();
        final a = (br - bl) / iw, b = (bl - tl) / ih;
        c.save();
        c.transform(Float64List.fromList([a.dx, a.dy, 0, 0, b.dx, b.dy, 0, 0, 0, 0, 1, 0, tl.dx, tl.dy, 0, 1]));
        final fade = (1 - (d.d - 18) / 27).clamp(0.0, 1.0);
        c.drawImage(
          im,
          Offset.zero,
          Paint()
            ..filterQuality = FilterQuality.low
            ..colorFilter = ColorFilter.mode(Color.fromRGBO(16, 34, 10, 0.36 * ay.golge * fade), BlendMode.srcIn),
        );
        c.restore();
      }
    }
    for (final d in s.cizim) {
      final r = d.r, taban = Offset(r.center.dx, r.bottom - r.height * 0.01);
      final bw = r.width * 0.6;
      if (magara) {
        c.drawOval(Rect.fromCenter(center: taban, width: bw, height: bw * 0.18), p..color = const Color(0x40000000));
      } else {
        if (ay.pano.isNotEmpty) {
          // bahçe düzeni: ağacın dibinde yuvarlak toprak/malç halkası
          final mc = taban.translate(0, bw * 0.02), mr = bw * 0.46;
          c.drawOval(Rect.fromCenter(center: mc, width: mr * 2, height: mr * 0.56), Paint()..shader = ui.Gradient.radial(mc, mr, const [Color(0xD0553D24), Color(0xA0553D24), Color(0x00553D24)], const [0.0, 0.62, 1.0], TileMode.clamp, _elips(mc, 0.28), null));
        }
        // yumuşak çevresel gölge + koyu temas çekirdeği: ağaç yere oturur
        c.drawOval(
          Rect.fromCenter(center: taban.translate(0, bw * 0.025), width: bw * 1.16, height: bw * 0.34),
          Paint()
            ..shader = ui.Gradient.radial(taban, math.max(bw * 0.62, 1.0), const [Color(0x3A101B0D), Color(0x20101B0D), Color(0x00101B0D)], const [0.0, 0.58, 1.0]),
        );
        c.drawOval(Rect.fromCenter(center: taban, width: bw * 0.58, height: bw * 0.105), Paint()..color = const Color(0x3510180D));
      }
      if (magara) {
        // mağarada madenin dibinde sıcak ışık
        c.drawOval(
          Rect.fromCenter(center: taban, width: r.width * 1.1, height: r.width * 0.22),
          Paint()..shader = ui.Gradient.radial(taban, r.width * 0.55, [const Color(0x40FFC266), const Color(0x00FFC266)]),
        );
      }
      if (d.s.idx == yk) {
        final vr = Rect.fromCenter(center: taban, width: r.width * 1.0, height: r.width * 0.2);
        c.drawOval(vr, Paint()..shader = ui.Gradient.radial(vr.center, vr.width / 2, const [Color(0x66FFE29A), Color(0x00FFE29A)], const [0.0, 1.0], TileMode.clamp, _elips(vr.center, vr.height / vr.width), null));
      }
      final im = d.s.src == null ? null : _resimler[d.s.src];
      if (im != null) {
        final boya = Paint()..filterQuality = FilterQuality.medium;
        final karanlik = magara ? ((d.d - 6) / 28).clamp(0.0, 0.85) : 0.0;
        if (karanlik > 0) boya.colorFilter = ColorFilter.mode(Color.fromRGBO(11, 8, 6, karanlik), BlendMode.srcATop);
        if (!magara && d.d > 10) boya.colorFilter = ColorFilter.mode(ay.sis.withValues(alpha: ((d.d - 10) / 45).clamp(0.0, 0.42)), BlendMode.srcATop); // hava perspektifi
        c.drawImageRect(im, Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble()), r, boya);
      } else {
        c.drawRRect(RRect.fromRectAndRadius(r.deflate(r.width * 0.2), Radius.circular(r.width * 0.1)), p..color = const Color(0x2EFFFFFF));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Dunya old) => true;
}

// küçük harita: çit, yol, ağaçlar ve senin yerin (sabit; yalnızca yürüdükçe değişir)
class _Harita extends CustomPainter {
  final _Bahce3BState s;
  final int yk;
  _Harita(this.s, this.yk);

  @override
  void paint(Canvas c, Size size) {
    final W = size.width, H = size.height, z0 = _citZ0, z1 = s.citZ1;
    Offset m(double x, double z) => Offset(W / 2 + x / _citX * (W / 2 - 6), H - 6 - (z - z0) / (z1 - z0) * (H - 12));
    final p = Paint();
    final kutu = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(10));
    c.drawRRect(kutu, p..color = const Color(0x990A0F1C));
    c.drawRect(
      Rect.fromPoints(m(-_citX, z0), m(_citX, z1)),
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0x99F1EBDD),
    );
    c.drawLine(
      m(0, z0),
      m(0, z1),
      Paint()
        ..color = const Color(0x80E3CFA3)
        ..strokeWidth = 3,
    );
    for (final a in s.agaclar) {
      c.drawCircle(m(a.x, a.z), a.idx == yk ? 3.2 : 2.3, p..color = a.idx == yk ? R.gold : const Color(0xFF7FD08F));
    }
    final o = m(s.k.x, s.k.z), dir = Offset(math.sin(s.k.yaw), -math.cos(s.k.yaw)), yan = Offset(-dir.dy, dir.dx);
    final ok = Path()
      ..moveTo(o.dx + dir.dx * 6, o.dy + dir.dy * 6)
      ..lineTo(o.dx - dir.dx * 4 + yan.dx * 4, o.dy - dir.dy * 4 + yan.dy * 4)
      ..lineTo(o.dx - dir.dx * 4 - yan.dx * 4, o.dy - dir.dy * 4 - yan.dy * 4)
      ..close();
    c.drawPath(ok, p..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _Harita old) => true;
}
