// ============================================================================
//  DERS STÜDYOSU – herhangi bir ders için kendi 3B bahçen.
//  Her ders: ad + sahne (bahçe görünümü) + konular. Her konu bahçede bir "ağaç"tır: kendi resmin ve
//  üzerinde duran maddeler (kısa başlık + açıklama + renk). Maddeye dokununca açıklaması açılır.
//  Kur'an cüzlerinden bağımsızdır; veriler yalnızca telefonda (hd_ders_v1), resimler özel görsel deposunda
//  (anahtar: 1000 + ders no, konu no). Gerçek cihazda denenmedi.
// ============================================================================
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'bahce3d.dart';
import 'ortak.dart';
import 'ozel_gorsel.dart';
import 'veri.dart';

const dersSahneleri = <(String, String)>[
  ('bahce', 'Bahçe'),
  ('otlak', 'Otlak'),
  ('cayir', 'Çayır'),
  ('orman', 'Orman'),
  ('ova', 'Ova'),
  ('dag', 'Dağ'),
  ('vadi', 'Vadi'),
  ('nahl', 'Nahl bahçesi'),
  ('kus', 'Dere kenarı'),
  ('avlu', 'Avlu'),
  ('kale', 'Kale'),
  ('cennet', 'Cennet'),
  ('gok', 'Uzay'),
  ('buzul', 'Buzul'),
];

class DersMadde {
  String baslik, metin;
  int renk;
  DersMadde(this.baslik, this.metin, this.renk);
  Map<String, dynamic> toJson() => {'b': baslik, 'm': metin, 'r': renk};
  static DersMadde fromJson(Map m) => DersMadde('${m['b'] ?? ''}', '${m['m'] ?? ''}', (m['r'] as num?)?.toInt() ?? 0);
}

class DersKonu {
  final int kid; // sabit no (resmin anahtarı; silinen konular numarayı kaydırmaz)
  String ad;
  final List<DersMadde> maddeler;
  DersKonu(this.kid, this.ad, this.maddeler);
  Map<String, dynamic> toJson() => {'k': kid, 'a': ad, 'm': [for (final x in maddeler) x.toJson()]};
  static DersKonu fromJson(Map m) => DersKonu((m['k'] as num).toInt(), '${m['a'] ?? ''}', [for (final x in (m['m'] as List? ?? const [])) DersMadde.fromJson(x as Map)]);
}

class Ders {
  final int id;
  String ad, sahne;
  int sonKid;
  int surum = 0; // içerik değişince artar (3B bahçe yeniden kurulsun)
  final List<DersKonu> konular;
  Ders(this.id, this.ad, this.sahne, this.sonKid, this.konular);
  int get gorselNo => 1000 + id; // özel görsel deposunda "cüz" numarası
  Map<String, dynamic> toJson() => {'id': id, 'ad': ad, 's': sahne, 'sk': sonKid, 'k': [for (final x in konular) x.toJson()]};
  static Ders fromJson(Map m) => Ders((m['id'] as num).toInt(), '${m['ad'] ?? ''}', '${m['s'] ?? 'bahce'}', (m['sk'] as num?)?.toInt() ?? 1, [for (final x in (m['k'] as List? ?? const [])) DersKonu.fromJson(x as Map)]);
}

class DersDeposu extends ChangeNotifier {
  static const _pref = 'hd_ders_v1';
  final List<Ders> dersler = [];
  bool yuklendi = false;
  int _sonId = 0;

  Future<void> yukle() async {
    if (yuklendi) return;
    try {
      final sp = await SharedPreferences.getInstance();
      final j = sp.getString(_pref);
      if (j != null) {
        final m = jsonDecode(j) as Map;
        _sonId = (m['son'] as num?)?.toInt() ?? 0;
        dersler.addAll([for (final x in (m['dersler'] as List? ?? const [])) Ders.fromJson(x as Map)]);
      }
    } catch (_) {}
    yuklendi = true;
    notifyListeners();
  }

  Future<void> kaydet() async {
    notifyListeners();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_pref, jsonEncode({'son': _sonId, 'dersler': [for (final d in dersler) d.toJson()]}));
    } catch (_) {}
  }

  Ders yeniDers(String ad, String sahne) {
    final d = Ders(++_sonId, ad, sahne, 1, []);
    d.konular.add(DersKonu(d.sonKid++, 'Konu 1', []));
    dersler.add(d);
    kaydet();
    return d;
  }

  DersKonu yeniKonu(Ders d) {
    final k = DersKonu(d.sonKid++, 'Konu ${d.konular.length + 1}', []);
    d.konular.add(k);
    d.surum++;
    kaydet();
    return k;
  }

  Future<void> konuSil(Ders d, DersKonu k) async {
    if (d.konular.length < 2) return;
    d.konular.remove(k);
    await ozelGorsel.sil(d.gorselNo, k.kid);
    d.surum++;
    await kaydet();
  }

  /// Dersin kopyasını yapar (konular, maddeler ve resimler dahil); şablon gibi kullanılabilir.
  Future<Ders> dersCogalt(Ders d) async {
    final y = Ders(++_sonId, '${d.ad} (kopya)', d.sahne, d.sonKid, [for (final k in d.konular) _konuKopya(k, k.kid, k.ad)]);
    for (final k in d.konular) {
      final yol = ozelGorsel.yol(d.gorselNo, k.kid), b = yol == null ? null : ozelGorsel.bayt(yol);
      if (b != null) await ozelGorsel.kaydet(y.gorselNo, k.kid, b);
    }
    dersler.add(y);
    await kaydet();
    return y;
  }

  DersKonu _konuKopya(DersKonu k, int kid, String ad) => DersKonu(kid, ad, [for (final m in k.maddeler) DersMadde(m.baslik, m.metin, m.renk)]);

  /// Bir cüzün ana görsellerinden (ağaç/kuş/maden… resimleri) ders yapar; Kur'an sayfaları ve ayetler alınmaz.
  Future<Ders> cuzdenDers(Depo depo, Cuz cd) async {
    final t = depo.temaOf(cd.no);
    final d = Ders(++_sonId, cd.name, t.sahne, 1, []);
    for (var i = 0; i < cd.pages.length; i++) {
      final k = DersKonu(d.sonKid++, depo.adOf(cd, i), []);
      d.konular.add(k);
      final yol = depo.agacOf(cd, i);
      if (yol == null) continue;
      try {
        final b = yol.startsWith('ozel:') ? ozelGorsel.bayt(yol) : (await rootBundle.load(yol)).buffer.asUint8List();
        if (b != null) await ozelGorsel.kaydet(d.gorselNo, k.kid, b);
      } catch (_) {}
    }
    if (d.konular.isEmpty) d.konular.add(DersKonu(d.sonKid++, 'Konu 1', []));
    dersler.add(d);
    await kaydet();
    return d;
  }

  /// Konunun kopyasını aynı derse ekler (resmiyle birlikte).
  Future<DersKonu> konuCogalt(Ders d, DersKonu k) async {
    final y = _konuKopya(k, d.sonKid++, '${k.ad} (kopya)');
    final yol = ozelGorsel.yol(d.gorselNo, k.kid), b = yol == null ? null : ozelGorsel.bayt(yol);
    if (b != null) await ozelGorsel.kaydet(d.gorselNo, y.kid, b);
    d.konular.insert(d.konular.indexOf(k) + 1, y);
    d.surum++;
    await kaydet();
    return y;
  }

  Future<void> dersSil(Ders d) async {
    for (final k in d.konular) {
      await ozelGorsel.sil(d.gorselNo, k.kid);
    }
    dersler.remove(d);
    await kaydet();
  }
}

final dersDeposu = DersDeposu();

// ============================================================================ DERS LİSTESİ
class DersListesi extends StatefulWidget {
  final Depo depo;
  const DersListesi({super.key, required this.depo});
  @override
  State<DersListesi> createState() => _DersListesiState();
}

class _DersListesiState extends State<DersListesi> {
  @override
  void initState() {
    super.initState();
    dersDeposu.addListener(_y);
    dersDeposu.yukle();
  }

  @override
  void dispose() {
    dersDeposu.removeListener(_y);
    super.dispose();
  }

  void _y() { if (mounted) setState(() {}); }

  void _ac(Ders d) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => DersStudyosu(depo: widget.depo, ders: d)));

  Future<void> _cuzden() async {
    final d = widget.depo;
    final no = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: R.surface,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.75),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            children: [
              Text('Hangi cüzün görselleri?', style: ts(R.text, 18, FontWeight.w700)),
              Padding(padding: const EdgeInsets.only(top: 4, bottom: 8), child: Text('Yalnızca ana görseller (ağaç, kuş, maden…) kopyalanır; Kur\'an sayfası ve ayet gelmez.', style: ts(R.sub, 12.5, FontWeight.w400))),
              for (final n in (d.cuz.keys.toList()..sort()))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('$n. ${d.cuz[n]!.name}', style: ts(R.text, 15)),
                  subtitle: Text('${d.cuz[n]!.pages.length} görsel', style: ts(R.sub, 12, FontWeight.w400)),
                  onTap: () => Navigator.pop(c, n),
                ),
            ],
          ),
        ),
      ),
    );
    if (no == null || !mounted) return;
    bilgi(context, 'Ders hazırlanıyor…');
    final y = await dersDeposu.cuzdenDers(d, d.cuz[no]!);
    if (mounted) _ac(y);
  }

  Future<void> _yeni() async {
    final ad = TextEditingController();
    var sahne = 'bahce';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          backgroundColor: R.surface,
          title: Text('Yeni ders', style: ts(R.text, 18, FontWeight.w700)),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(controller: ad, autofocus: true, style: ts(R.text, 15), decoration: const InputDecoration(labelText: 'Dersin adı', hintText: 'Örn. Anatomi, Tarih, İngilizce')),
              const SizedBox(height: 14),
              Text('Bahçe görünümü', style: ts(R.sub, 13)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final s in dersSahneleri) Cip(s.$2, on: sahne == s.$1, onTap: () => set(() => sahne = s.$1)),
              ]),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Oluştur')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final d = dersDeposu.yeniDers(ad.text.trim().isEmpty ? 'Yeni ders' : ad.text.trim(), sahne);
    _ac(d);
  }

  Future<void> _sil(Ders d) async {
    final onay = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: R.surface,
        title: Text('"${d.ad}" silinsin mi?', style: ts(R.text, 17, FontWeight.w700)),
        content: Text('Dersin tüm konuları, maddeleri ve resimleri silinir. Bu geri alınamaz.', style: ts(R.sub, 14, FontWeight.w400)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sil')),
        ],
      ),
    );
    if (onay == true) await dersDeposu.dersSil(d);
  }

  @override
  Widget build(BuildContext context) {
    final l = dersDeposu.dersler;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: R.bg,
        title: Text('Ders stüdyosu', style: ts(R.text, 18, FontWeight.w700)),
        actions: [IconButton(tooltip: 'Cüzün görsellerinden ders yap', icon: const Icon(Icons.auto_awesome_motion_rounded), onPressed: _cuzden)],
      ),
      floatingActionButton: FloatingActionButton.extended(onPressed: _yeni, icon: const Icon(Icons.add_rounded), label: const Text('Yeni ders')),
      body: !dersDeposu.yuklendi
          ? const Center(child: CircularProgressIndicator())
          : l.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Text('Henüz ders yok.\n\n"Yeni ders" ile istediğin bir ders için boş bir 3B bahçe aç. Her ağaç bir konudur: kendi resmini koy, üstüne maddelerini yaz.', textAlign: TextAlign.center, style: ts(R.sub, 15, FontWeight.w400)),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                  children: [
                    for (final d in l)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Kart(
                          onTap: () => _ac(d),
                          child: Row(children: [
                            const Icon(Icons.school_rounded, color: R.gold),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(d.ad, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(R.text, 16, FontWeight.w700)),
                                Text('${d.konular.length} konu · ${d.konular.fold<int>(0, (a, k) => a + k.maddeler.length)} madde', style: ts(R.sub, 12.5, FontWeight.w500)),
                              ]),
                            ),
                            IconButton(
                              tooltip: 'Dersi kopyala',
                              onPressed: () async {
                                await dersDeposu.dersCogalt(d);
                                if (mounted) bilgi(context, 'Kopyası eklendi');
                              },
                              icon: const Icon(Icons.copy_rounded, color: R.sub),
                            ),
                            IconButton(onPressed: () => _sil(d), icon: const Icon(Icons.delete_outline_rounded, color: R.sub)),
                          ]),
                        ),
                      ),
                  ],
                ),
    );
  }
}

// ============================================================================ 3B BAHÇE (boş stüdyo)
class DersStudyosu extends StatefulWidget {
  final Depo depo;
  final Ders ders;
  const DersStudyosu({super.key, required this.depo, required this.ders});
  @override
  State<DersStudyosu> createState() => _DersStudyosuState();
}

class _DersStudyosuState extends State<DersStudyosu> {
  Ders get d => widget.ders;

  @override
  void initState() {
    super.initState();
    ozelGorsel.addListener(_y);
  }

  @override
  void dispose() {
    ozelGorsel.removeListener(_y);
    super.dispose();
  }

  void _y() { if (mounted) setState(() {}); }

  // resmi olmayan konularda geçici gösterim: varsayılan temanın bir ağacı
  String? _yer() => widget.depo.agacOf(widget.depo.cuz[1], 1);

  String? _agac(int i) => ozelGorsel.yol(d.gorselNo, d.konular[i].kid) ?? _yer();

  Future<void> _konuAc(int i) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => KonuSayfasi(depo: widget.depo, ders: d, konu: d.konular[i])));
    if (mounted) setState(() {});
  }

  Future<void> _maddeAc(int i, int j) async {
    await maddeDuzenle(context, d, d.konular[i], j);
    if (mounted) setState(() {});
  }

  Future<void> _sahneSec() async {
    final s = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: R.surface,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in dersSahneleri) Cip(s.$2, on: d.sahne == s.$1, onTap: () => Navigator.pop(c, s.$1)),
          ]),
        ),
      ),
    );
    if (s == null || s == d.sahne) return;
    d.sahne = s;
    d.surum++;
    await dersDeposu.kaydet();
    if (mounted) setState(() {});
  }

  Future<void> _adDegistir() async {
    final c = TextEditingController(text: d.ad);
    final ok = await showDialog<bool>(
      context: context,
      builder: (x) => AlertDialog(
        backgroundColor: R.surface,
        title: Text('Dersin adı', style: ts(R.text, 18, FontWeight.w700)),
        content: TextField(controller: c, autofocus: true, style: ts(R.text, 15)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(x, true), child: const Text('Kaydet')),
        ],
      ),
    );
    if (ok == true && c.text.trim().isNotEmpty) {
      d.ad = c.text.trim();
      await dersDeposu.kaydet();
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: R.bg,
      body: LayoutBuilder(
        builder: (context, bc) {
          final W = bc.maxWidth, H = bc.maxHeight;
          return Stack(children: [
            Positioned.fill(
              child: Bahce3B(
                key: ValueKey('ders${d.id}_${d.surum}_${ozelGorsel.revizyon}'),
                kimlik: d.gorselNo,
                pages: [for (final _ in d.konular) Sayfa('ayat', const [], const [], const [])],
                agac: _agac,
                ad: (i) => d.konular[i].ad,
                sahne: d.sahne,
                birim: 'konu',
                meyve: (p, k) => null,
                ozel: (p) => false,
                W: W,
                H: H,
                pad: pad,
                onOpen: _konuAc,
                onAyet: _maddeAc,
                metinler: (p) => [for (final m in d.konular[p].maddeler) (metin: m.baslik.isEmpty ? '…' : m.baslik, renk: m.renk)],
                altYazi: (p) => '${d.konular[p].maddeler.length} madde · konu sayfasını aç',
              ),
            ),
            Positioned(
              left: 12,
              right: 12,
              top: pad.top + 10,
              child: Row(children: [
                CamIkon(Icons.arrow_back_rounded, () => Navigator.of(context).pop(), ipucu: 'Geri'),
                const SizedBox(width: 10),
                Expanded(child: Bas(onTap: _adDegistir, child: Center(child: CamBaslik(d.ad, sub: '${d.konular.length} konu')))),
                const SizedBox(width: 10),
                CamIkon(Icons.landscape_rounded, _sahneSec, ipucu: 'Bahçe görünümü'),
                const SizedBox(width: 8),
                CamIkon(Icons.add_rounded, () async {
                  final k = dersDeposu.yeniKonu(d);
                  setState(() {});
                  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => KonuSayfasi(depo: widget.depo, ders: d, konu: k)));
                  if (mounted) setState(() {});
                }, ipucu: 'Yeni konu (ağaç)'),
              ]),
            ),
          ]);
        },
      ),
    );
  }
}

// ============================================================================ KONU SAYFASI
class KonuSayfasi extends StatefulWidget {
  final Depo depo;
  final Ders ders;
  final DersKonu konu;
  const KonuSayfasi({super.key, required this.depo, required this.ders, required this.konu});
  @override
  State<KonuSayfasi> createState() => _KonuSayfasiState();
}

class _KonuSayfasiState extends State<KonuSayfasi> {
  Ders get d => widget.ders;
  DersKonu get k => widget.konu;
  late final TextEditingController _ad = TextEditingController(text: k.ad);

  @override
  void initState() {
    super.initState();
    ozelGorsel.addListener(_y);
  }

  @override
  void dispose() {
    ozelGorsel.removeListener(_y);
    _ad.dispose();
    super.dispose();
  }

  void _y() { if (mounted) setState(() {}); }

  Future<void> _kaydet() async {
    d.surum++;
    await dersDeposu.kaydet();
    if (mounted) setState(() {});
  }

  Future<void> _resim() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: R.surface,
      showDragHandle: true,
      builder: (c) => _ResimSec(ders: d, konu: k),
    );
    d.surum++;
    if (mounted) setState(() {});
  }


  @override
  Widget build(BuildContext context) {
    final yol = ozelGorsel.yol(d.gorselNo, k.kid);
    final bayt = yol == null ? null : ozelGorsel.bayt(yol);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: R.bg,
        title: Text('${d.ad} · konu', style: ts(R.text, 16, FontWeight.w700)),
        actions: [
          IconButton(
            tooltip: 'Konuyu kopyala',
            icon: const Icon(Icons.copy_rounded),
            onPressed: () async {
              await dersDeposu.konuCogalt(d, k);
              if (mounted) {
                bilgi(context, 'Kopyası bahçeye eklendi');
                Navigator.of(context).pop();
              }
            },
          ),
          if (d.konular.length > 1)
            IconButton(
              tooltip: 'Konuyu sil',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                final onay = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    backgroundColor: R.surface,
                    title: Text('"${k.ad}" silinsin mi?', style: ts(R.text, 17, FontWeight.w700)),
                    content: Text('Konunun resmi ve maddeleri silinir. Bu geri alınamaz.', style: ts(R.sub, 14, FontWeight.w400)),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
                      FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sil')),
                    ],
                  ),
                );
                if (onay == true) {
                  await dersDeposu.konuSil(d, k);
                  if (mounted) Navigator.of(context).pop();
                }
              },
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          k.maddeler.add(DersMadde('', '', k.maddeler.length % 5));
          await maddeDuzenle(context, d, k, k.maddeler.length - 1, yeni: true);
          if (mounted) setState(() {});
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('Madde ekle'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
        children: [
          TextField(
            controller: _ad,
            style: ts(R.text, 18, FontWeight.w700),
            decoration: const InputDecoration(labelText: 'Konu (ağacın adı)'),
            onChanged: (v) => k.ad = v,
            onEditingComplete: () { FocusScope.of(context).unfocus(); _kaydet(); },
            onTapOutside: (_) { FocusScope.of(context).unfocus(); _kaydet(); },
          ),
          const SizedBox(height: 14),
          Bas(
            onTap: _resim,
            child: Container(
              height: 200,
              decoration: BoxDecoration(color: R.surface, borderRadius: BorderRadius.circular(R.r20), border: Border.all(color: R.outline)),
              child: bayt != null
                  ? Padding(padding: const EdgeInsets.all(8), child: Image.memory(bayt, fit: BoxFit.contain, filterQuality: FilterQuality.high, gaplessPlayback: true))
                  : Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.add_photo_alternate_rounded, color: R.gold, size: 40),
                      const SizedBox(height: 8),
                      Text('Resim ekle (galeriden)', style: ts(R.text, 14.5)),
                      Text('Resim olmayan konularda geçici bir ağaç görünür', style: ts(R.sub, 12, FontWeight.w400)),
                    ])),
            ),
          ),
          const SizedBox(height: 18),
          Text('Maddeler', style: ts(R.text, 16, FontWeight.w700)),
          const SizedBox(height: 4),
          Text('Kısa başlık ağacın önünde etiket olarak durur; dokununca açıklaması açılır.', style: ts(R.sub, 12.5, FontWeight.w400)),
          const SizedBox(height: 10),
          if (k.maddeler.isEmpty) Text('Henüz madde yok.', style: ts(R.faint, 14, FontWeight.w400)),
          for (var j = 0; j < k.maddeler.length; j++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Kart(
                onTap: () async {
                  await maddeDuzenle(context, d, k, j);
                  if (mounted) setState(() {});
                },
                padding: const EdgeInsets.all(12),
                border: fruitCol[k.maddeler[j].renk.clamp(0, 4)],
                child: Row(children: [
                  Container(width: 18, height: 18, decoration: BoxDecoration(shape: BoxShape.circle, color: fruitCol[k.maddeler[j].renk.clamp(0, 4)], border: Border.all(color: R.sub))),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(k.maddeler[j].baslik.isEmpty ? '(başlıksız)' : k.maddeler[j].baslik, style: ts(R.text, 15, FontWeight.w700)),
                      if (k.maddeler[j].metin.isNotEmpty) Text(k.maddeler[j].metin, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(R.sub, 13, FontWeight.w400)),
                    ]),
                  ),
                ]),
              ),
            ),
        ],
      ),
    );
  }
}

// ============================================================================ MADDE DÜZENLE
/// [j]. maddeyi açar: başlık, açıklama, renk; kaydet / sil. [yeni] ise vazgeçilirse madde eklenmez.
Future<void> maddeDuzenle(BuildContext context, Ders d, DersKonu k, int j, {bool yeni = false}) async {
  final m = k.maddeler[j];
  final b = TextEditingController(text: m.baslik), t = TextEditingController(text: m.metin);
  var renk = m.renk.clamp(0, 4);
  final sonuc = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: R.surface,
    showDragHandle: true,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(c).bottom),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(yeni ? 'Yeni madde' : 'Madde', style: ts(R.text, 18, FontWeight.w700)),
            const SizedBox(height: 12),
            TextField(controller: b, maxLength: 40, style: ts(R.text, 15), decoration: const InputDecoration(labelText: 'Kısa başlık (ağacın önünde görünür)')),
            const SizedBox(height: 8),
            TextField(controller: t, minLines: 4, maxLines: 12, style: ts(R.text, 15, FontWeight.w400), decoration: const InputDecoration(labelText: 'Açıklama / bilgi', alignLabelWithHint: true)),
            const SizedBox(height: 12),
            Text('Renk', style: ts(R.sub, 13)),
            const SizedBox(height: 8),
            Row(children: [
              for (var i = 0; i < 5; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Bas(
                    onTap: () => set(() => renk = i),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: fruitCol[i], border: Border.all(color: renk == i ? R.gold : R.sub, width: renk == i ? 4 : 1.5)),
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              if (!yeni) Expanded(child: OutlinedButton.icon(onPressed: () => Navigator.pop(c, 'sil'), icon: const Icon(Icons.delete_outline_rounded), label: const Text('Sil'))),
              if (!yeni) const SizedBox(width: 10),
              Expanded(child: FilledButton.icon(onPressed: () => Navigator.pop(c, 'kaydet'), icon: const Icon(Icons.check_rounded), label: const Text('Kaydet'))),
            ]),
          ]),
        ),
      ),
    ),
  );
  if (sonuc == 'kaydet') {
    m.baslik = b.text.trim();
    m.metin = t.text.trim();
    m.renk = renk;
  } else if (sonuc == 'sil' || (yeni && sonuc == null)) {
    k.maddeler.remove(m);
  } else if (yeni) {
    k.maddeler.remove(m); // 'sil' dışı kapanış
  }
  d.surum++;
  await dersDeposu.kaydet();
}

// ============================================================================ RESİM SEÇ
class _ResimSec extends StatefulWidget {
  final Ders ders;
  final DersKonu konu;
  const _ResimSec({required this.ders, required this.konu});
  @override
  State<_ResimSec> createState() => _ResimSecState();
}

class _ResimSecState extends State<_ResimSec> {
  RgbaResim? kaynak;
  Uint8List? onizleme;
  int ow = 0, oh = 0, _sira = 0;
  bool zemin = true, isleniyor = false, kaydediliyor = false;
  double tol = 30;
  String? hata;

  Future<void> _sec() async {
    setState(() => hata = null);
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery); // kalite düşürme yok
      if (x == null) return;
      final r = await rgbaCoz(await x.readAsBytes());
      if (r.w * r.h > 40000000) {
        setState(() => hata = 'Bu resim çok büyük (${r.w}×${r.h}). 40 megapikselden küçük bir resim seç.');
        return;
      }
      setState(() {
        kaynak = r;
        zemin = !r.saydamVar;
      });
      await _isle();
    } catch (e) {
      if (mounted) setState(() => hata = 'Resim açılamadı: $e');
    }
  }

  Future<void> _isle() async {
    final kr = kaynak;
    if (kr == null) return;
    final bu = ++_sira;
    setState(() => isleniyor = true);
    try {
      final s = await gorselHazirla(kr, zemin: zemin, tol: tol.round(), hedefOran: 0.75); // 3B'de ağaç 0,75 en-boy oranlı çizilir
      if (!mounted || bu != _sira) return;
      setState(() { onizleme = s.png; ow = s.w; oh = s.h; isleniyor = false; });
    } catch (e) {
      if (mounted && bu == _sira) setState(() { hata = 'İşlenemedi: $e'; isleniyor = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.ders, k = widget.konu;
    final var_ = ozelGorsel.varMi(d.gorselNo, k.kid);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Konu resmi', style: ts(R.text, 18, FontWeight.w700)),
          const SizedBox(height: 12),
          if (onizleme != null)
            Container(
              height: 220,
              decoration: BoxDecoration(color: const Color(0xFF2A3350), borderRadius: BorderRadius.circular(R.r12)),
              padding: const EdgeInsets.all(8),
              child: Image.memory(onizleme!, fit: BoxFit.contain, filterQuality: FilterQuality.high, gaplessPlayback: true),
            ),
          if (onizleme != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Çıktı: $ow×$oh piksel (küçültülmedi)', textAlign: TextAlign.center, style: ts(R.sub, 12, FontWeight.w400))),
          if (hata != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(hata!, style: ts(const Color(0xFFD64545), 13, FontWeight.w500))),
          if (kaynak != null) ...[
            SwitchListTile(
              value: zemin,
              onChanged: (v) { setState(() => zemin = v); _isle(); },
              contentPadding: EdgeInsets.zero,
              title: Text('Düz zemini sil, şeffaf yap', style: ts(R.text, 14.5)),
              subtitle: Text('Resmin kenarlarındaki düz rengi (genelde beyaz) siler.', style: ts(R.sub, 12, FontWeight.w400)),
              activeTrackColor: R.primary,
            ),
            if (zemin)
              Row(children: [
                Text('Silme gücü', style: ts(R.sub, 13)),
                Expanded(child: Slider(value: tol, min: 6, max: 90, divisions: 28, label: '${tol.round()}', onChanged: (v) => setState(() => tol = v), onChangeEnd: (_) => _isle())),
              ]),
          ],
          const SizedBox(height: 6),
          Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: isleniyor || kaydediliyor ? null : _sec, icon: const Icon(Icons.photo_library_rounded), label: Text(kaynak == null ? 'Galeriden seç' : 'Başka resim'))),
            if (onizleme != null) ...[
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: isleniyor || kaydediliyor
                      ? null
                      : () async {
                          setState(() => kaydediliyor = true);
                          await ozelGorsel.kaydet(d.gorselNo, k.kid, onizleme!);
                          if (context.mounted) Navigator.pop(context);
                        },
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Kaydet'),
                ),
              ),
            ],
          ]),
          if (isleniyor) const Padding(padding: EdgeInsets.only(top: 10), child: LinearProgressIndicator()),
          if (var_) ...[
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: kaydediliyor
                  ? null
                  : () async {
                      await ozelGorsel.sil(d.gorselNo, k.kid);
                      if (context.mounted) Navigator.pop(context);
                    },
              icon: const Icon(Icons.restore_rounded),
              label: const Text('Resmi kaldır'),
            ),
          ],
        ]),
      ),
    );
  }
}
