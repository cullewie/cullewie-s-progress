<p align="center"><img src="docs/img/banner.webp" width="840" alt="cullewie's progress"></p>

Format sonrası Windows 11'i tek komutla oyuna hazırlar: ekran kartı sürücüsünü temiz kurar, gereksiz uygulama ve hizmetleri kapatır, güç ve sistem ayarlarını yapar.

<p align="center"><img src="docs/img/tanitim.gif" width="760" alt="Hoş geldin, kontroller, mod seçimi, kurulum, ekran ayarları ve özet"></p>

## Kurulum

PowerShell'i **yönetici olarak** aç ve çalıştır:

```powershell
iwr https://raw.githubusercontent.com/cullewie/cullewie-s-progress/main/IWR.ps1 -useb | iex
```

1. Bir mod seç ve **Başlat**'a bas.
2. Bilgisayar 3 kez (Vanilla Mode'da 1 kez) yeniden başlar. Her açılışta Windows'a giriş yap, kurulum kaldığı yerden sürer.
3. NVIDIA ekran kartında ekran ayarlarını seç: ölçekleme, aydınlık, kontrast, gama ve dijital canlılık.
4. En sonda kurulum özeti gelir.

<table>
<tr>
<td width="50%"><img src="docs/img/kurulum.gif" alt="Kurulum adımları"></td>
<td width="50%"><img src="docs/img/ekran-ayarlari.gif" alt="Ekran ayarları"></td>
</tr>
<tr>
<td align="center">Kurulum adımları</td>
<td align="center">Ekran ayarları</td>
</tr>
</table>

## Modlar

<p align="center"><img src="docs/img/modlar.gif" width="760" alt="Mod seçimi"></p>

| Mod | Microsoft Store | Xbox, Game Pass, Game Bar | Windows Update |
|---|---|---|---|
| **All-in** | Kaldırılır | Kaldırılır | Kapalı |
| **Only Store** | Çalışır | Kaldırılır | Yalnız aylık güncelleme |
| **Xbox & Store** | Çalışır | Çalışır | Yalnız aylık güncelleme |
| **Vanilla Mode** | Geri kurulur | Geri kurulur | Windows varsayılanı |

**Vanilla Mode**, yapılan değişiklikleri geri alır ve Windows'u varsayılan ayarlarına döndürür. Ekran kartı sürücüsü değişmez. BitLocker ve artık sunulmayan uygulamalar geri gelmez.

## Ne değişir

All-in, Only Store ve Xbox & Store modlarında:

| Bölüm | Değişiklik |
|---|---|
| Ekran kartı | Eski sürücü güvenli modda DDU ile silinir, yeni NVIDIA veya AMD sürücüsü kurulur. Monitör en yüksek yenileme hızına alınır. |
| Güç | Performans odaklı güç planı ve Timer Resolution hizmeti kurulur. Uyku, hızlı başlatma, USB ve PCIe güç tasarrufu kapatılır. |
| Oyun | Oyun Modu ve GPU zamanlaması (HAGS) açılır. Oyun kaydı, fare ivmesi ve bellek sıkıştırma kapatılır. |
| Windows | Copilot, Widget'lar, OneDrive ve hazır gelen gereksiz uygulamalar kaldırılır. Telemetri, reklamlar, öneriler ve bildirimler kapatılır. |
| Görünüm | Koyu tema, siyah masaüstü, %100 ekran ölçeği. |
| Güvenlik | BitLocker, Sistem Geri Yükleme ve SmartScreen kapatılır. Defender'ın gerçek zamanlı koruması ve FACEIT'in istediği güvenlik özellikleri açık kalır. |
| Ağ | Dosya paylaşımı kapatılır. Yalnız IPv4 açık kalır, Xbox & Store modunda IPv6 da açıktır. |
| Disk | Yazma önbelleğinin diske boşaltılması kapatılır: elektrik kesilirse veri kaybolabilir. Otomatik bakım kapatılır. |

## Uygulama

Kurulumdan sonra Başlat menüsüne **cullewie** eklenir:

| Sayfa | İçerik |
|---|---|
| **Sistem** | Donanım ve kurulumun yaptığı ayarların şu anki hali |
| **Ekran** | NVIDIA ekran kartında ölçekleme, parlaklık, kontrast, gama ve dijital canlılık. Onaylanmayan ölçekleme kendiliğinden geri döner. |
| **Kayıtlar** | Önceki kurulumların adımları ve sonuçları |

## İletişim ve lisans

Sorun bildirmek için [issue aç](https://github.com/cullewie/cullewie-s-progress/issues) veya X'ten yaz: [@cullewie](https://x.com/cullewie). Lisans: [MIT](LICENSE).
