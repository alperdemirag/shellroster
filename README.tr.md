# ShellRoster for Codex CLI

[English](README.md) · [Français](README.fr.md) · [Español](README.es.md) · [简体中文](README.zh-CN.md) · [日本語](README.ja.md) · **Türkçe**

**Her terminalde kullanacağın Codex hesabını seç.** `codex` yaz, ok tuşlarıyla kayıtlı hesabına gel ve Enter’a bas. Başka bir proje için yeni sekme açıp farklı bir hesap seçebilirsin. İlk sekmedeki oturumun devam eder.

![Üç örnek hesabın haftalık kalan kotalarını ve yerel sıfırlanma saatlerini gösteren ShellRoster menüsü](assets/terminal.svg)

*Görseldeki veriler örnektir. Menü İngilizcedir. ShellRoster, [OpenAI Codex CLI](https://developers.openai.com/codex/cli/) için geliştirilen bağımsız bir projedir.*

## Kurulum

Codex CLI’ı kullanacağın terminale kur. `codex --version` ve `codex login status` komutlarıyla kurulumunu ve oturumunu kontrol et. Gerekiyorsa ShellRoster’ı kurmadan önce bir kez `codex login` çalıştır. Depoyu ZIP olarak indir, arşivi aç ve bu README’nin bulunduğu klasörde bir terminal aç.

Mac’te menüyü kullanmadan veya Windows’ta ortak çalışmayı açmadan önce `codex --help` çıktısında `--no-daemon` seçeneğini kontrol et.

### macOS · zsh

[ShellRoster.zsh](macos/ShellRoster.zsh) dosyasını incele. Ardından etkileşimli bir zsh oturumunda çalıştır.

```zsh
source ./macos/ShellRoster.zsh
codex
```

Kurulum, sistemdeki Perl’i kullanır. Menüyü `~/.codex-menu.zsh` dosyasına kaydeder ve zsh başlangıç dosyana bir satır ekler. Deneysel ortak `/resume` görünümü için Python 3.9 veya üzeri gerekir.

### Windows · PowerShell

Windows’a kurulmuş Codex CLI ile Windows PowerShell 5.1 veya PowerShell 7 kullan. [ShellRoster.ps1](windows/ShellRoster.ps1) dosyasını incele. Windows doğruladığın dosyayı engelliyorsa yalnızca o dosya için `Unblock-File -LiteralPath .\windows\ShellRoster.ps1` çalıştır.

```powershell
& .\windows\ShellRoster.ps1 -Mode Check
& .\windows\ShellRoster.ps1
codex
```

Menü, kullandığın PowerShell uygulamasındaki kullanıcı profiline eklenir. Windows’ta yedekleme, tanılama ve ortak çalışma için Python 3.11 veya üzeri gerekir. WSL ayrı bir ortamdır.

## Menü kullanımı

| Tuş | İşlem |
| --- | --- |
| ↑ / ↓ · Enter | Hesap veya işlem seç ve aç |
| E · Enter | Codex’in açtığı tarayıcıdan yeni hesap ekle |
| S · Enter | En az iki hesap görünüyorsa sıralamayı değiştir |
| R · Enter | Kalan kotayı ve yerel sıfırlanma saatlerini yenile |
| G · Enter | Tüm proje klasörlerindeki geçmişe göz at |
| O · Enter | Ortak geçmiş listesini aç. Windows’ta önce ortak çalışmayı etkinleştir |
| Esc | Menüden çık veya taşımayı iptal et |

**Dördüncü hesabı ikinci sıraya taşımak için** **Reorder** seçeneğini aç. Dördüncü hesaba gel, Enter’a bas, iki sıra yukarı çık ve tekrar Enter’a bas. Yeni sıra 1, 4, 2, 3 olur. Ana profilin konumu `~/.codex` olarak kalır.

Menü yalnızca Codex’in bildirdiği kota dönemlerini gösterir. Yenileme güncel değerleri okur. Oturumu açık tutmak için `/exit` kullan. `/logout` aynı profille çalışan diğer sekmeleri de etkileyebilir.

## İsteğe bağlı ortak geçmiş · deneysel

Başlangıçta her profilin geçmişi ayrıdır. Kişisel hesabınla iş hesabın arasında veri paylaşma yetkin yoksa bu düzeni koru. Ortak çalışma, sonradan eklenenler dahil bu bilgisayardaki yerel profilleri kapsar. Mac ve Windows arasında eşitleme yapmaz.

> [!WARNING]
> Başka bir hesapla konuşmaya devam edersen önceki içerikler o hesap üzerinden işlenebilir. Konuşmalar, arşiv, yerel veritabanları, beceriler ve eklenti önbelleği ortak kullanılır. Paylaşılan bir dosyayı düzenlemek veya silmek tüm bağlı profilleri etkileyebilir. Giriş bilgileri ve MCP bağlantı ayarları ayrı kalır.

İkinci hesabını ekle. Açık Codex oturumlarını `/exit` ile kapatıp terminale dön. Komutun göstereceği kapsamı kontrol et ve onaylıyorsan `Y` yazıp Enter’a bas. Profil klasörleri bağlanmadan önce yerel konuşmalar ve belirli veritabanları yedeklenir.

```shell
codex profiles share
codex profiles status
```

`codex` yazıp hesabını seç. Codex içinde `/resume` kullan. Aradığın konuşma görünmüyorsa klasör ve arşiv filtrelerini kontrol et. Aynı konuşmayı başka yerde açmadan önce ilk oturumu kapat. Yerleşik liste çalışmazsa `codex profiles history` komutunu dene. Eklenti veya terminal sorunu yaşarsan `codex profiles plain` ile yerel bağlantıyı kullanmadan başlat.

## Bakım

| Komut | İşlev |
| --- | --- |
| `codex profiles help` | Platforma uygun komutları gösterir |
| `codex profiles status` | Profil ve paylaşım durumunu gösterir |
| `codex profiles backup` | Yerel konuşma yedeği oluşturur ve kontrol eder |
| `codex profiles diagnose` · `codex profiles compare` | Desteklenen profil farklarını gösterir |
| `codex profiles unshare` | Özgün profil klasörlerini geri getirir. Ortak dönemdeki konuşmalar ana profilde kalır |

Güncellemek için yeni dosyaları incele ve kendi platformunun kurulum adımlarını tekrarla. Menüyü kaldırmadan önce ortak çalışmayı kapat. Mac’te zsh başlangıç dosyandaki `source "$HOME/.codex-menu.zsh"` satırını silip yeni terminal aç. Windows’ta arşivi açtığın klasörde `& .\windows\ShellRoster.ps1 -Mode Remove` çalıştır. İki işlem de hesap verilerini korur.

Ayarları değiştirmeden önce [platform notlarını](docs/behavior.md) incele. Hata bildirirken [gizlilik kontrol listesini](SECURITY.md) kullan. [Testler ve katkılar](CONTRIBUTING.md) · Henüz lisans eklenmedi.
