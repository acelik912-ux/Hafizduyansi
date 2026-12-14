// Ayarlar → "Ayet sesi (internet)": sadece dinle / indirip çal seçimi, indirilenleri görme-silme, cüz cüz indirme.
import 'package:flutter/material.dart';

import 'online_ses.dart';
import 'ortak.dart';
import 'veri.dart';

String _mb(int b) => b < 1048576 ? '${(b / 1024).round()} KB' : '${(b / 1048576).toStringAsFixed(1)} MB';

List<(int, int)> _cuzAyetleri(Depo depo, int n) {
  final c = depo.cuz[n];
  if (c == null) return const [];
  return [for (final p in c.pages) for (final a in p.ayat) (a.sura, a.no)];
}

class OnlineSesKarti extends StatefulWidget {
  final Depo? depo;
  const OnlineSesKarti({super.key, this.depo});
  @override
  State<OnlineSesKarti> createState() => _OnlineSesKartiState();
}

class _OnlineSesKartiState extends State<OnlineSesKarti> {
  void _y() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    onlineSes.addListener(_y);
  }

  @override
  void dispose() {
    onlineSes.removeListener(_y);
    super.dispose();
  }

  Future<void> _sil() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: R.surface,
        title: Text('İndirilen sesler silinsin mi?', style: ts(R.text, 17, FontWeight.w700)),
        content: Text('${onlineSes.inenSayi} ayet sesi (${_mb(onlineSes.boyut)}) telefondan silinir. İstersen sonra yine indirebilirsin.', style: ts(R.sub, 14, FontWeight.w400)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text('Vazgeç', style: ts(R.sub, 15))),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text('Sil', style: ts(const Color(0xFFE57373), 15, FontWeight.w700))),
        ],
      ),
    );
    if (ok == true) await onlineSes.silHepsi();
  }

  @override
  Widget build(BuildContext context) {
    final o = onlineSes;
    final indirilebilir = o.indirilebilir;
    return Kart(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Ayet sesi uygulamayla birlikte gelmez; internetten çalınır. Her ayet yaklaşık 100 KB\'dır.', style: ts(R.sub, 12.5, FontWeight.w400)),
        const SizedBox(height: 10),
        Text('Okuyucu', style: ts(R.text, 14.5, FontWeight.w600)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final k in o.okuyucular) Cip(k.ad, icon: Icons.record_voice_over_rounded, on: o.okuyucuId == k.id, onTap: () => o.okuyucuSec(k.id)),
        ]),
        const SizedBox(height: 12),
        if (indirilebilir)
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 'dinle', label: Text('Sadece dinle'), icon: Icon(Icons.wifi_rounded)),
                ButtonSegment(value: 'indir', label: Text('İndirip çal'), icon: Icon(Icons.download_rounded)),
              ],
              selected: {o.mod},
              onSelectionChanged: (s) => o.modAyarla(s.first),
            ),
          ),
        const SizedBox(height: 8),
        Text(
          o.mod == 'indir' && indirilebilir
              ? 'Çaldığın ayet telefona da kaydedilir; sonra internetsiz çalar.'
              : 'Ses telefona kaydedilmez, yer kaplamaz. İnternet gerekir.',
          style: ts(R.sub, 12.5, FontWeight.w400),
        ),
        if (indirilebilir) ...[
          const Divider(height: 22, color: R.outline),
          Row(children: [
            const Icon(Icons.folder_rounded, size: 20, color: R.sub),
            const SizedBox(width: 10),
            Expanded(child: Text(o.inenSayi == 0 ? 'Telefonda indirilmiş ses yok' : 'İndirilen: ${o.inenSayi} ayet · ${_mb(o.boyut)}', style: ts(R.text, 14))),
            if (o.inenSayi > 0 && !o.indiriyor) TextButton(onPressed: _sil, child: Text('Tümünü sil', style: ts(const Color(0xFFE57373), 14, FontWeight.w600))),
          ]),
          if (o.indiriyor) ...[
            const SizedBox(height: 6),
            LinearProgressIndicator(value: o.toplam == 0 ? null : o.yapilan / o.toplam, color: R.gold, backgroundColor: R.outline),
            const SizedBox(height: 4),
            Row(children: [
              Expanded(child: Text('İndiriliyor: ${o.yapilan} / ${o.toplam}', style: ts(R.sub, 12.5))),
              TextButton(onPressed: o.iptal, child: Text('Durdur', style: ts(R.primary, 14, FontWeight.w600))),
            ]),
          ] else if (widget.depo != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _cuzSec(context),
                icon: const Icon(Icons.download_rounded, color: R.gold),
                label: Text('Cüz sesi indir', style: ts(R.gold, 14.5, FontWeight.w600)),
              ),
            ),
          if (o.hata != null) Text(o.hata!, style: ts(const Color(0xFFE57373), 12.5, FontWeight.w400)),
        ],
      ]),
    );
  }

  void _cuzSec(BuildContext context) {
    final depo = widget.depo!;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: R.surface,
      isScrollControlled: true,
      builder: (c) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.92,
        builder: (c, sc) => ListenableBuilder(
          listenable: onlineSes,
          builder: (c, _) => ListView(controller: sc, padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
            Text('Hangi cüzün sesi indirilsin?', style: ts(R.text, 17, FontWeight.w700)),
            const SizedBox(height: 4),
            Text('İndirme yalnız sen basınca başlar. Cüz başına yaklaşık 10–25 MB.', style: ts(R.sub, 12.5, FontWeight.w400)),
            const SizedBox(height: 10),
            for (final n in (depo.cuz.keys.toList()..sort())) _cuzSatiri(c, depo, n),
          ]),
        ),
      ),
    );
  }

  Widget _cuzSatiri(BuildContext c, Depo depo, int n) {
    final liste = _cuzAyetleri(depo, n);
    final inen = liste.where((e) => onlineSes.inmisMi(e.$1, e.$2)).length;
    final tam = liste.isNotEmpty && inen == liste.length;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text('$n. Cüz', style: ts(R.text, 15, FontWeight.w600)),
      subtitle: Text(tam ? 'Tamamı indirilmiş' : '$inen / ${liste.length} ayet indirildi', style: ts(R.sub, 12.5, FontWeight.w400)),
      trailing: tam
          ? const Icon(Icons.check_circle_rounded, color: R.primary)
          : TextButton(
              onPressed: onlineSes.indiriyor
                  ? null
                  : () {
                      Navigator.pop(c);
                      onlineSes.indir(liste);
                    },
              child: Text('İndir', style: ts(R.gold, 14.5, FontWeight.w700)),
            ),
    );
  }
}
