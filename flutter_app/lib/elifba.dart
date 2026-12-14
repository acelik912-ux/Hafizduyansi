// ELİF-BA: Kur'an harflerini öğrenmek isteyenler için bölüm. Üç kısım: Harfler (28 harf, yazılış şekilleri, heceler, her harf için
// kendi resmin), Harekeler, Temel tecvit. Düz liste/sayfalar; puan, ilerleme takibi, hareket YOK.
// Harf resimleri: assets/elifba/NN.png (NN = 01–28); yoksa yerinde kelime yazısı görünür. Okunuşlar Türkçe harflerle yaklaşıktır.
import 'package:flutter/material.dart';

import 'ortak.dart';

const _arap = 'AmiriQuran';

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
  _Harf('Be', 'ب', 'b', 'Balon', not: 'İki dudak birleşerek çıkar.'),
  _Harf('Te', 'ت', 't', 'Top', not: 'Dil ucu üst ön dişlerin dibine değer.'),
  _Harf('Se', 'ث', 's', 'Sepet', not: 'Dil ucu ön dişlerin arasından hafifçe görünür; Türkçedeki "s"ye benzer, ince çıkar.'),
  _Harf('Cim', 'ج', 'c', 'Cam'),
  _Harf('Ha', 'ح', 'h', 'Halı', not: 'Boğazın ortasından, hırıltısız ve ince bir "h".'),
  _Harf('Hı', 'خ', 'h', 'Hıyar', kalin: true, not: 'Boğazın üstünden, kalın ve hırıltılı bir "h" (Türkçede karşılığı yok).'),
  _Harf('Dal', 'د', 'd', 'Dut', baglanmaz: true),
  _Harf('Zel', 'ذ', 'z', 'Zımba', baglanmaz: true, not: 'Dil ucu ön dişlerin arasından çıkar; "z" gibi okunur.'),
  _Harf('Ra', 'ر', 'r', 'Radyo', baglanmaz: true),
  _Harf('Ze', 'ز', 'z', 'Zeytin', baglanmaz: true),
  _Harf('Sin', 'س', 's', 'Saat', not: 'İnce "s".'),
  _Harf('Şın', 'ش', 'ş', 'Şemsiye'),
  _Harf('Sad', 'ص', 's', 'Sabun', kalin: true, not: 'Kalın "s"; ağız dolgun okunur.'),
  _Harf('Dad', 'ض', 'd', 'Dolap', kalin: true, not: 'Kalın "d"; dilin yan kenarından çıkar.'),
  _Harf('Tı', 'ط', 't', 'Tabak', kalin: true, not: 'Kalın "t".'),
  _Harf('Zı', 'ظ', 'z', 'Zarf', kalin: true, not: 'Kalın "z"; dil ucu dişlerin arasından.'),
  _Harf('Ayn', 'ع', '', 'Ayna', not: 'Boğazın ortasından, sesi sıkıştırarak çıkar (Türkçede karşılığı yok).'),
  _Harf('Ğayn', 'غ', 'ğ', 'Ağaç', kalin: true, not: 'Boğazın üstünden gargara gibi "ğ". Türkçede kelime başında gelmez, o yüzden örnek kelimede ortada.'),
  _Harf('Fe', 'ف', 'f', 'Fener'),
  _Harf('Kaf', 'ق', 'k', 'Kalem', kalin: true, not: 'Dilin arkasından, kalın "k".'),
  _Harf('Kef', 'ك', 'k', 'Kitap', not: 'İnce "k".'),
  _Harf('Lam', 'ل', 'l', 'Lale'),
  _Harf('Mim', 'م', 'm', 'Masa'),
  _Harf('Nun', 'ن', 'n', 'Nar'),
  _Harf('Vav', 'و', 'v', 'Vazo', baglanmaz: true, not: 'Hem "v" hem uzatma (ötre sonrası "û") harfidir.'),
  _Harf('He', 'ه', 'h', 'Hilal', not: 'Hafif, hırıltısız "h".'),
  _Harf('Ye', 'ي', 'y', 'Yelken', not: 'Hem "y" hem uzatma (esre sonrası "î") harfidir.'),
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

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return ListView(
      padding: EdgeInsets.fromLTRB(16, pad.top + 12, 16, 28),
      children: [
        Text('Elif-Ba', style: ts(R.text, 26, FontWeight.w800)),
        const SizedBox(height: 4),
        Text('Kur\'an harflerini, harekeleri ve temel tecvit kurallarını öğren.', style: ts(R.sub, 13.5, FontWeight.w400)),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 0, label: Text('Harfler')),
              ButtonSegment(value: 1, label: Text('Harekeler')),
              ButtonSegment(value: 2, label: Text('Tecvit')),
            ],
            selected: {_kisim},
            onSelectionChanged: (s) => setState(() => _kisim = s.first),
          ),
        ),
        const SizedBox(height: 14),
        if (_kisim == 0) _harfIzgara(context),
        if (_kisim == 1) ..._harekeler(),
        if (_kisim == 2) ..._tecvit(),
      ],
    );
  }

  Widget _harfIzgara(BuildContext context) => GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.95,
        children: [
          for (var i = 0; i < _harfler.length; i++)
            Kart(
              padding: const EdgeInsets.all(8),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => _HarfSayfasi(i))),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(_gosterilen(_harfler[i]), style: _ar(44, R.gold)),
                const SizedBox(height: 2),
                Text(_harfler[i].ad, style: ts(R.text, 14.5, FontWeight.w700)),
                Text('${i + 1}', style: ts(R.faint, 11.5, FontWeight.w400)),
              ]),
            ),
        ],
      );

  List<Widget> _harekeler() {
    const b = 'ب';
    Widget satir(String ad, String ornek, String aciklama) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Kart(
            child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              SizedBox(width: 78, child: Center(child: Text(ornek, style: _ar(40, R.gold)))),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(ad, style: ts(R.text, 15.5, FontWeight.w700)),
                  const SizedBox(height: 3),
                  Text(aciklama, style: ts(R.sub, 13.5, FontWeight.w400)),
                ]),
              ),
            ]),
          ),
        );
    return [
      Text('Harf üzerindeki ya da altındaki küçük işaretler harfin nasıl okunacağını gösterir. Örneklerde Be (ب) harfi kullanıldı.', style: ts(R.sub, 13.5, FontWeight.w400)),
      const SizedBox(height: 12),
      satir('Üstün (Fetha)', '$b$_fetha', 'Harfin üstünde durur. İnce harflerde "e", kalın harflerde "a" gibi okunur: be, sa.'),
      satir('Esre (Kesre)', '$b$_kesre', 'Harfin altında durur. "i" ya da "ı" gibi okunur: bi.'),
      satir('Ötre (Damme)', '$b$_damme', 'Harfin üstünde küçük bir vav gibi durur. "ü" ya da "u" gibi okunur: bü, bu.'),
      satir('Sükûn (Cezm)', '$b$_sukun', 'Küçük bir daire. Harf hareke almadan, kendinden önceki harfe bitişik okunur: eb.'),
      satir('Şedde', '$b$_shadda$_fetha', 'Harfin çift okunduğunu gösterir; önce sakin sonra hareketli iki harf gibi: ebbe.'),
      satir('Tenvin', 'بً بٍ بٌ', 'Kelime sonunda çift üstün, çift esre, çift ötre. Sonda "n" sesi ekler: -en, -in, -ün.'),
      satir('Uzatma (Med)', 'بَا بِي بُو', 'Üstünden sonra elif, esreden sonra ye, ötreden sonra vav gelirse ses uzatılır: bâ, bî, bû (yaklaşık iki elif miktarı).'),
      satir('Hemze', 'ء', 'Boğazdan kısa, sert bir başlangıç sesi. Elif, vav ya da ye üzerinde de yazılabilir.'),
      const SizedBox(height: 4),
      Text('Okunuşlar Türkçe harflerle yaklaşıktır; doğru okuyuşu mutlaka bir hocadan dinleyerek öğren.', style: ts(R.faint, 12.5, FontWeight.w400)),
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
  Widget build(BuildContext context) {
    final h = _harfler[i];
    final no = (i + 1).toString().padLeft(2, '0');
    Widget sekil(String ad, String s) => Expanded(
          child: Column(children: [
            Text(s, textDirection: TextDirection.rtl, style: _ar(38, R.gold)),
            Text(ad, style: ts(R.sub, 12.5, FontWeight.w500)),
          ]),
        );
    Widget hece(int k) {
      final isaret = [_fetha, _kesre, _damme][k];
      final ad = ['Üstün', 'Esre', 'Ötre'][k];
      final metin = h.harf == 'ا' ? const ['\u0623\u064E', '\u0625\u0650', '\u0623\u064F'][k] : '${h.harf}$isaret';
      return Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(color: R.cream, borderRadius: BorderRadius.circular(R.r12)),
          child: Column(children: [
            Text(metin, style: _ar(34, R.ink)),
            Text(_hece(h, k), style: ts(const Color(0xFF5A4A28), 14, FontWeight.w700)),
            Text(ad, style: ts(const Color(0xFF8A7A58), 11.5, FontWeight.w400)),
          ]),
        ),
      );
    }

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
          Kart(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(children: [
              Text(h.harf, style: _ar(96, R.gold)),
              Text(h.ad, style: ts(R.text, 20, FontWeight.w800)),
              const SizedBox(height: 12),
              // kendi resmin: assets/elifba/NN.png; yoksa örnek kelime yazısı
              Container(
                height: 190,
                width: double.infinity,
                decoration: BoxDecoration(color: R.surface2, borderRadius: BorderRadius.circular(R.r16)),
                clipBehavior: Clip.antiAlias,
                child: Image.asset(
                  'assets/elifba/$no.png',
                  fit: BoxFit.contain,
                  errorBuilder: (c, e, s) => Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.image_outlined, color: R.faint, size: 34),
                    const SizedBox(height: 6),
                    Text(h.kelime, style: ts(R.text, 22, FontWeight.w700)),
                  ])),
                ),
              ),
              const SizedBox(height: 8),
              Text.rich(TextSpan(children: [
                TextSpan(text: h.kelime.substring(0, 1), style: ts(R.gold, 20, FontWeight.w800)),
                TextSpan(text: h.kelime.substring(1), style: ts(R.text, 20, FontWeight.w600)),
              ])),
            ]),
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
          const Baslik('Heceler'),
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
