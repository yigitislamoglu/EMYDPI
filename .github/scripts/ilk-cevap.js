'use strict';
// Yeni kayıtta bilinen bir sorunu arar, bulursa tek bir yorum yazar. Emin değilse hiçbir şey yazmaz.
// Kayıt metni yalnızca aranır: yoruma, komuta veya koda hiçbir parçası girmez.
const { readFileSync } = require('node:fs');

const BELGE = 'https://github.com/yigitislamoglu/EMYDPI/blob/main/';
const SORUN = BELGE + 'docs/SORUN-COZME.md';
const ISARET = '<!-- emydpi-ilk-cevap -->';
const EN_COK_CEVAP = 3;
const EN_COK_HARF = 30000;

// "Güncellemede KALIYOR" -> "guncellemede kaliyor"
function sadelestir(metin) {
  return String(metin || '').slice(0, EN_COK_HARF).replace(/\r/g, '')
    .toLocaleLowerCase('tr').normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/ı/g, 'i')
    .replace(/[’`´]/g, "'");
}

// Yapıştırılan rapor her sorunun kelimelerini içerir (hosts, 443, antivirüs adı).
// Bu yüzden kişinin yazdığı ile rapor satırları ayrı aranır.
const RAPOR_SATIRI = /^\s*(?:\[[+!i\-]\]|\d{1,2}:\d{2}(?::\d{2})?\b|(?:tarih|windows|android|antivirus|yontem ayari|yerel saat)\s*[:·]|emydpi [\d.]+\S* .*(?:raporu|tanisi)|# )/;

function ayir(baslik, govde) {
  const kisi = [sadelestir(baslik)];
  const rapor = [];
  for (const satir of sadelestir(govde).split('\n')) {
    if (RAPOR_SATIRI.test(satir)) rapor.push(satir);
    else if (!/^\s*#{2,6}\s/.test(satir) && satir.trim() !== '_no response_') kisi.push(satir);
  }
  return { kisi: kisi.join('\n'), rapor: rapor.join('\n'), hepsi: kisi.concat(rapor).join('\n') };
}

function platform({ kisi, rapor }) {
  if (/^\s*android\s*$/m.test(kisi) || /\(android\)|^\s*android:/m.test(rapor)) return 'android';
  if (/^\s*linux\s*$/m.test(kisi)) return 'linux';
  if (/^\s*macos\s*$/m.test(kisi)) return 'macos';
  return 'windows';
}

const DERT = /acilm|baglanm|baglanti|calism|sorun|olmuyor|olmadi|giremi|girilmi|kopuyor|hata|takil|kaliyor/;

// Sıra önemlidir: önce nedeni en belli olanlar.
const KURALLAR = [
  {
    id: 'port443', windows: true,
    ara: (m) => /443[^\n]{0,40}(?:dolu|mesgul|kullaniliyor|kullanimda|baska bir program|kullanan program)/.test(m.hepsi),
    baslik: '443 portu dolu',
    cozum: 'Portu kullanan programı (çoğu zaman XAMPP/Apache, IIS veya VMware) kapat, EMYDPI\'de **Kur** ya da **Onar**\'a bas, sonra programı yeniden aç.',
    link: SORUN + '#443-portu-dolu',
  },
  {
    id: 'hosts', windows: true,
    ara: (m) => /hosts dosyasina yazilamadi|hosts dosyasinda eski kayit/.test(m.hepsi)
      || /\bhosts?\b[^\n]{0,60}(?:yazilam|yazam|yazmiyor|erisim|engel|izin|eski kayit|degistirilem|silinm)/.test(m.kisi),
    baslik: 'hosts dosyasına yazılamıyor',
    cozum: 'Bir güvenlik programı dosyayı koruyor olabilir. Bir kez **Onar**\'a bas. Uyarı kalırsa antivirüsünün raporlarında `hosts` engeline bak ve yalnızca o işleme izin ver. Antivirüsünü kapatma.',
    link: SORUN + '#hosts',
  },
  {
    id: 'cakisma', windows: true,
    ara: (m) => /cakisan program:/.test(m.rapor) || /goodb[yd][a-z]* ?d[a-z]*pi?\b|\bzapret\b|\bwinws\b|splitwire|spoofdpi|byedpi/.test(m.kisi),
    baslik: 'Başka bir DPI aracı',
    cozum: 'GoodbyeDPI, zapret ve benzerleri EMYDPI ile aynı anda çalışamaz. Kuruluysa önce onu kaldır, sonra EMYDPI\'de **Onar**\'a bas.',
    link: SORUN + '#goodbyedpi-zapret-splitwire',
  },
  {
    id: 'antivirus', windows: true,
    ara: (m) => /\btrojan|kaspersky/.test(m.kisi)
      || /(?:antivirus|defender|virus)[^\n]{0,60}(?:uyari|sildi|siliyor|engel|karantina|tehdit|buldu|diyor|izin verm)/.test(m.kisi),
    baslik: 'Antivirüs uyarısı',
    cozum: 'Antivirüsünü kapatma. Önce uyarıdaki **Konum** satırına bak ve dosyanın gerçekten bizim olduğunu SHA-256 değeriyle kontrol et.',
    link: SORUN + '#antivirüs-uyarısı',
  },
  {
    id: 'discord', windows: true,
    ara: (m) => /checking for updates?|update failed/.test(m.kisi)
      || (/discord/.test(m.kisi) && /guncelle[^\n]{0,40}(?:takil|kaliyor|kaldi|donuyor|ekran|hata|gecmi|olmuyor|basarisiz)|starting[^\n]{0,20}(?:ekran|kal|takil)/.test(m.kisi))
      || (/tarayici[^\n]{0,30}acili[^\n]{0,40}uygulama[^\n]{0,15}acilm|uygulama[^\n]{0,15}acilm[^\n]{0,40}tarayici[^\n]{0,30}acili/.test(m.kisi) && /discord/.test(m.kisi))
      || /updates\.discord\.com[^\n]{0,30}(?:tls denemesi basarisiz|engeli asilamadi)|guncelleyici hata/.test(m.rapor),
    baslik: 'Discord güncellemede kalıyor',
    cozum: '**Ayarlar → Genel → Discord güncelleme köprüsü** açık olsun, sonra **Ayarlar → Bakım → Discord\'u onar**\'a bas. İlk güncelleme birkaç dakika sürebilir.',
    link: SORUN + '#discord-güncellemede-kalıyor',
  },
  {
    id: 'vodafone', windows: true,
    ara: (m) => /\bvodafone\b(?!\s+degil)/.test(m.kisi) && DERT.test(m.kisi),
    baslik: 'Vodafone',
    cozum: '**Ayarlar → Yöntem** bölümünde **Otomatik** seçili olsun, **Bağlantı testi**\'ni çalıştır, ardından **Discord\'u onar**\'a bas. Her Vodafone hattında çalıştığını henüz söyleyemiyoruz, sonucu yazarsan çok işimize yarar.',
    link: SORUN + '#vodafone',
  },
  {
    id: 'kurulum', windows: true,
    ara: (m) => /son kurulum hatasi:/.test(m.rapor)
      || /kurulum[^\n]{0,40}(?:tamamlanm|yarim|hata|basarisiz|olmuyor|bitmi)|kurulmuyor|kuramiyorum|kuramadim|kurulamadi/.test(m.kisi),
    baslik: 'Kurulum tamamlanmadı',
    cozum: 'Panel nedenini ekranda yazar, rehberdeki tabloda karşılığını bulabilirsin. Giderdikten sonra **Kur** ya da **Onar**\'a bas. Olmazsa ekrandaki mesajı buraya yaz.',
    link: SORUN + '#kurulum-tamamlanmadı',
  },
  {
    id: 'oyun', windows: false,
    ara: (m) => /\budp\b|\brtc\b|\bping/.test(m.kisi)
      || /\b(?:oyun(?:da|dan|a|u|lar[a-z]*)?|roblox[a-z']*|ses(?:e|i|li|te)?|serverdan|sunucudan)\b[^\n]{0,50}(?:kopuyor|koptu|kopma|atiyor|atti\b|dusuyor|baglanm|baglantisi kesil|kesiliyor|giremi|girmiyor|duyulm)/.test(m.kisi),
    baslik: 'Oyun içi bağlantı ve ses',
    cozum: 'EMYDPI giriş, site ve menü bağlantılarını açar. Oyunun kendi bağlantısı ve Discord\'un sesi (UDP) içinden geçmez, doğrudan gider. Aynı şey EMYDPI kapalıyken de oluyor mu, buraya yazar mısın?',
    link: SORUN + '#ping-yükseldi',
  },
  {
    id: 'evmodu', windows: false,
    ara: (m) => /\biphone|\bipad\b|\bios\b|\bps ?[45]\b|playstation|\bxbox|\bkonsol(?:da|dan|um|umda|u|lar|lara|larda)?\b(?!\s*(?:pencere|ekran|cikti))|televizyon|\b(?:smart|akilli) tv/.test(m.kisi),
    baslik: 'iPhone, konsol ve TV',
    cozum: 'Bu cihazlara EMYDPI kurulmaz. Aynı evdeki Windows bilgisayarın **Ev Modu** ile onlara geçit olabilir (3.0.0 ve sonrası). Bilgisayar açık kalmalı ve ev dışında çalışmaz.',
    link: BELGE + 'docs/EV-MODU.md',
  },
  {
    id: 'guncelleme', windows: true,
    ara: (m) => /nasil guncelle|guncelleme(?:yi|si)? (?:nasil|ne zaman|gelsin|gelecek|gelir|istiyor|cikar|at(?:in|ar))|(?:yeni surum|guncelleme)[^\n]{0,20}ne zaman|guncellemeleri otomatik|otomatik guncelle/.test(m.kisi),
    baslik: 'Güncelleme',
    cozum: 'Yeni sürüm çıkınca panelin üstünde bir düğme belirir, **Şimdi güncelle** demen yeter. 2.8.0 veya daha eskisini kullanıyorsan bir kereliğine yeni **EMYDPI.zip** dosyasını ayrı bir klasöre çıkarıp **EMYDPI.bat** içinden **Güncelle**\'ye bas.',
    link: BELGE + 'docs/KURULUM.md#sonrasında',
  },
];

// Panel düğmeleri yalnızca Windows'ta var. Diğer platformlarda kendi rehberine yönlendir.
const PLATFORM_CEVABI = {
  android: { id: 'android', baslik: 'Android', cozum: 'Telefonda en sık görülen sorunların çözümü bu sayfada. Bağlantı testini çalıştırıp sonucu buraya eklersen daha hızlı bakabiliriz.', link: BELGE + 'android/KURULUM.md#sorun-mu-var' },
  linux: { id: 'linux', baslik: 'Linux', cozum: 'Ekranda gördüğün mesajın karşılığını bu tabloda bulabilirsin. Olmazsa `./emydpi.sh test` çıktısını buraya ekle.', link: SORUN + '#linux' },
  macos: { id: 'macos', baslik: 'macOS', cozum: 'macOS sürümü beta. Ekranda gördüğün mesajın karşılığını bu tabloda bulabilirsin.', link: SORUN + '#macos' },
};

/** Kayda uyan cevaplar. Hiçbiri uymuyorsa boş liste. */
function eslestir(baslik, govde) {
  const m = ayir(baslik, govde);
  let bulunan = KURALLAR.filter((k) => k.ara(m));
  const var_ = (id) => bulunan.some((k) => k.id === id);
  // Asıl neden belliyken genel cevabı ekleme.
  if (['port443', 'hosts', 'cakisma', 'antivirus'].some(var_)) bulunan = bulunan.filter((k) => k.id !== 'kurulum');
  if (var_('hosts')) bulunan = bulunan.filter((k) => k.id !== 'antivirus');
  if (var_('discord')) bulunan = bulunan.filter((k) => k.id !== 'guncelleme');

  const p = platform(m);
  if (p !== 'windows' && bulunan.some((k) => k.windows)) {
    bulunan = [PLATFORM_CEVABI[p], ...bulunan.filter((k) => !k.windows)];
  }
  return bulunan.slice(0, EN_COK_CEVAP).map(({ id, baslik: b, cozum, link }) => ({ id, baslik: b, cozum, link }));
}

function yorumMetni(cevaplar) {
  return [
    ISARET,
    'Merhaba, yazdığın için teşekkürler. Bu **otomatik bir ilk cevap**. Kaydını bir insan da okuyacak.',
    '',
    cevaplar.length > 1 ? 'Yazdıkların bilinen şu sorunlara benziyor:' : 'Yazdıkların bilinen şu soruna benziyor:',
    '',
    ...cevaplar.map((c) => `- **${c.baslik}:** ${c.cozum} [Adımlar](${c.link})`),
    '',
    'İşe yaradıysa ya da konu bu değilse buraya yazman yeterli. Şifre, hesap bilgisi veya ham günlük paylaşma.',
  ].join('\n');
}

async function calistir() {
  const { GITHUB_EVENT_PATH, GITHUB_API_URL, GITHUB_REPOSITORY, GH_TOKEN } = process.env;
  const { issue } = JSON.parse(readFileSync(GITHUB_EVENT_PATH, 'utf8'));
  const cevaplar = eslestir(issue.title, issue.body);
  if (!cevaplar.length) { console.log('Bilinen bir sorun bulunmadı, yorum yazılmadı.'); return; }

  const adres = `${GITHUB_API_URL}/repos/${GITHUB_REPOSITORY}/issues/${Number(issue.number)}/comments`;
  const headers = { authorization: `Bearer ${GH_TOKEN}`, accept: 'application/vnd.github+json', 'content-type': 'application/json' };
  // İş yeniden çalıştırılırsa ikinci yorum yazma.
  const eski = await fetch(`${adres}?per_page=100`, { headers });
  if (!eski.ok) throw new Error(`Yorumlar okunamadı: ${eski.status}`);
  if ((await eski.json()).some((y) => y.user?.type === 'Bot' && y.body?.includes(ISARET))) { console.log('İlk cevap zaten yazılmış.'); return; }

  const sonuc = await fetch(adres, { method: 'POST', headers, body: JSON.stringify({ body: yorumMetni(cevaplar) }) });
  if (!sonuc.ok) throw new Error(`Yorum yazılamadı: ${sonuc.status}`);
  console.log(`Yazılan cevaplar: ${cevaplar.map((c) => c.id).join(', ')}`);
}

module.exports = { eslestir, yorumMetni, KURALLAR, PLATFORM_CEVABI };
if (require.main === module) calistir().catch((e) => { console.error(e.message); process.exitCode = 1; });
