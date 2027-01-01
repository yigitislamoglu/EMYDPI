'use strict';
// Açık sekmenin site adını gösterir ve emydpi://add/<site> adresini açar.
// Eklenti kendisi hiçbir şey eklemez: EMYDPI paneli açılır ve onay ister. Hiçbir yere veri göndermez.

// emydpi.ps1 içindeki $ServiceZones ve $PublicSuffixes ile aynı olmalı.
const HAZIR = {
  Discord: ['discord.com', 'discord.gg', 'discord.media', 'discord.co', 'discord.new', 'discord.gift',
    'discord.dev', 'discordapp.com', 'discordapp.net', 'discordcdn.com'],
  Roblox: ['roblox.com', 'ro.blox.com'],
  Wattpad: ['wattpad.com'],
};
const GENEL_EKLER = ['com.tr', 'net.tr', 'org.tr', 'gov.tr', 'edu.tr', 'k12.tr', 'av.tr', 'bel.tr', 'gen.tr', 'web.tr', 'name.tr',
  'info.tr', 'tv.tr', 'biz.tr', 'pol.tr', 'tsk.tr', 'dr.tr', 'bbs.tr', 'tel.tr', 'co.uk', 'org.uk', 'ac.uk',
  'gov.uk', 'com.au', 'co.jp', 'com.br', 'co.in', 'com.cn', 'co.kr', 'com.mx', 'co.za', 'com.ru'];
const SITE = /^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+([a-z]{2,63}|xn--[a-z0-9-]{1,59})$/;

/** Sekme adresini inceler: { tur: 'site' | 'hazir' | 'sayfa' | 'ip' | 'gecersiz', site?, servis? } */
function incele(adres) {
  let url;
  try { url = new URL(adres); } catch { return { tur: 'sayfa' }; }
  if (url.protocol !== 'https:' && url.protocol !== 'http:') return { tur: 'sayfa' };
  const ad = url.hostname.toLowerCase().replace(/\.$/, '');
  if (ad.startsWith('[') || /^\d{1,3}(\.\d{1,3}){3}$/.test(ad)) return { tur: 'ip' };
  const site = ad.replace(/^www\./, '');
  for (const [servis, adlar] of Object.entries(HAZIR)) {
    if (adlar.some((a) => site === a || site.endsWith(`.${a}`))) return { tur: 'hazir', site, servis };
  }
  const ustAd = Object.values(HAZIR).flat().some((a) => a.endsWith(`.${site}`));
  if (site.length > 253 || !SITE.test(site) || GENEL_EKLER.includes(site) || ustAd) return { tur: 'gecersiz' };
  return { tur: 'site', site };
}

function mesaj({ tur, servis }) {
  switch (tur) {
    case 'site': return 'EMYDPI paneli açılır ve eklemeden önce sana sorar.';
    case 'hazir': return `Bunu eklemene gerek yok, EMYDPI ${servis} için zaten hazır. Açılmıyorsa paneldeki Durum sayfasında ${servis} açık mı bak.`;
    case 'ip': return 'Bu adres bir sayı (IP). EMYDPI yalnızca adı olan siteleri ekler.';
    case 'gecersiz': return 'Bu adres EMYDPI\'ye eklenemez.';
    default: return 'Önce eklemek istediğin siteyi aç, sonra bu simgeye yeniden bas.';
  }
}

async function baslat() {
  const bul = (id) => document.getElementById(id);
  const [sekme] = await chrome.tabs.query({ active: true, currentWindow: true });
  // Site açılmadıysa sekme hâlâ yüklenmeye çalışıyor olabilir, o zaman adres pendingUrl içindedir.
  const sonuc = incele(sekme?.url && sekme.url !== 'about:blank' ? sekme.url : sekme?.pendingUrl);
  if (sonuc.site) { bul('site').textContent = sonuc.site; bul('site').hidden = false; }
  bul('mesaj').textContent = mesaj(sonuc);
  if (sonuc.tur !== 'site') return;
  bul('ekle').hidden = false;
  bul('ipucu').hidden = false;
  bul('ekle').addEventListener('click', () => {
    bul('mesaj').textContent = 'Tarayıcı sorarsa EMYDPI\'yi açmasına izin ver.';
    chrome.tabs.update(sekme.id, { url: `emydpi://add/${sonuc.site}` });
  });
}

if (typeof module !== 'undefined') module.exports = { incele, mesaj, HAZIR, GENEL_EKLER };
else baslat();
