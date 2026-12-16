// Çapalar: kullanıcının kendi klavyesinden yazdığı emoji ya da kısa yazıyla bahçeye bıraktığı küçük hatırlatma düğmeleri.
// Cüz başına saklanır (SharedPreferences, 'hd_capa_v1'); hareket, puan ya da ilerleme yoktur.
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ortak.dart';

class Capa {
  double x, z;
  bool sabit; // true: yerine sabitlendi (sürüklenmez); false: taşınabilir, yanında ✓ düğmesi görünür
  final String metin;
  final String? resim; // küçük resim (base64, JPEG)
  double olcek; // boyut çarpanı (0,5–3; 1 = normal)
  late final Uint8List? bayt = resim == null ? null : _coz(resim!);
  Capa(this.x, this.z, this.metin, {this.resim, this.sabit = true, this.olcek = 1.0});
  Capa yeni(String m, String? r, [double? o]) => Capa(x, z, m, resim: r, sabit: sabit, olcek: o ?? olcek);
  Map<String, dynamic> toJson() => {'x': x, 'z': z, 't': metin, if (resim != null) 'r': resim, if (!sabit) 's': false, if (olcek != 1.0) 'o': olcek};
  static Uint8List? _coz(String s) {
    try {
      return base64Decode(s);
    } catch (_) {
      return null;
    }
  }
}

class CapaDeposu {
  static const _anahtar = 'hd_capa_v1';
  static Map<String, dynamic>? _onbellek;
  static Future<Map<String, dynamic>> _oku() async {
    if (_onbellek != null) return _onbellek!;
    try {
      final v = (await SharedPreferences.getInstance()).getString(_anahtar);
      _onbellek = v == null ? <String, dynamic>{} : Map<String, dynamic>.from(jsonDecode(v));
    } catch (_) {
      _onbellek = <String, dynamic>{};
    }
    return _onbellek!;
  }

  static Future<List<Capa>> yukle(int cuz) => yukleK('$cuz');
  static Future<void> kaydet(int cuz, List<Capa> liste) => kaydetK('$cuz', liste);

  static Future<List<Capa>> yukleK(String anahtar) async {
    final m = await _oku();
    final l = m[anahtar];
    if (l is! List) return [];
    return [
      for (final e in l)
        if (e is Map) Capa((e['x'] as num).toDouble(), (e['z'] as num).toDouble(), '${e['t']}', resim: e['r'] is String ? e['r'] as String : null, sabit: e['s'] != false, olcek: e['o'] is num ? (e['o'] as num).toDouble().clamp(0.5, 3.0) : 1.0)
    ];
  }

  static Future<void> kaydetK(String anahtar, List<Capa> liste) async {
    try {
      final m = await _oku();
      m[anahtar] = [for (final c in liste) c.toJson()];
      await (await SharedPreferences.getInstance()).setString(_anahtar, jsonEncode(m));
    } catch (_) {}
  }
}

class CapaSonuc {
  final String metin;
  final String? resim;
  final bool sil;
  final bool tasi; // "Taşı": çapanın sabitlemesini kaldırır
  final double olcek;
  const CapaSonuc(this.metin, this.resim, {this.sil = false, this.tasi = false, this.olcek = 1.0});
}

/// Hatırlatma için emoji deposu: kategori adı → emojiler (klavyeden de istediğini yazabilirsin).
const _emojiKategori = <String, List<String>>{
  '📌': ['📌', '📍', '🧷', '🪡', '📎', '🖇️', '✂️', '🔖', '🏷️', '🪝', '⚓', '🧵', '🪢', '⛓️', '🔗', '📏', '🧲', '🪛', '🔨', '⚒️'],
  '🔑': ['🔑', '🗝️', '🔒', '🔓', '🔐', '🚪', '🪟', '🛡️', '⚔️', '🏹', '🔱', '👑', '💎', '📜', '✉️', '📮', '🧿', '🪬', '🕯️', '🔔'],
  '⭐': ['⭐', '🌟', '✨', '💫', '❓', '❗', '‼️', '❔', '💡', '🎯', '✅', '❌', '⚠️', '🚩', '🏁', '➡️', '⬆️', '⬇️', '⬅️', '🔁', '🔄', '♾️', '🔴', '🟠', '🟡', '🟢', '🔵', '🟣', '⚫', '⚪', '🟤', '🔺', '🔻', '🔶', '🔷', '⬛', '⬜', '🟥', '🟧', '🟨', '🟩', '🟦', '🟪'],
  '🌿': ['🌿', '🍃', '🌱', '🌳', '🌴', '🌵', '🌾', '🌷', '🌹', '🌻', '🌼', '🍀', '🍎', '🍇', '🍋', '🍊', '🍉', '🍓', '🍒', '🥕', '🌰', '🍄', '🪵', '🪨', '⛰️', '🌋', '🏜️', '🏝️', '💧', '🌊', '🔥', '❄️', '☁️', '🌧️', '⚡', '🌈', '☀️', '🌙', '⭐', '🌍'],
  '🐾': ['🐑', '🐪', '🐎', '🐄', '🐘', '🦅', '🕊️', '🐦', '🦉', '🐜', '🐝', '🕷️', '🐍', '🐟', '🐋', '🐢', '🦂', '🦋', '🐛', '🐌', '🐸', '🐺', '🦁', '🐅', '🐇', '🐓', '🦆', '🐕', '🐈', '🐒'],
  '🏠': ['🏠', '🕌', '🕋', '🏰', '🏛️', '⛺', '🛖', '🏔️', '🌉', '⛲', '🛕', '🗼', '🏺', '⚱️', '🪔', '🛏️', '🪑', '🚰', '⛵', '🚢', '🛶', '🚀', '🛤️', '🛣️', '🚶', '🧭', '🗺️', '⏳', '⌛', '⏰'],
  '📖': ['📖', '📚', '📕', '📗', '📘', '📙', '📓', '📝', '✏️', '🖊️', '🖋️', '📄', '📃', '📋', '📊', '📈', '🔍', '🔎', '🔬', '🔭', '👁️', '👂', '👄', '🖐️', '☝️', '👆', '👇', '👉', '👈', '🤲', '🙏', '🤝', '👣', '🧠', '❤️', '💔', '😊', '😢', '😮', '😴'],
  '💰': ['💰', '🪙', '💵', '🧺', '🛍️', '🎁', '📦', '🧳', '⚖️', '🕰️', '⌚', '🧱', '🪞', '🔦', '🧪', '⚗️', '🧴', '🍞', '🥛', '🍯', '🥣', '🫒', '🥜', '🌶️', '🍽️', '🥄', '☕', '🧂', '🪣', '🧹'],
  '🔢': ['1️⃣', '2️⃣', '3️⃣', '4️⃣', '5️⃣', '6️⃣', '7️⃣', '8️⃣', '9️⃣', '🔟', '0️⃣', '➕', '➖', '✖️', '➗', '🔰', '🅰️', '🅱️', '🆗', '🆕', '🔝', '🔚', '🔛', '🔜', '🅾️', '🔤', '🔠', '🔡'],
};


/// Çapa kutusu: telefonun kendi klavyesiyle not/emoji, istersen galeriden küçük resim.
/// Dönüş: null = vazgeç; [CapaSonuc.sil] = sil; aksi hâlde yeni içerik.
Future<CapaSonuc?> capaSor(BuildContext context, {Capa? mevcut, bool tasinabilir = false}) {
  final ctl = TextEditingController(text: mevcut?.metin ?? '');
  String? resim = mevcut?.resim;
  double olcek = mevcut?.olcek ?? 1.0;
  String kat = _emojiKategori.keys.first;
  return showDialog<CapaSonuc>(
    context: context,
    builder: (c) => StatefulBuilder(builder: (c, setS) {
      Future<void> sec() async {
        try {
          final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 360, maxHeight: 360, imageQuality: 72);
          if (x == null) return;
          final b = await x.readAsBytes();
          setS(() => resim = base64Encode(b));
        } catch (_) {}
      }

      Uint8List? onizleme;
      if (resim != null) {
        try {
          onizleme = base64Decode(resim!);
        } catch (_) {}
      }
      return AlertDialog(
        backgroundColor: R.surface,
        titlePadding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
        contentPadding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        // Başlık, seçilen çapanın önizlemesi ve boyut ayarı HER ZAMAN üstte sabit kalır (liste kayarken kaybolmaz)
        title: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(mevcut == null ? 'Çapa bırak' : 'Çapayı düzenle', style: ts(R.text, 18, FontWeight.w700)),
          SizedBox(
            height: 64,
            child: Center(child: CapaDugme(metin: ctl.text.trim().isEmpty && onizleme == null ? '📌' : ctl.text.trim(), bayt: onizleme, onTap: () {}, olcek: olcek.clamp(0.5, 1.5))),
          ),
          Row(children: [
            Text('Boyut: ${(olcek * 100).round()}%', style: ts(R.sub, 13, FontWeight.w600)),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(c).copyWith(trackHeight: 3, overlayShape: const RoundSliderOverlayShape(overlayRadius: 14)),
                child: Slider(value: olcek, min: 0.5, max: 3.0, divisions: 25, activeColor: R.gold, onChanged: (v) => setS(() => olcek = v)),
              ),
            ),
          ]),
          const Divider(height: 1),
        ]),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(
              controller: ctl,
              autofocus: mevcut == null,
              onChanged: (_) => setS(() {}),
              maxLength: 120,
              minLines: 1,
              maxLines: 4,
              style: ts(R.text, 17, FontWeight.w500),
              decoration: InputDecoration(
                hintText: 'Not ya da emoji (örn. "inne" ile başlar)',
                hintStyle: ts(R.sub, 14, FontWeight.w400),
                helperText: mevcut == null ? 'Ekranın istediğin yerine basılı tutarak da çapa bırakabilirsin' : null,
                helperMaxLines: 2,
                helperStyle: ts(R.sub, 12, FontWeight.w400),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 38,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final k in _emojiKategori.keys)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: GestureDetector(
                      onTap: () => setS(() => kat = k),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: k == kat ? R.gold.withAlpha(64) : R.cream,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: k == kat ? R.gold : Colors.transparent, width: 1.5),
                        ),
                        child: Text(k, style: const TextStyle(fontSize: 20)),
                      ),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 150),
              child: SingleChildScrollView(
                child: Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final e in _emojiKategori[kat]!)
                    GestureDetector(
                      onTap: () {
                        ctl.text = ctl.text + e;
                        ctl.selection = TextSelection.collapsed(offset: ctl.text.length);
                        setS(() {});
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(color: R.cream, borderRadius: BorderRadius.circular(10)),
                        child: Text(e, style: const TextStyle(fontSize: 22)),
                      ),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 10),
            if (onizleme != null)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.memory(onizleme, height: 120, fit: BoxFit.cover, gaplessPlayback: true)),
                IconButton(onPressed: () => setS(() => resim = null), icon: const Icon(Icons.close_rounded, color: R.sub), tooltip: 'Resmi kaldır'),
              ])
            else
              TextButton.icon(
                onPressed: sec,
                icon: const Icon(Icons.add_photo_alternate_rounded, color: R.gold),
                label: Text('Küçük resim ekle', style: ts(R.gold, 14, FontWeight.w600)),
              ),
            const SizedBox(height: 6),
          ]),
        ),
        actions: [
          if (mevcut != null && tasinabilir && mevcut.sabit) TextButton(onPressed: () => Navigator.pop(c, CapaSonuc(ctl.text.trim(), resim, tasi: true, olcek: olcek)), child: Text('Taşı', style: ts(R.primary, 15, FontWeight.w600))),
          if (mevcut != null) TextButton(onPressed: () => Navigator.pop(c, const CapaSonuc('', null, sil: true)), child: Text('Sil', style: ts(const Color(0xFFE57373), 15, FontWeight.w600))),
          TextButton(onPressed: () => Navigator.pop(c), child: Text('Vazgeç', style: ts(R.sub, 15, FontWeight.w500))),
          TextButton(onPressed: () => Navigator.pop(c, CapaSonuc(ctl.text.trim(), resim, olcek: olcek)), child: Text('Tamam', style: ts(R.gold, 15, FontWeight.w700))),
        ],
      );
    }),
  );
}

/// Yeni çapanın metni: boş bırakıldıysa (resim de yoksa) 📌.
String capaMetni(CapaSonuc s) => s.metin.isEmpty && s.resim == null ? '📌' : s.metin;

/// Sahnede duran küçük düğme (sabit; kıpırdamaz). Resim varsa küçük resim de görünür.
class CapaDugme extends StatelessWidget {
  final String metin;
  final Uint8List? bayt;
  final VoidCallback onTap;
  final bool tasinabilir; // sabitlenmemiş: yeşil kenar
  final double olcek;
  /// Verilirse sağ alt köşede çapraz çift okla (⤡) boyut tutacağı görünür; sürükleyince yeni ölçek bildirilir.
  final void Function(double yeniOlcek)? onOlcek;
  final VoidCallback? onOlcekBitti;
  const CapaDugme({super.key, required this.metin, required this.onTap, this.bayt, this.tasinabilir = false, this.olcek = 1.0, this.onOlcek, this.onOlcekBitti});
  @override
  Widget build(BuildContext context) {
    final govde = Bas(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minWidth: 36, minHeight: 36, maxWidth: 120),
        padding: EdgeInsets.symmetric(horizontal: bayt != null ? 4 : 10, vertical: bayt != null ? 4 : 6),
        decoration: BoxDecoration(
          color: const Color(0xE6FFF8E1),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: tasinabilir ? R.primary : R.gold, width: tasinabilir ? 2.5 : 1.5),
          boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 6, offset: Offset(0, 2))],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (bayt != null) ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(bayt!, width: 30, height: 30, fit: BoxFit.cover, gaplessPlayback: true)),
          if (bayt != null && metin.isNotEmpty) const SizedBox(width: 4),
          if (metin.isNotEmpty || bayt == null)
            Flexible(child: Text(metin.isEmpty ? '📌' : metin, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, color: Color(0xFF3A2A10), fontWeight: FontWeight.w600))),
        ]),
      ),
    );
    return Transform.scale(
      scale: olcek,
      child: onOlcek == null
          ? govde
          : Stack(clipBehavior: Clip.none, children: [
              Padding(padding: const EdgeInsets.only(right: 18, bottom: 18), child: govde),
              Positioned(
                right: 0,
                bottom: 0,
                width: 40,
                height: 40,
                // büyüdükçe tutaç da büyümesin: ters ölçek (küçükken olduğu gibi kalır)
                child: Transform.scale(
                  scale: olcek > 1 ? 1 / olcek : 1,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanUpdate: (g) => onOlcek!((olcek + (g.delta.dx + g.delta.dy) / 2 / 70).clamp(0.5, 3.0)),
                    onPanEnd: (_) => onOlcekBitti?.call(),
                    onPanCancel: () => onOlcekBitti?.call(),
                    child: Center(
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(color: R.primary, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.5), boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 4, offset: Offset(0, 1))]),
                        child: const Icon(Icons.open_in_full_rounded, color: Colors.white, size: 16),
                      ),
                    ),
                  ),
                ),
              ),
            ]),
    );
  }
}

/// Dışarıdan çapa eklemek için (örn. mushaf sayfasının üstündeki 📌 düğmesi).
class CapaKumanda {
  Future<void> Function(double fx, double fz)? ekle;
}

/// Düz (2B) ekranlar için çapa katmanı: ekranın üstüne biner; çapalar ekran oranına göre durur, sürüklenerek taşınır,
/// dokununca düzenlenir. [anahtar] ekranı belirler ("bugun", "c12_agac3" gibi); her ekranın çapaları ayrı saklanır.
/// Yalnızca küçük düğmeler yer kaplar, geri kalan yere dokunuşlar alttaki ekrana geçer.
class CapaKatman extends StatefulWidget {
  final String anahtar;
  final Widget? child; // altındaki ekran (verilmezse yalnızca katman)
  final double solAlt; // düğmenin ekran yüksekliğine oranı (0 üst, 1 alt)
  final Rect? alan; // verilirse çapalar bu dikdörtgene oranlı durur (3B'de ağacın ekran dikdörtgeni)
  final bool dugme; // sol kenardaki 📌 düğmesi
  final CapaKumanda? kumanda;
  const CapaKatman({super.key, required this.anahtar, this.child, this.solAlt = 0.42, this.alan, this.dugme = true, this.kumanda});
  @override
  State<CapaKatman> createState() => _CapaKatmanState();
}

class _CapaKatmanState extends State<CapaKatman> {
  List<Capa> liste = [];

  @override
  void initState() {
    super.initState();
    widget.kumanda?.ekle = _birak;
    _yukle();
  }

  @override
  void didUpdateWidget(CapaKatman o) {
    super.didUpdateWidget(o);
    widget.kumanda?.ekle = _birak;
    if (o.anahtar != widget.anahtar) _yukle();
  }

  @override
  void dispose() {
    if (widget.kumanda?.ekle == _birak) widget.kumanda?.ekle = null;
    super.dispose();
  }

  void _yukle() {
    final a = widget.anahtar;
    CapaDeposu.yukleK(a).then((l) {
      if (mounted && a == widget.anahtar) setState(() => liste = l);
    });
  }

  void _kaydet() => CapaDeposu.kaydetK(widget.anahtar, liste);

  // fx, fz: çapanın alana (ya da ekrana) oranlı konumu
  Future<void> _birak(double fx, double fz) async {
    final s = await capaSor(context);
    if (s == null || s.sil || !mounted) return;
    setState(() => liste = [...liste, Capa(fx, fz, capaMetni(s), resim: s.resim, sabit: false, olcek: s.olcek)]);
    _kaydet();
  }

  Future<void> _duzenle(int i) async {
    final s = await capaSor(context, mevcut: liste[i], tasinabilir: true);
    if (s == null || !mounted) return;
    setState(() {
      final l = [...liste];
      if (s.sil) {
        l.removeAt(i);
      } else {
        l[i] = l[i].yeni(capaMetni(s), s.resim, s.olcek);
        if (s.tasi) l[i].sabit = false;
      }
      liste = l;
    });
    _kaydet();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (c, bc) {
        final w = bc.maxWidth, h = bc.maxHeight;
        final a = widget.alan ?? Rect.fromLTWH(0, 0, w, h);
        final aw = a.width > 1 ? a.width : 1.0, ah = a.height > 1 ? a.height : 1.0;
        final serbest = widget.alan != null; // alan verilmişse çapalar alanın dışına da konabilir
        final lo = serbest ? -0.8 : 0.0, hi = serbest ? 1.8 : 1.0;
        return Stack(children: [
          if (widget.child != null) Positioned.fill(child: widget.child!),
          // ekrana basılı tutunca çapa o noktaya bırakılır; kısa dokunuşlar alttaki ekrana geçer
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onLongPressStart: (d) => _birak(((d.localPosition.dx - a.left) / aw).clamp(lo, hi), ((d.localPosition.dy - a.top) / ah).clamp(serbest ? lo : 0.02, serbest ? hi : 0.98)),
            ),
          ),
          for (var i = 0; i < liste.length; i++)
            Positioned(
              left: (a.left + liste[i].x * aw - 60).clamp(-20.0, math.max(-20.0, w - 100)),
              top: (a.top + liste[i].z * ah - 20).clamp(0.0, math.max(0.0, h - 40)),
              width: 120,
              child: GestureDetector(
                onPanUpdate: liste[i].sabit ? null : (g) => setState(() {
                  final cp = liste[i];
                  cp.x = (cp.x + g.delta.dx / aw).clamp(lo, hi);
                  cp.z = (cp.z + g.delta.dy / ah).clamp(serbest ? lo : 0.02, serbest ? hi : 0.98);
                }),
                onPanEnd: liste[i].sabit ? null : (_) => _kaydet(),
                child: Center(
                  child: CapaDugme(
                    metin: liste[i].metin,
                    bayt: liste[i].bayt,
                    tasinabilir: !liste[i].sabit,
                    olcek: liste[i].olcek,
                    onTap: () => _duzenle(i),
                    // boyut tutacı yalnızca çapa henüz sabitlenmemişken (yerleştirme sırasında) görünür; sabitlenince gizlenir
                    onOlcek: liste[i].sabit ? null : (v) => setState(() => liste[i].olcek = v),
                    onOlcekBitti: _kaydet,
                  ),
                ),
              ),
            ),
          // taşınabilir çapanın yanında ✓: basınca çapa o yerde sabitlenir
          for (var i = 0; i < liste.length; i++)
            if (!liste[i].sabit)
              Positioned(
                left: (a.left + liste[i].x * aw + 2 + 60 * liste[i].olcek).clamp(0.0, math.max(0.0, w - 44)),
                top: (a.top + liste[i].z * ah - 22).clamp(0.0, math.max(0.0, h - 44)),
                child: Bas(
                  onTap: () {
                    setState(() => liste[i].sabit = true);
                    _kaydet();
                  },
                  child: Tooltip(
                    message: 'Tamam: çapayı bu yerde sabitle',
                    child: Container(
                      width: 44, height: 44,
                      decoration: BoxDecoration(color: R.primary, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2), boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 6, offset: Offset(0, 2))]),
                      child: const Icon(Icons.check_rounded, color: Colors.white, size: 26),
                    ),
                  ),
                ),
              ),
          if (widget.dugme)
            Positioned(
              left: 8,
              top: widget.solAlt * h - 19,
              child: Bas(
                onTap: () {
                  final kayma = ((liste.length % 6) - 2.5) * 0.07; // üst üste binmesin
                  _birak(0.5 + kayma, serbest ? 0.5 + kayma : widget.solAlt);
                },
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: const Color(0xAA1B2236), shape: BoxShape.circle, border: Border.all(color: R.gold, width: 1.2)),
                  child: const Center(child: Text('📌', style: TextStyle(fontSize: 17))),
                ),
              ),
            ),
        ]);
      });
}
