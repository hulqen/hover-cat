// Ramen runt videon i Hover Cat.
//
// hc.sattRam(paket | null, basURL) ritar ramen eller tar bort den. `paket` är ram.json
// (RamPaket i Ramar.swift) och `basURL` är mappen som bildfilerna ligger i (hcres://app/ramar/<motiv>/).
// hc.figurGrans är den minsta kortsidan där figurerna visas. Appen sätter den från Geometri.swift.
//
// Videon (#video) ligger `kant` punkter in. Kanten växer med rutan (skaladKant, samma formel som i Ramar.swift). Höljet är en div med border-image, och dess kant
// är `kant + overlapp` bred, så att höljet går `overlapp` punkter in över videon och ingen skarv syns.
// Har paketet `oppning` blir bildkanten (border-image-width) större än så, se `bildkant`.
// Allt i ramen har pointer-events:none, så klick går igenom till videon. Alla mått är hela punkter.
//
// Överhäng: med `overhang` i paketet är fönstret större än höljet med en osynlig marginal på varje sida.
// Höljet ritas marginalen in från fönstrets kant, och figurerna får sticka ut i marginalen. Sidan är
// genomskinlig utanför höljet. `utstick` är hur långt höljesbilden själv når ut i marginalen.
(function () {
  const hc = (window.hc = window.hc || {});
  let paket = null;
  let bas = '';
  const px = (n) => Math.round(n) + 'px';

  function iHelskarm() {
    return !!(document.fullscreenElement || document.webkitFullscreenElement);
  }

  // Samma formel som figurYta i Ramar.swift: den del av figuren som ligger över videon,
  // i videons koordinater med origo uppe till vänster. `langd` är figurens mått längs kanten.
  function figurYta(f, vb, vh) {
    const kortsida = Math.min(vb, vh);
    const langd = Math.round(Math.min(Math.max(f.bredd * kortsida, f.minBredd), f.maxBredd));
    // Kortsidan begränsad som längden: enheten för djupet (och för x, y med enhet "kortsida").
    const enhet = f.bredd > 0 ? langd / f.bredd : kortsida;
    // Djupet är inskjut × kortsidan, skalat som längden (som alltså kan ha stannat vid en gräns).
    const djup = Math.round(f.inskjut * enhet);
    const ks = f.enhet === 'kortsida';
    const ex = ks ? enhet : vb, ey = ks ? enhet : vh;
    const a = f.ankare;
    if (a.startsWith('topp') || a.startsWith('botten')) {
      let x;
      if (a.endsWith('-vanster')) x = Math.round(f.x * ex);
      else if (a.endsWith('-hoger')) x = vb - Math.round(f.x * ex) - langd;
      else x = Math.round(vb / 2 + f.x * ex - langd / 2);
      return { x, y: a.startsWith('topp') ? 0 : vh - djup, langd, djup, led: 'vagrat' };
    }
    if (a === 'vanster' || a === 'hoger' || a === 'vanster-topp' || a === 'hoger-topp') {
      const y = a.endsWith('-topp') ? Math.round(f.y * ey) : Math.round(vh / 2 + f.y * ey - langd / 2);
      return { x: a.startsWith('vanster') ? 0 : vb - djup, y, langd, djup, led: 'lodratt' };
    }
    return null;
  }

  // Samma formel som holjesBildkant i Ramar.swift: höljesbildens kant (border-image-width) i
  // ordningen topp, höger, botten, vänster. Med `oppning` hamnar bildens öppning `kant + overlapp` in,
  // och hörnbitarna blir större än kanten, så att hörnens dekor följer med.
  function bildkant(p, kant, utstick) {
    const o = Math.round(p.overlapp);
    return ['topp', 'hoger', 'botten', 'vanster'].map((sida) => {
      const bredd = Math.round(kant[sida]) + o + Math.round(utstick[sida]);
      const opp = p.oppning && p.oppning[sida];
      return opp > 0 ? Math.round(bredd * Math.round(p.slice[sida]) / opp) : bredd;
    });
  }

  // Samma formler som skaladKant i Ramar.swift. Kanten är ram.json:s kant vid kortsidan
  // `skala.kortsida` och växer med videons kortsida, inom `minsta`–`storsta` gånger.
  // Från fönstret räknas videon fram i fyra steg, precis som i appen, så att båda får samma kant.
  // Swift rundar x.5 uppåt för positiva tal, liksom Math.round.
  const INGEN = { topp: 0, vanster: 0, botten: 0, hoger: 0 };

  function skalad(kant, p, vb, vh) {
    const s = p.skala;
    if (!kant) return INGEN;
    if (!s || !(s.kortsida > 0)) return kant;
    const faktor = Math.min(Math.max(Math.min(vb, vh) / s.kortsida, s.minsta), s.storsta);
    const k = {};
    for (const sida of ['topp', 'vanster', 'botten', 'hoger']) k[sida] = Math.round(kant[sida] * faktor);
    return k;
  }

  // Samma sökning som skaladRam i Ramar.swift: kanten bestäms av videons kortsida. Först en uppskattning
  // i fyra steg, sedan den kortsida närmast uppskattningen där videon som blir över har den kortsidan.
  function skaladRam(p, B, H) {
    const rest = (k, m) => [B - k.vanster - k.hoger - m.vanster - m.hoger, H - k.topp - k.botten - m.topp - m.botten];
    let k = p.kant, m = p.overhang || INGEN;
    for (let i = 0; i < 4; i++) {
      const [vb, vh] = rest(k, m);
      k = skalad(p.kant, p, vb, vh);
      m = skalad(p.overhang, p, vb, vh);
    }
    const [ub, uh] = rest(k, m);
    const s0 = Math.round(Math.min(ub, uh));
    for (let d = 0; d <= 60; d++) {
      for (const s of d === 0 ? [s0] : [s0 + d, s0 - d]) {
        if (s <= 0) continue;
        const pk = skalad(p.kant, p, s, s), pm = skalad(p.overhang, p, s, s);
        const [vb, vh] = rest(pk, pm);
        if (Math.round(Math.min(vb, vh)) === s) return { k: pk, m: pm };
      }
    }
    return { k, m };
  }
  hc.skaladKant = (p, B, H) => skaladRam(p, B, H).k;
  hc.skaladRam = skaladRam;

  function element(id, tagg, forelder) {
    let e = document.getElementById(id);
    if (!e) {
      e = document.createElement(tagg);
      e.id = id;
      (forelder || document.body).appendChild(e);
    }
    return e;
  }

  function taBort(id) {
    const e = document.getElementById(id);
    if (e) e.remove();
  }

  // Videon följer fönstret med CSS (calc mot 100 %), precis som höljet (inset 0). Då kan
  // ett resize-anrop som kommer sent aldrig öppna en glipa mellan video och hölje.
  // En iframe sträcks inte av left+right, så bredd och höjd räknas med calc.
  function placeraVideo(v, k) {
    v.style.left = px(k.vanster);
    v.style.top = px(k.topp);
    v.style.background = '#000';
    v.style.width = 'calc(100% - ' + px(k.vanster + k.hoger) + ')';
    v.style.height = 'calc(100% - ' + px(k.topp + k.botten) + ')';
  }

  // Utan ram (och i helskärm) gäller sidans egen CSS för #video igen.
  function rensaVideo(v) {
    for (const p of ['left', 'top', 'width', 'height', 'background']) v.style.removeProperty(p);
  }

  function rita() {
    const video = document.getElementById('video');
    const B = Math.round(window.innerWidth);
    const H = Math.round(window.innerHeight);
    const helskarm = iHelskarm();
    document.documentElement.classList.toggle('hc-helskarm', helskarm);

    if (!paket || helskarm) {
      if (video) rensaVideo(video);
      return;
    }

    const { k, m } = skaladRam(paket, B, H);
    const kt = Math.round(k.topp), kv = Math.round(k.vanster), kb = Math.round(k.botten), kh = Math.round(k.hoger);
    const mt = Math.round(m.topp), mv = Math.round(m.vanster), mb = Math.round(m.botten), mh = Math.round(m.hoger);
    const vb = B - kv - kh - mv - mh;
    const vh = H - kt - kb - mt - mb;
    // Videons läge i fönstret: marginalen plus ramens kant.
    const ox = mv + kv, oy = mt + kt;
    if (video) placeraVideo(video, { topp: oy, vanster: ox, botten: mb + kb, hoger: mh + kh });

    const o = Math.round(paket.overlapp);
    // Höljesbilden börjar utsticket utanför höljets kant, alltså marginalen minus utsticket in.
    const u = skalad(paket.utstick, paket, vb, vh);
    const holje = element('hc-holje', 'div');
    holje.style.left = px(mv - u.vanster);
    holje.style.top = px(mt - u.topp);
    holje.style.right = px(mh - u.hoger);
    holje.style.bottom = px(mb - u.botten);
    holje.style.borderWidth = [kt + o + u.topp, kh + o + u.hoger, kb + o + u.botten, kv + o + u.vanster].map(px).join(' ');
    holje.style.borderImageSource = 'url("' + bas + paket.holje + '")';
    const s = paket.slice;
    holje.style.borderImageSlice = [s.topp, s.hoger, s.botten, s.vanster].map(Math.round).join(' ');
    holje.style.borderImageWidth = bildkant(paket, k, u).map(px).join(' ');

    const lager = element('hc-figurer', 'div');
    const grans = typeof hc.figurGrans === 'number' ? hc.figurGrans : Infinity;
    const visa = Math.min(vb, vh) >= grans;
    lager.style.display = visa ? '' : 'none';
    if (!visa) return;

    paket.figurer.forEach((f, i) => {
      const img = element('hc-figur-' + i, 'img', lager);
      const src = bas + f.bild;
      if (img.getAttribute('src') !== src) img.setAttribute('src', src);
      img.alt = '';
      const y = figurYta(f, vb, vh);
      if (!y) { img.style.display = 'none'; return; }
      img.style.display = '';
      // Bildens inre kant hamnar `djup` punkter in i videon. Resten av bilden ligger i ramen.
      for (const p of ['left', 'right', 'top', 'bottom', 'width', 'height']) img.style[p] = '';
      if (y.led === 'vagrat') {
        img.style.width = px(y.langd);
        img.style.height = 'auto';
        img.style.left = px(ox + y.x);
        if (f.ankare.startsWith('topp')) img.style.bottom = px(H - (oy + y.djup));
        else img.style.top = px(oy + vh - y.djup);
      } else {
        img.style.height = px(y.langd);
        img.style.width = 'auto';
        img.style.top = px(oy + y.y);
        if (f.ankare.startsWith('vanster')) img.style.right = px(B - (ox + y.djup));
        else img.style.left = px(ox + vb - y.djup);
      }
    });
  }

  hc.sattRam = function (p, basURL) {
    paket = p || null;
    bas = basURL || '';
    taBort('hc-holje');
    taBort('hc-figurer');
    rita();
  };

  window.addEventListener('resize', rita);
  document.addEventListener('fullscreenchange', rita);
  document.addEventListener('webkitfullscreenchange', rita);
})();
