# cullewie's-progress

Windows 11'i formatladıktan sonra bilgisayarını oyun için hazırlayan, tek komutla çalışan açık kaynak kurulum aracı.

<p align="center"><img src="docs/img/tanitim.gif" width="760" alt="cullewie's progress: hoş geldin, kontroller, mod seçimi, kurulum, ekran ayarları ve özet"></p>

Başlat menüsünde **PowerShell**'e sağ tıkla, **Yönetici olarak çalıştır**'ı seç ve şu komutu yapıştır:

```powershell
iwr 'https://github.com/cullewie/cullewie-s-progress/raw/refs/heads/main/IWR.ps1' -useb | iex
```

Açılan pencerede bir mod seç ve **Başlat**'a bas. Kurulum boyunca her adımı ve sonucunu görürsün.

<p align="center"><img src="docs/img/kurulum.gif" width="760" alt="Kurulum adım adım ilerler"></p>

Bilgisayar kurulum sırasında birkaç kez yeniden başlar. Her açılışta Windows'a giriş yapman yeterli, kurulum kaldığı yerden devam eder.

NVIDIA ekran kartında, kurulumun sonunda ekran ayarlarını seçersin: ölçekleme biçimi, ölçeklemeyi ekran kartının mı monitörün mü yapacağı, aydınlık, kontrast, gama ve dijital canlılık.

<p align="center"><img src="docs/img/ekran-ayarlari.gif" width="760" alt="Ekran ayarları: ölçekleme ve renkler"></p>

<table>
  <tr>
    <td><img src="docs/img/hosgeldin.png" alt="Hoş geldin ekranı"></td>
    <td><img src="docs/img/kontroller.png" alt="Başlamadan önceki kontroller"></td>
    <td><img src="docs/img/ozet.png" alt="Kurulum özeti"></td>
  </tr>
  <tr>
    <td align="center"><sub>Hoş geldin</sub></td>
    <td align="center"><sub>Başlamadan önceki kontroller</sub></td>
    <td align="center"><sub>Kurulum özeti</sub></td>
  </tr>
</table>

## Modlar

<p align="center"><img src="docs/img/modlar.gif" width="760" alt="Mod seçimi"></p>

**All-in:** Bilgisayarını oyun için en sade haline getirir. Windows güncellemelerini kurar, ekran kartı sürücüsünü tamamen temizleyip en yenisini kurar. Gereksiz uygulamaları ve hizmetleri kaldırır ya da kapatır. Microsoft Store, Xbox ve Windows Update kapatılır.

**Xbox & Store:** All-in ile aynı. Ama Microsoft Store, Xbox, Game Pass, kumanda ve Game Bar çalışmaya devam eder. Windows Update yalnızca aylık güncellemeleri alır.

**Only Store Mode:** All-in ile aynı. Ama Microsoft Store'dan uygulama indirip güncelleyebilirsin. Xbox kaldırılır. Windows Update yalnızca aylık güncellemeleri alır.

**Vanilla Mode:** Aracın yaptığı değişiklikleri geri alır ve Windows'u normal ayarlarına döndürür. Ekran kartı sürücüsü, BitLocker ve artık sunulmayan uygulamalar geri gelmez.

## Uygulama

Kurulumdan sonra Başlat menüsüne **cullewie** eklenir. Yönetici olarak açılır ve şu sayfaları gösterir:

- **Sistem:** Donanımını ve ayarların şu anki halini gösterir: güç planı, Timer Resolution, dijital canlılık gibi.
- **Ekran:** NVIDIA ekran kartında ölçekleme, parlaklık, kontrast, gama ve dijital canlılık ayarlarını değiştirir. Yeni ölçeklemeyi onaylamazsan eski ayar kendiliğinden geri gelir.
- **Kayıtlar:** Önceki kurulumların adımlarını ve sonuçlarını gösterir.

Kurulum sürerken ekran ayarları değiştirilemez.

---

Sorun olursa GitHub'da bir *issue* aç ya da X'ten yaz: [@cullewie](https://x.com/cullewie). Lisans: [MIT](LICENSE).
