# Mini Bakkal: tasarım özeti

Tek elle oynanan, düşük poligonlu bir market oyunu. Küçük bir bakkalla başlarsın, Rosacity'nin
dört mahallesinde rakip marketleri geçip şehrin bir numarası olmaya çalışırsın.

## Oyun döngüsü

| Süre | Ne yaparsın |
| --- | --- |
| Saniyeler | Ürün topla, rafa diz, kasadan parayı al. Seri müşteri bahşişi artırır. |
| Dakikalar | Yeni raf, tarla, makine ve eleman aç. Kurye siparişi yetiştir, kamyoneti yükle. |
| Bir ay (4 dakika) | Gelirini gör; kira, elektrik, su ve maaşları öde. Sonraki ayın haberine göre hazırlan. |
| Bir şube (yarım saat ve üstü) | Dükkânı tamamla, müdüre bırak, yeni mahallede şube aç. |
| Uzun vade | Dört mahallede de %65 paya ulaş: Rosacity senin. |

## Tek el kuralları

- Dokunulan her şey altta, başparmağın yanında. Sağ el ve sol el düzeni ayarlardan değişir.
- Ekranın her yeri joystick: sürükle ve yürü, ya da bir yere dokun, karakter oraya gitsin.
- Pencereler alttan açılır; dışarı dokunmak ya da aşağı kaydırmak kapatır. Pencere açıkken dükkân durur.

## Boşluklar

Bütün ekranlar `scripts/ui/ui_kit.gd` başındaki ölçüleri kullanır. Ekran 1080 birim geniştir.

| Sabit | Değer | Nerede |
|---|---|---|
| `EDGE` | 48 | Ekran kenarı ile her şey arasında: üst bilgi, butonlar, pencereler |
| `PAD` | 32 | Kartın yan kenarı ile içindekiler arasında |
| `SECTION` | 32 | Pencerenin başlığı, içeriği ve alt butonları arasında |
| `GAP` | 24 | Kartlar arasında, resim ile yazısı arasında |
| `GAP_S` | 16 | Kart içindeki butonlar ve küçük simgeler arasında |
| `LINE` | 8 | Birbirine ait yazı satırları arasında |

Kartlar `UI.card_box()`, kaydırılan listeler `UI.SheetList` ile yapılır. `tests/test_ui_layout.gd` bütün
pencereleri iki dilde, telefon ve tablet boyutunda açıp kenarları, aralıkları ve yazıların sığmasını denetler.

## İşletme

**Defter.** Gelir: dükkân satışı, kurye, dağıtım, diğer şubeler, görevler. Gider: kira, elektrik, su,
maaş, benzin, reklam. İlk ay ödeme yok. 24. günden sonra takvim kırmızıya döner ve tutarı yazar.

**Borç.** Para yetmezse fatura borca yazılır, kazancın yarısı borca gider ve elemanlar yavaşlar.
Borç en fazla iki aylık fatura kadar büyür; oyun hiçbir zaman kilitlenmez.

**Şubeler ilerledikçe.** Fiyatlar şube başına 1,6, faturalar 1,66, bir kez alınan her şey 1,82 kat artar.
Böylece her yeni dükkân biraz daha zordur ama hiçbirinde faturalar satışı yutmaz.

**Kriz ve bolluk.** Üçüncü aydan sonra gelebilir ve bir ay önceden haber verilir. Krizde müşteri
azalır, sepet küçülür, bazıları yalnızca bakıp çıkar. Ucuz fiyat krizde müşteriyi geri getirir.

**Dışarı götür.** Kamyonet her üründen alır, şehirde raf fiyatının 1,35 katına satar, benzin parasını düşer.
Benzin fiyatı her ay oynar, ama ileri şubelerde de seferin kazancından hızlı artmaz. Şoförün hızı ve yükleme becerisi seferi etkiler.

## Ekip

Herkesin iki becerisi ve bir gayreti var (1-5). Maaş beceriye göre değişir.

- Gayreti düşük olan kaytarır (zzz balonu). Yanına gidersen kalkar ve bir süre hızlı çalışır.
- Prim gayreti, eğitim beceriyi artırır.
- Kov: tazminat ödersin, üç adaydan birini seçersin.
- Reyon görevlisine iş ver: her iş, raflar, makineler ya da dağıtım.

## Otomasyon

Kasiyer, reyon görevlileri ve şoför tuttukça dükkân kendi kendine döner. Şube değiştirince en iyi eleman
eski dükkâna müdür olur. O şube her ay kâr ya da zarar yazar; büyütülebilir, müdürü değiştirilebilir.
Büyütmenin bedeli şubenin fiyatlarıyla artar; her şubede ilk adım yaklaşık 5, son adım 16 ayda geri döner.
Kurye siparişi, müşteri serisi ve kaytaranı kaldırmak oyuncunun kendi işi olarak kalır.

## Rosacity

| Mahalle | Rakip |
| --- | --- |
| Mahalle | Köşe Market |
| Sahil | Dalga Market |
| Yayla | Bulut Market |
| Çarşı | Altın Market |

Memnun müşteri payını artırır, kızan müşteri rakibe gider. Rakip her ay biraz pay geri alır, bazen
kampanya yapar. Sen de fiyat politikanı seçer, ayda bir el ilanı dağıtırsın. %35, %50 ve %65 ödüllüdür;
%65'te birinci olursun ve o mahallede fiyatların kalıcı olarak %10 artar.

Fiyat politikası bir tercih, tek doğrusu yok: yüksek fiyat dükkânı biraz daha çabuk büyütür, ucuz fiyat
mahalleyi daha çabuk kazandırır ve krizde müşteri getirir.

## Sayılar nerede

- `scripts/data/content.gd`: ürünler, açılacak yerler, geliştirmeler, siparişler, şubeler
- `scripts/data/city.gd`: ay, faturalar, maaşlar, kriz, personel, Rosacity
- `scripts/core/business.gd`: bu kuralların kendisi (sahneden bağımsız, testleri `tests/test_business.gd`)
- `tools/pace.gd`: oyunu baştan oynayan simülatör. Bir sayıyı değiştirdikten sonra çalıştır:

```bash
godot --headless --fixed-fps 60 --script res://tools/pace.gd -- 60 on on 1 1
```

Sırasıyla: dakika sınırı, geliştirme al, takviye kullan, şube sayısı, rastgelelik tohumu. Sonuna eklenebilenler:
`start=6` (ileri bir şubeden başla), `style=casual` ya da `style=away` (yavaş oynayan, bırakıp giden oyuncu),
`policy=cheap`, `campaign=off`.

- `tools/soak.gd`: rastgele parmaklarla oynayan dayanıklılık testi. Kaydedip yükler, şube açar, her düğmeye
  basar ve sürekli kuralları denetler (dakika, tohum, `new` ya da `full`):

```bash
godot --headless --fixed-fps 60 --script res://tools/soak.gd -- 10 1 full
```
