// ELİF-BA: Kur'an harflerini öğrenmek isteyenler için bölüm. Üç kısım: Harfler (28 harf, yazılış şekilleri, heceler, her harf için
// kendi resmin), Harekeler, Temel tecvit. Düz liste/sayfalar; puan, ilerleme takibi, hareket YOK.
// Harf resimleri: assets/elifba/NN.png (NN = 01–28); yoksa yerinde kelime yazısı görünür. Okunuşlar Türkçe harflerle yaklaşıktır.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'elifba_ses.dart';

import 'ortak.dart';

const _arap = 'AmiriQuran';

String _hid(int i) => (i + 1).toString().padLeft(2, '0');
const _heceSon = ['us', 'es', 'ot']; // üstün, esre, ötre

class _Harf {
  final String ad, harf, kelime; // Türkçe adı, Arapça harf, resim için örnek kelime (Türkçe, o harfin sesiyle başlar)
  final String ses; // hece okunuşu için ünsüz
  final bool kalin; // kalın (hece sonu a, ı, u) ya da ince (e, i, ü)
  final bool baglanmaz; // kendinden sonraki harfe bağlanmaz
  final String not;
  const _Harf(this.ad, this.harf, this.ses, this.kelime, {this.kalin = false, this.baglanmaz = false, this.not = ''});
}

const _harfler = <_Harf>[
  _Harf('Elif', 'ا', '', 'Elma', baglanmaz: true, not: 'Elif tek başına ses vermez; üstünde hemze ya da hareke ile okunur. Uzatma (med) harfidir.'),
  _Harf('Be', 'ب', 'b', 'Bebek', not: 'İki dudak birleşerek çıkar.'),
  _Harf('Te', 'ت', 't', 'Telefon', not: 'Dil ucu üst ön dişlerin dibine değer.'),
  _Harf('Se', 'ث', 's', 'Sepet', not: 'Dil ucu ön dişlerin arasından hafifçe görünür; Türkçedeki "s"ye benzer, ince çıkar.'),
  _Harf('Cim', 'ج', 'c', 'Civciv'),
  _Harf('Ha', 'ح', 'h', 'Havuç', not: 'Boğazın ortasından, hırıltısız ve ince bir "h".'),
  _Harf('Hı', 'خ', 'h', 'Horoz', kalin: true, not: 'Boğazın üstünden, kalın ve hırıltılı bir "h" (Türkçede karşılığı yok).'),
  _Harf('Dal', 'د', 'd', 'Deve', baglanmaz: true),
  _Harf('Zel', 'ذ', 'z', 'Zeytin', baglanmaz: true, not: 'Dil ucu ön dişlerin arasından çıkar; "z" gibi okunur.'),
  _Harf('Ra', 'ر', 'r', 'Roket', baglanmaz: true),
  _Harf('Ze', 'ز', 'z', 'Zürafa', baglanmaz: true),
  _Harf('Sin', 'س', 's', 'Sincap', not: 'İnce "s".'),
  _Harf('Şın', 'ش', 'ş', 'Şemsiye'),
  _Harf('Sad', 'ص', 's', 'Saat', kalin: true, not: 'Kalın "s"; ağız dolgun okunur.'),
  _Harf('Dad', 'ض', 'd', 'Davul', kalin: true, not: 'Kalın "d"; dilin yan kenarından çıkar.'),
  _Harf('Tı', 'ط', 't', 'Tavşan', kalin: true, not: 'Kalın "t".'),
  _Harf('Zı', 'ظ', 'z', 'Zarf', kalin: true, not: 'Kalın "z"; dil ucu dişlerin arasından.'),
  _Harf('Ayn', 'ع', '', 'Arı', not: 'Boğazın ortasından, sesi sıkıştırarak çıkar (Türkçede karşılığı yok).'),
  _Harf('Ğayn', 'غ', 'ğ', 'Gazete', kalin: true, not: 'Boğazın üstünden gargara gibi "ğ" ya da "g" (Türkçede karşılığı yok).'),
  _Harf('Fe', 'ف', 'f', 'Fil'),
  _Harf('Kaf', 'ق', 'k', 'Kalem', kalin: true, not: 'Dilin arkasından, kalın "k".'),
  _Harf('Kef', 'ك', 'k', 'Kitap', not: 'İnce "k".'),
  _Harf('Lam', 'ل', 'l', 'Limon'),
  _Harf('Mim', 'م', 'm', 'Muz'),
  _Harf('Nun', 'ن', 'n', 'Nar'),
  _Harf('Vav', 'و', 'v', 'Vazo', baglanmaz: true, not: 'Hem "v" hem uzatma (ötre sonrası "û") harfidir.'),
  _Harf('He', 'ه', 'h', 'Hediye', not: 'Hafif, hırıltısız "h".'),
  _Harf('Ye', 'ي', 'y', 'Yıldız', not: 'Hem "y" hem uzatma (esre sonrası "î") harfidir.'),
];

// harekeler
const _fetha = 'َ', _kesre = 'ِ', _damme = 'ُ', _sukun = 'ْ', _shadda = 'ّ';

String _gosterilen(_Harf h) => h.harf;
String _ilk(_Harf h) => '${h.harf}‍';
String _orta(_Harf h) => '‍${h.harf}‍';
String _son(_Harf h) => '‍${h.harf}';

TextStyle _ar(double boy, [Color c = R.text]) => TextStyle(fontFamily: _arap, color: c, fontSize: boy, height: 1.7);

String _hece(_Harf h, int k) {
  final u = h.ses;
  final a = h.kalin ? const ['a', 'ı', 'u'] : const ['e', 'i', 'ü'];
  if (h.harf == 'ا') return const ['e / a', 'i / ı', 'ü / u'][k];
  if (h.harf == 'ع') return const ['a (ayn)', 'i (ayn)', 'u (ayn)'][k];
  return '$u${a[k]}';
}

class ElifBa extends StatefulWidget {
  const ElifBa({super.key});
  @override
  State<ElifBa> createState() => _ElifBaState();
}

class _ElifBaState extends State<ElifBa> {
  int _kisim = 0;
  List<Map<String, dynamic>> _iki = [], _uc = [];

  @override
  void initState() {
    super.initState();
    elifSes.addListener(_y);
    _kelimeler();
  }

  @override
  void dispose() {
    elifSes.removeListener(_y);
    super.dispose();
  }

  void _y() {
    if (mounted) setState(() {});
  }

  Future<void> _kelimeler() async {
    try {
      final m = jsonDecode(await rootBundle.loadString('assets/elifba/kelimeler.json')) as Map;
      if (!mounted) return;
      setState(() {
        _iki = [for (final e in m['iki'] as List) Map<String, dynamic>.from(e as Map)];
        _uc = [for (final e in m['uc'] as List) Map<String, dynamic>.from(e as Map)];
      });
    } catch (_) {}
  }

  bool _cal(String id) => elifSes.caliyor == id;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return ListView(
      padding: EdgeInsets.fromLTRB(16, pad.top + 12, 16, 28),
      children: [
        Text('Elif-Ba', style: ts(R.text, 26, FontWeight.w800)),
        const SizedBox(height: 4),
        Text('Kur\'an okumaya hazırlık: harfe, harekeye ve kelimeye dokun, sesini dinle.', style: ts(R.sub, 13.5, FontWeight.w400)),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<int>(
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact, padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 6))),
            segments: const [
              ButtonSegment(value: 0, label: Text('Harfler')),
              ButtonSegment(value: 1, label: Text('Harekeler')),
              ButtonSegment(value: 2, label: Text('Kelimeler')),
              ButtonSegment(value: 3, label: Text('Tecvit')),
            ],
            selected: {_kisim},
            onSelectionChanged: (s) => setState(() => _kisim = s.first),
          ),
        ),
        const SizedBox(height: 14),
        if (_kisim == 0) _harfIzgara(context),
        if (_kisim == 1) ..._harekeler(),
        if (_kisim == 2) ..._kelimeBolumu(),
        if (_kisim == 3) ..._tecvit(),
      ],
    );
  }

  Widget _harfIzgara(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Harfe dokunursan adını söyler. Köşedeki ⓘ düğmesi harfin sayfasını açar.', style: ts(R.sub, 13, FontWeight.w400)),
        const SizedBox(height: 10),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 0.82,
          children: [for (var i = 0; i < _harfler.length; i++) _harfKarti(context, i)],
        ),
      ]);

  Widget _harfKarti(BuildContext context, int i) {
    final h = _harfler[i];
    final id = 'harf_${_hid(i)}';
    final c = _cal(id);
    return Bas(
      onTap: () => elifSes.cal(context, id),
      child: Container(
        decoration: BoxDecoration(
          color: R.cream,
          borderRadius: BorderRadius.circular(R.r20),
          border: Border.all(color: c ? R.gold : R.creamLine, width: c ? 3 : 1.5),
        ),
        child: Stack(children: [
          Column(children: [
            const SizedBox(height: 6),
            Text(h.harf, style: _ar(46, R.ink)),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Image.asset('assets/elifba/${_hid(i)}.png', fit: BoxFit.contain, errorBuilder: (c, e, s) => const SizedBox()),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
              child: Column(children: [
                Text(h.ad, style: ts(R.ink, 15.5, FontWeight.w800)),
                Text(h.kelime, style: ts(const Color(0xFF8A7A58), 13.5, FontWeight.w500)),
              ]),
            ),
          ]),
          Positioned(
            left: 2,
            top: 2,
            child: IconButton(
              tooltip: 'Harfin sayfası',
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => _HarfSayfasi(i))),
              icon: const Icon(Icons.info_outline_rounded, color: Color(0xFF8A7A58), size: 22),
            ),
          ),
          if (c) const Positioned(right: 8, top: 8, child: Icon(Icons.volume_up_rounded, color: R.gold, size: 22)),
        ]),
      ),
    );
  }

  /// Dokununca çalan krem kutu (hece, hareke, kelime için).
  Widget _sesKutu(String id, String ar, String alt, {double boy = 34}) => Bas(
        onTap: () => elifSes.cal(context, id),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          decoration: BoxDecoration(
            color: R.cream,
            borderRadius: BorderRadius.circular(R.r12),
            border: Border.all(color: _cal(id) ? R.gold : R.creamLine, width: _cal(id) ? 3 : 1.5),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(ar, textDirection: TextDirection.rtl, style: _ar(boy, R.ink)),
            Text(alt, style: ts(const Color(0xFF5A4A28), 13.5, FontWeight.w700)),
          ]),
        ),
      );

  List<Widget> _harekeler() {
    const b = 'ب';
    Widget satir(String ad, String aciklama, List<(String, String, String)> sesler) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Kart(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(ad, style: ts(R.text, 15.5, FontWeight.w700)),
              const SizedBox(height: 3),
              Text(aciklama, style: ts(R.sub, 13.5, FontWeight.w400)),
              const SizedBox(height: 10),
              Row(children: [for (final s in sesler) Expanded(child: _sesKutu(s.$1, s.$2, s.$3, boy: 36))]),
            ]),
          ),
        );
    return [
      Text('Harf üzerindeki ya da altındaki küçük işaretler harfin nasıl okunacağını gösterir. Örneklerde Be (ب) harfi var; kutuya dokununca okunuşunu dinlersin.', style: ts(R.sub, 13.5, FontWeight.w400)),
      const SizedBox(height: 12),
      satir('Üstün (Fetha)', 'Harfin üstünde durur. İnce harflerde "e", kalın harflerde "a" gibi okunur.', [('hece_02_us', '$b$_fetha', 'be')]),
      satir('Esre (Kesre)', 'Harfin altında durur. "i" ya da "ı" gibi okunur.', [('hece_02_es', '$b$_kesre', 'bi')]),
      satir('Ötre (Damme)', 'Harfin üstünde küçük bir vav gibi durur. "ü" ya da "u" gibi okunur.', [('hece_02_ot', '$b$_damme', 'bü')]),
      satir('Sükûn (Cezm)', 'Küçük bir daire. Harf hareke almadan, kendinden önceki harfe bitişik okunur.', [('hrk_sukun', '$b$_fetha$b$_sukun', 'eb')]),
      satir('Şedde', 'Harfin çift okunduğunu gösterir: önce sakin, sonra hareketli iki harf gibi.', [('hrk_sedde', '$b$_shadda$_fetha', 'ebbe')]),
      satir('Tenvin', 'Kelime sonunda çift üstün, çift esre, çift ötre. Sonda "n" sesi ekler.', [('hrk_tenvin_us', 'بً', 'ben'), ('hrk_tenvin_es', 'بٍ', 'bin'), ('hrk_tenvin_ot', 'بٌ', 'bün')]),
      satir('Uzatma (Med)', 'Üstünden sonra elif, esreden sonra ye, ötreden sonra vav gelirse ses uzatılır (yaklaşık iki elif miktarı).', [('hrk_med_a', 'بَا', 'bâ'), ('hrk_med_i', 'بِي', 'bî'), ('hrk_med_u', 'بُو', 'bû')]),
      satir('Hemze', 'Boğazdan kısa, sert bir başlangıç sesi. Elif, vav ya da ye üzerinde de yazılabilir.', [('hrk_hemze', 'ء', 'hemze')]),
      const SizedBox(height: 4),
      Text('Okunuşlar Türkçe harflerle yaklaşıktır; doğru okuyuşu hocandan dinleyerek öğren.', style: ts(R.faint, 12.5, FontWeight.w400)),
    ];
  }

  List<Widget> _kelimeBolumu() {
    Widget grup(String baslik, String not, List<Map<String, dynamic>> l) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Baslik(baslik),
          Text(not, style: ts(R.sub, 13, FontWeight.w400)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in l)
              SizedBox(width: (MediaQuery.sizeOf(context).width - 32 - 16) / 3, child: _sesKutu(k['id'] as String, k['ar'] as String, k['tr'] as String, boy: 32)),
          ]),
        ]);
    return [
      Text('Harfleri hareke ile birleştirince kelime olur. Kelimeye dokununca okunuşunu dinlersin.', style: ts(R.sub, 13.5, FontWeight.w400)),
      if (_iki.isEmpty && _uc.isEmpty) const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator())),
      if (_iki.isNotEmpty) grup('İki harfli kelimeler', 'Kur\'an\'da sık geçen kısa kelimeler.', _iki),
      if (_uc.isNotEmpty) grup('Üç harfli kelimeler', 'Üç harfli, harekeli kelimeler.', _uc),
    ];
  }

  List<Widget> _tecvit() {
    Widget ders(String baslik, String ozet, List<(String, String)> ornekler, {List<String> maddeler = const []}) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Kart(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(baslik, style: ts(R.text, 16, FontWeight.w700)),
              const SizedBox(height: 6),
              Text(ozet, style: ts(R.sub, 13.5, FontWeight.w400)),
              for (final m in maddeler)
                Padding(padding: const EdgeInsets.only(top: 6), child: Text('• $m', style: ts(R.text, 13.5, FontWeight.w400))),
              if (ornekler.isNotEmpty) const SizedBox(height: 10),
              for (final o in ornekler)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: R.cream, borderRadius: BorderRadius.circular(R.r12)),
                  child: Row(children: [
                    Expanded(child: Text(o.$2, style: ts(const Color(0xFF5A4A28), 12.5, FontWeight.w500))),
                    Text(o.$1, textDirection: TextDirection.rtl, style: _ar(26, R.ink)),
                  ]),
                ),
            ]),
          ),
        );
    return [
      Text('Temel tecvit kurallarının kısa özeti. Ayrıntıyı ve doğru okuyuşu hocandan öğren.', style: ts(R.sub, 13.5, FontWeight.w400)),
      const SizedBox(height: 12),
      ders('Tabii med', 'Med harfinden (elif, vav, ye) sonra sükûn ya da hemze yoksa ses yaklaşık iki elif miktarı uzatılır.', const [
        ('قَالَ', 'kâle'),
        ('يَقُولُ', 'yekûlü'),
        ('قِيلَ', 'kîle'),
      ]),
      ders('Nun sakin ve tenvin', 'Sakin nun (نْ) ya da tenvinden sonra gelen harfe göre dört hâlde okunur.', const [
        ('مِنْ هَادٍ', 'izhar: nun açık okunur'),
        ('مَنْ يَقُولُ', 'idğam: nun sonraki harfe katılır'),
        ('مِنْ بَعْدِ', 'iklâb: nun mim\'e çevrilir'),
        ('مِنْ قَبْلِ', 'ihfa: nun gizlenir, genizden'),
      ], maddeler: const [
        'İzhar (açık okuma): boğaz harfleri ء ه ع ح غ خ geldiğinde.',
        'İdğam (katma): ي ر م ل و ن geldiğinde (yermelûn). ي ن م و ile genizli (bi-ğunne), ل ر ile genizsiz.',
        'İklâb (çevirme): ب geldiğinde nun mim gibi okunur, genizden.',
        'İhfa (gizleme): kalan 15 harf geldiğinde: ت ث ج د ذ ز س ش ص ض ط ظ ف ق ك.',
      ]),
      ders('Mim sakin', 'Sakin mimden (مْ) sonra gelen harfe göre üç hâlde okunur.', const [
        ('تَرْمِيهِمْ بِحِجَارَةٍ', 'ihfa-i şefevî: ب gelince mim gizlenir'),
        ('لَهُمْ مَا', 'idğam-ı şefevî: م gelince katılır'),
        ('هُمْ فِيهَا', 'izhar-ı şefevî: diğer harflerde açık okunur'),
      ]),
      ders('Kalkale', 'Sakin olan ق ط ب ج د harfleri (kutbu ced) hafifçe yansıtılarak okunur.', const [
        ('قَدْ', 'kad'),
        ('أَحَدٌ', 'ehad'),
      ]),
      ders('Şeddeli nun ve mim (gunne)', 'Şeddeli نّ ve مّ iki elif miktarı genizden (gunne) okunur.', const [
        ('إِنَّ', 'inne'),
        ('ثُمَّ', 'sümme'),
      ]),
    ];
  }
}

/// Bir harfin sayfası: büyük harf, resim, yazılış şekilleri, heceler.
class _HarfSayfasi extends StatefulWidget {
  final int i;
  const _HarfSayfasi(this.i);
  @override
  State<_HarfSayfasi> createState() => _HarfSayfasiState();
}

class _HarfSayfasiState extends State<_HarfSayfasi> {
  late int i = widget.i;

  @override
  void initState() {
    super.initState();
    elifSes.addListener(_y);
  }

  @override
  void dispose() {
    elifSes.removeListener(_y);
    super.dispose();
  }

  void _y() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final h = _harfler[i];
    final no = _hid(i);
    Widget sekil(String ad, String s) => Expanded(
          child: Column(children: [
            Text(s, textDirection: TextDirection.rtl, style: _ar(38, R.gold)),
            Text(ad, style: ts(R.sub, 12.5, FontWeight.w500)),
          ]),
        );
    Widget hece(int k) {
      final isaret = [_fetha, _kesre, _damme][k];
      final id = 'hece_${no}_${_heceSon[k]}';
      final metin = h.harf == 'ا' ? const ['أَ', 'إِ', 'أُ'][k] : '${h.harf}$isaret';
      final c = elifSes.caliyor == id;
      return Expanded(
        child: Bas(
          onTap: () => elifSes.cal(context, id),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(color: R.cream, borderRadius: BorderRadius.circular(R.r12), border: Border.all(color: c ? R.gold : R.creamLine, width: c ? 3 : 1.5)),
            child: Column(children: [
              Text(metin, style: _ar(34, R.ink)),
              Text(_hece(h, k), style: ts(const Color(0xFF5A4A28), 14, FontWeight.w700)),
              Text(['Üstün', 'Esre', 'Ötre'][k], style: ts(const Color(0xFF8A7A58), 11.5, FontWeight.w400)),
            ]),
          ),
        ),
      );
    }

    final hid = 'harf_$no';
    return Scaffold(
      backgroundColor: R.bg,
      appBar: AppBar(
        backgroundColor: R.bg,
        foregroundColor: R.text,
        title: Text('${i + 1}. ${h.ad}', style: ts(R.text, 18, FontWeight.w700)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          Bas(
            onTap: () => elifSes.cal(context, hid),
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              decoration: BoxDecoration(color: R.cream, borderRadius: BorderRadius.circular(R.r20), border: Border.all(color: elifSes.caliyor == hid ? R.gold : R.creamLine, width: elifSes.caliyor == hid ? 3 : 1.5)),
              child: Column(children: [
                Text(h.harf, style: _ar(96, R.ink)),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(h.ad, style: ts(R.ink, 22, FontWeight.w800)),
                  const SizedBox(width: 8),
                  const Icon(Icons.volume_up_rounded, color: Color(0xFF8A7A58), size: 24),
                ]),
                const SizedBox(height: 8),
                SizedBox(
                  height: 190,
                  child: Image.asset('assets/elifba/$no.png', fit: BoxFit.contain, errorBuilder: (c, e, s) => Center(child: Text(h.kelime, style: ts(R.ink, 22, FontWeight.w700)))),
                ),
                const SizedBox(height: 6),
                Text.rich(TextSpan(children: [
                  TextSpan(text: h.kelime.substring(0, 1), style: ts(R.gold, 22, FontWeight.w800)),
                  TextSpan(text: h.kelime.substring(1), style: ts(R.ink, 22, FontWeight.w600)),
                ])),
              ]),
            ),
          ),
          const Baslik('Yazılış şekilleri'),
          Kart(
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              sekil('Tek', h.harf),
              if (!h.baglanmaz) ...[sekil('Başta', _ilk(h)), sekil('Ortada', _orta(h))],
              sekil('Sonda', h.baglanmaz ? h.harf : _son(h)),
            ]),
          ),
          if (h.baglanmaz)
            Padding(padding: const EdgeInsets.only(top: 6, left: 4), child: Text('Bu harf kendinden sonraki harfe bağlanmaz; başta ve ortada tek başına yazılır.', style: ts(R.faint, 12.5, FontWeight.w400))),
          const Baslik('Heceler (dokun, dinle)'),
          Row(children: [hece(0), hece(1), hece(2)]),
          if (h.not.isNotEmpty) ...[
            const Baslik('Okunuşu'),
            Kart(child: Text(h.not, style: ts(R.text, 14.5, FontWeight.w400))),
          ],
          const SizedBox(height: 6),
          Text('Okunuşlar Türkçe harflerle yaklaşıktır; doğru okuyuşu hocandan dinleyerek öğren.', style: ts(R.faint, 12.5, FontWeight.w400)),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: i > 0 ? () => setState(() => i--) : null, icon: const Icon(Icons.chevron_left_rounded), label: const Text('Önceki'))),
            const SizedBox(width: 10),
            Expanded(child: OutlinedButton.icon(onPressed: i < _harfler.length - 1 ? () => setState(() => i++) : null, icon: const Icon(Icons.chevron_right_rounded), label: const Text('Sonraki'))),
          ]),
        ],
      ),
    );
  }
}
