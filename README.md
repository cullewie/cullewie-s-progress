# cullewie's-progress

Windows 11'i formatladıktan sonra bilgisayarını oyun için hazırlayan, tek komutla çalışan açık kaynak kurulum aracı.

Başlat menüsünde **PowerShell**'e sağ tıkla, **Yönetici olarak çalıştır**'ı seç ve şu komutu yapıştır:

```powershell
iwr 'https://github.com/cullewie/cullewie-s-progress/raw/refs/heads/main/IWR.ps1' -useb | iex
```

Açılan pencerede bir mod seç ve **Başlat**'a bas. Kurulum boyunca her adımı ve sonucunu görürsün.

Bilgisayar kurulum sırasında birkaç kez yeniden başlar. Her açılışta Windows'a giriş yapman yeterli, kurulum kaldığı yerden devam eder.

## Modlar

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
