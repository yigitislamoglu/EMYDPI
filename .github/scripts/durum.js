'use strict';
// Gönüllü durum bildirimlerini sayar, docs/DURUM.md tablosunu yeniler ve bildirimleri teşekkürle kapatır.
// Sayfaya yalnızca aşağıdaki listelerdeki sabit metinler, sayılar ve tarih girer.
// Bir bildirimi saymamak için etiketini kaldır ya da kaydı "planlanmıyor" (not planned) olarak kapat.
const { readFileSync } = require('node:fs');

const ETIKET = 'durum-bildirimi';
const DOSYA = 'docs/DURUM.md';
const GUN = 60;
const BAS = '<!-- DURUM:BAS -->';
const SON = '<!-- DURUM:SON -->';
const ISARET = '<!-- emydpi-durum -->';

// durum-bildirimi.yml içindeki seçeneklerle aynı olmalı. Tablo da bu sırayı kullanır.
const OPERATORLER = [
  'Türk Telekom', 'Turkcell Superonline', 'Turkcell Superbox (4.5G / 5G)', 'Turkcell Mobil (4.5G / 5G)',
  'Vodafone Net (ev interneti)', 'Vodafone Mobil (4.5G / 5G)', 'Linyit', 'TurkNet', 'Kablonet (Türksat)',
  'Millenicom / Netspeed / Comnet', 'Başka bir operatör',
];
const PLATFORMLAR = ['Windows 11', 'Windows 10', 'Android', 'Linux', 'macOS', 'Ev Modu (konsol, TV, iPhone)'];
const ACILANLAR = ['Discord ve Roblox', 'Yalnızca Discord', 'Yalnızca Roblox', 'Hiçbiri'];
const SONUCLAR = ['Çalışıyor', 'Bazen çalışıyor', 'Çalışmıyor'];
const ALANLAR = { operator: ['Operatör', OPERATORLER], platform: ['Platform', PLATFORMLAR], acilan: ['Ne açılıyor?', ACILANLAR], sonuc: ['Sonuç', SONUCLAR] };

/** Form metnini okur. Bir alan eksik, çift ya da listede yoksa null döner. */
function ayristir(govde) {
  const bolumler = new Map();
  let ad = null;
  for (const ham of String(govde || '').split(/\r?\n/)) {
    const satir = ham.trim();
    if (satir.startsWith('### ')) {
      ad = satir.slice(4).trim();
      if (bolumler.has(ad)) return null;
      bolumler.set(ad, []);
    } else if (ad !== null && satir) bolumler.get(ad).push(satir);
  }
  const sonuc = {};
  for (const [alan, [baslik, izinli]] of Object.entries(ALANLAR)) {
    const deger = bolumler.get(baslik);
    if (!deger || deger.length !== 1) return null;
    const sira = izinli.indexOf(deger[0]);
    if (sira < 0) return null;
    sonuc[alan] = izinli[sira];
  }
  if (sonuc.acilan === 'Hiçbiri') sonuc.sonuc = 'Çalışmıyor';
  return sonuc;
}

function sayilir(kayit, simdi) {
  if (kayit.pull_request || !kayit.user?.id || kayit.user.type === 'Bot') return null;
  if (!(kayit.labels || []).some((e) => (e.name ?? e) === ETIKET)) return null;
  if (kayit.state === 'closed' && ['not_planned', 'duplicate'].includes(kayit.state_reason)) return null;
  const zaman = Date.parse(kayit.created_at);
  if (!Number.isFinite(zaman) || simdi - zaman > GUN * 864e5) return null;
  const secim = ayristir(kayit.body);
  return secim && { ...secim, zaman, no: Number(kayit.number), kisi: kayit.user.id };
}

/** Kişi başına operatör + platform için yalnızca en yeni bildirim sayılır. */
function topla(kayitlar, simdi = Date.now()) {
  const oylar = new Map();
  for (const kayit of kayitlar) {
    const oy = sayilir(kayit, simdi);
    if (!oy) continue;
    const anahtar = JSON.stringify([oy.kisi, oy.operator, oy.platform]);
    const eski = oylar.get(anahtar);
    if (!eski || oy.zaman > eski.zaman || (oy.zaman === eski.zaman && oy.no > eski.no)) oylar.set(anahtar, oy);
  }
  const satirlar = [];
  for (const operator of OPERATORLER) {
    for (const platform of PLATFORMLAR) {
      const grup = [...oylar.values()].filter((o) => o.operator === operator && o.platform === platform);
      if (!grup.length) continue;
      const say = (kosul) => grup.filter(kosul).length;
      const acan = (ad) => say((o) => o.sonuc !== 'Çalışmıyor' && (o.acilan === 'Discord ve Roblox' || o.acilan === `Yalnızca ${ad}`));
      satirlar.push({
        operator, platform,
        calisiyor: say((o) => o.sonuc === 'Çalışıyor'),
        bazen: say((o) => o.sonuc === 'Bazen çalışıyor'),
        calismiyor: say((o) => o.sonuc === 'Çalışmıyor'),
        discord: acan('Discord'), roblox: acan('Roblox'),
        son: new Date(Math.max(...grup.map((o) => o.zaman))).toISOString().slice(0, 10).split('-').reverse().join('.'),
      });
    }
  }
  return satirlar;
}

function tablo(satirlar) {
  if (!satirlar.length) return '_Henüz bildirim yok. İlk bildiren sen olabilirsin._';
  return [
    '| Operatör | Platform | Çalışıyor | Bazen | Çalışmıyor | Discord açılan | Roblox açılan | Son bildirim |',
    '| --- | --- | ---: | ---: | ---: | ---: | ---: | --- |',
    ...satirlar.map((s) => `| ${s.operator} | ${s.platform} | ${s.calisiyor} | ${s.bazen} | ${s.calismiyor} | ${s.discord} | ${s.roblox} | ${s.son} |`),
  ].join('\n');
}

/** İşaretlerin arasını değiştirir, sayfanın geri kalanına dokunmaz. */
function sayfayiYenile(sayfa, satirlar) {
  const bas = sayfa.indexOf(BAS);
  const son = sayfa.indexOf(SON);
  if (bas < 0 || son < bas || sayfa.indexOf(BAS, bas + 1) >= 0 || sayfa.indexOf(SON, son + 1) >= 0) throw new Error(`${DOSYA} içinde tablo işaretleri bulunamadı.`);
  return `${sayfa.slice(0, bas + BAS.length)}\n${tablo(satirlar)}\n${sayfa.slice(son)}`;
}

/** Kapatılacak kayıtlar. Yeniden açılan kayda dokunmaz: orada biri konuşmak istiyordur. */
function kapatilacaklar(kayitlar, simdi = Date.now()) {
  return kayitlar.filter((k) => k.state === 'open' && k.state_reason !== 'reopened' && sayilir(k, simdi));
}

const TESEKKUR = `${ISARET}\nTeşekkürler, bildirimin [durum sayfasına](https://github.com/yigitislamoglu/EMYDPI/blob/main/docs/DURUM.md) eklendi. Bu otomatik bir mesajdır ve kayıt kapatıldı.\n\nDurum değişirse yeni bir bildirim gönder, aynı operatör ve platform için en yenisi sayılır. Yardıma ihtiyacın varsa [Bağlantı sorunu bildir](https://github.com/yigitislamoglu/EMYDPI/issues/new?template=baglanti-sorunu.yml) formunu kullan.`;

async function calistir() {
  const { GITHUB_EVENT_PATH, GITHUB_API_URL, GITHUB_REPOSITORY, GH_TOKEN } = process.env;
  const kok = `${GITHUB_API_URL}/repos/${GITHUB_REPOSITORY}`;
  const api = async (yontem, yol, govde, izinli = []) => {
    const r = await fetch(kok + yol, {
      method: yontem,
      headers: { authorization: `Bearer ${GH_TOKEN}`, accept: 'application/vnd.github+json', 'content-type': 'application/json' },
      body: govde && JSON.stringify(govde),
    });
    if (!r.ok && !izinli.includes(r.status)) throw new Error(`${yontem} ${yol.split('?')[0]}: ${r.status}`);
    return { durum: r.status, veri: r.status === 204 ? null : await r.json() };
  };

  // Form yalnızca depoda bulunan etiketi ekleyebilir.
  if ((await api('GET', `/labels/${ETIKET}`, undefined, [404])).durum === 404) {
    await api('POST', '/labels', { name: ETIKET, color: '6E7681', description: 'Durum sayfası için gönüllü bildirim' });
    console.log('Etiket oluşturuldu.');
  }

  const simdi = Date.now();
  const kayitlar = new Map();
  const since = new Date(simdi - GUN * 864e5).toISOString();
  for (let sayfa = 1; ; sayfa++) {
    const { veri } = await api('GET', `/issues?labels=${ETIKET}&state=all&since=${since}&per_page=100&page=${sayfa}`);
    for (const k of veri) kayitlar.set(k.number, k);
    if (veri.length < 100) break;
  }
  // Yeni açılan kayıt listeye birkaç saniye geç düşebilir.
  const yeni = JSON.parse(readFileSync(GITHUB_EVENT_PATH, 'utf8')).issue;
  if (yeni && !kayitlar.has(yeni.number)) {
    const { veri } = await api('GET', `/issues/${Number(yeni.number)}`);
    kayitlar.set(veri.number, veri);
  }
  const hepsi = [...kayitlar.values()];

  const { veri: dosya } = await api('GET', `/contents/${DOSYA}`);
  const eski = Buffer.from(dosya.content, 'base64').toString('utf8');
  const yeniSayfa = sayfayiYenile(eski, topla(hepsi, simdi));
  if (yeniSayfa === eski) console.log('Tablo değişmedi.');
  else {
    // sha: dosya bu arada değiştiyse GitHub yazmayı reddeder, sonraki çalışma tamamlar.
    await api('PUT', `/contents/${DOSYA}`, { message: 'docs: durum tablosu yenilendi', content: Buffer.from(yeniSayfa, 'utf8').toString('base64'), sha: dosya.sha });
    console.log('Tablo yenilendi.');
  }

  // Sayfa yazıldıktan sonra kapat: hata olursa bildirim açık kalır ve sonraki çalışmada işlenir.
  for (const k of kapatilacaklar(hepsi, simdi)) {
    await api('PATCH', `/issues/${Number(k.number)}`, { state: 'closed', state_reason: 'completed' });
    await api('POST', `/issues/${Number(k.number)}/comments`, { body: TESEKKUR });
  }
}

module.exports = { ayristir, topla, tablo, sayfayiYenile, kapatilacaklar, OPERATORLER, PLATFORMLAR, ACILANLAR, SONUCLAR, ALANLAR };
if (require.main === module) calistir().catch((e) => { console.error(e.message); process.exitCode = 1; });
