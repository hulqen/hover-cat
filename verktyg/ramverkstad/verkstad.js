// Ramverkstaden: Johan placerar ramens figurer själv, och ser exakt det som Hover Cat visar.
//
// Scenen är en iframe (scen.html) som laddar web/ram.js och web/ram.css som vanliga skript. Iframen är
// lika stor som appens fönster (video + kant + marginal), så ram.js räknar precis som i appen.
// Verkstaden ändrar bara fälten i ram.json (bredd, x, y, inskjut, ankare, enhet, figurlistan) och låter
// ram.js rita om. Allt som visas kommer alltså ur datan, i varje storlek.
//
// Reglerna (regler nedan) är desamma som kontrolleraFigurer i Ramar.swift och testOverhangIAllaPaket i
// tester/RamTester.swift, med samma tal. Servern prövar filen en gång till innan den sparas.
(function () {
  'use strict';

  const LAGEN = {
    liten: { namn: 'Liten', vb: 480, vh: 270 },
    stor: { namn: 'Stor', vb: 1280, vh: 720 },
    staende: { namn: 'Stående', vb: 300, vh: 533 },
  };
  const SIDOR = ['topp', 'vanster', 'botten', 'hoger'];
  const MAX_UPPIFRAN = 0.12, MAX_FRAN_SIDAN = 0.10, FRI_NEDERST = 60, FRI_HORNET = 60, FIGURGRANS = 240;
  const REGELSTORLEKAR = [[480, 270], [1280, 720], [270, 480], [300, 533]];
  const FONSTERSTORLEKAR = [[480, 270], [1280, 720], [300, 533]];

  const $ = (id) => document.getElementById(id);
  const scen = $('scen'), fonster = $('fonster'), skrivbord = $('skrivbord');
  const regler = $('regler'), markorer = $('markorer'), pennduk = $('pennduk');

  const lage = { motiv: 'tv', storlek: 'liten', paket: null, sparad: '', vald: -1, zoom: 1,
    W: 0, H: 0, video: null, penna: false, figurbilder: [] };
  const historik = { bak: [], fram: [], senast: 0, typ: '' };
  const streck = {}; // nyckel motiv/storlek -> lista av streck (punkter i fönstrets koordinater)

  // ---------------------------------------------------------------------------------------------------
  // Formlerna, samma som i Ramar.swift. `rund` avrundar som Swifts .rounded() (x.5 bort från noll).

  const rund = (x) => (x >= 0 ? Math.floor(x + 0.5) : -Math.floor(-x + 0.5));
  const fyra = (x) => Math.round(x * 10000) / 10000;

  function skalad(kant, p, vb, vh) {
    if (!kant) return { topp: 0, vanster: 0, botten: 0, hoger: 0 };
    const s = p.skala;
    if (!s || !(s.kortsida > 0)) return { ...kant };
    const f = Math.min(Math.max(Math.min(vb, vh) / s.kortsida, s.minsta), s.storsta);
    const k = {};
    for (const sida of SIDOR) k[sida] = rund(kant[sida] * f);
    return k;
  }

  function matt(f, vb, vh) {
    const kortsida = Math.min(vb, vh);
    const langd = rund(Math.min(Math.max(f.bredd * kortsida, f.minBredd), f.maxBredd));
    const enhet = f.bredd > 0 ? langd / f.bredd : kortsida;
    const ks = f.enhet === 'kortsida';
    return { langd, enhet, ex: ks ? enhet : vb, ey: ks ? enhet : vh };
  }

  const vagrat = (a) => a.startsWith('topp') || a.startsWith('botten');
  const sida = (a) => a === 'vanster' || a === 'hoger' || a === 'vanster-topp' || a === 'hoger-topp';

  function figurYta(f, vb, vh) {
    const { langd, enhet, ex, ey } = matt(f, vb, vh);
    const djup = rund(f.inskjut * enhet);
    const a = f.ankare;
    if (vagrat(a)) {
      let x;
      if (a.endsWith('-vanster')) x = rund(f.x * ex);
      else if (a.endsWith('-hoger')) x = vb - rund(f.x * ex) - langd;
      else x = rund(vb / 2 + f.x * ex - langd / 2);
      return { x, y: a.startsWith('topp') ? 0 : vh - djup, b: langd, h: djup };
    }
    if (sida(a)) {
      const y = a.endsWith('-topp') ? rund(f.y * ey) : rund(vh / 2 + f.y * ey - langd / 2);
      return { x: a.startsWith('vanster') ? 0 : vb - djup, y, b: djup, h: langd };
    }
    return null;
  }

  function figurRam(f, vb, vh) {
    const y = figurYta(f, vb, vh);
    if (!y || !(f.proportion > 0)) return y;
    if (vagrat(f.ankare)) {
      const h = rund(y.b * f.proportion);
      return { x: y.x, y: f.ankare.startsWith('topp') ? y.h - h : y.y, b: y.b, h };
    }
    const b = rund(y.h / f.proportion);
    return { x: f.ankare.startsWith('vanster') ? y.b - b : y.x, y: y.y, b, h: y.h };
  }

  function skar(a, b) {
    const x1 = Math.max(a.x, b.x), y1 = Math.max(a.y, b.y);
    const x2 = Math.min(a.x + a.b, b.x + b.b), y2 = Math.min(a.y + a.h, b.y + b.h);
    return x2 > x1 && y2 > y1 ? { x: x1, y: y1, b: x2 - x1, h: y2 - y1 } : null;
  }

  // Felen för en figur vid en videostorlek, som korta svenska meningar.
  function figurFel(p, f, vb, vh, medFonster) {
    if (Math.min(vb, vh) < FIGURGRANS) return [];
    const fel = [];
    const yta = figurYta(f, vb, vh);
    if (!yta) return ['okänt fäste ' + f.ankare];
    const a = f.ankare;
    const franSidan = a.startsWith('vanster') || a.startsWith('hoger');
    const tillatUppifran = rund(MAX_UPPIFRAN * vh), tillatSidan = rund(MAX_FRAN_SIDAN * vb);
    if (a.startsWith('topp') && (f.inskjut > MAX_UPPIFRAN || yta.h > tillatUppifran))
      fel.push(`når ${Math.max(yta.h, 0)} pt in uppifrån, högst ${tillatUppifran} (12 % av höjden)`);
    if (franSidan && (f.inskjut > MAX_FRAN_SIDAN || yta.b > tillatSidan))
      fel.push(`når ${Math.max(yta.b, 0)} pt in från sidan, högst ${tillatSidan} (10 % av bredden)`);
    const n = { x: Math.min(yta.x, yta.x + yta.b), y: Math.min(yta.y, yta.y + yta.h), b: Math.abs(yta.b), h: Math.abs(yta.h) };
    const del = skar(n, { x: 0, y: 0, b: vb, h: vh });
    if (del && skar(del, { x: 0, y: vh - FRI_NEDERST, b: vb, h: FRI_NEDERST })) fel.push('täcker YouTubes kontroller (de nedersta 60 pt)');
    if (del && skar(del, { x: vb - FRI_HORNET, y: 0, b: FRI_HORNET, h: FRI_HORNET })) fel.push('täcker 60×60-ytan uppe till höger');
    if (medFonster) {
      const k = skalad(p.kant, p, vb, vh), m = skalad(p.overhang, p, vb, vh);
      const fx = -(k.vanster + m.vanster) - 1, fy = -(k.topp + m.topp) - 1;
      const fb = vb + k.vanster + k.hoger + m.vanster + m.hoger + 2, fh = vh + k.topp + k.botten + m.topp + m.botten + 2;
      const r = figurRam(f, vb, vh);
      if (r && !(r.x >= fx && r.y >= fy && r.x + r.b <= fx + fb && r.y + r.h <= fy + fh)) fel.push('klipps av vid fönstrets kant');
    }
    return fel;
  }

  // Alla regelbrott, som visas som varningar: { figur, storlek, text }. figur är -1 för hela ramen.
  function allaProblem(p) {
    const ut = [];
    if (lage.motiv !== 'tv' && p.figurer.length === 0) ut.push({ figur: -1, text: 'Motivet ska ha minst en figur.' });
    p.figurer.forEach((f, i) => {
      if (!(f.proportion > 0)) ut.push({ figur: i, text: 'proportion saknas' });
      const sett = new Set();
      for (const [vb, vh] of REGELSTORLEKAR) {
        const medF = FONSTERSTORLEKAR.some(([b, h]) => b === vb && h === vh);
        for (const t of figurFel(p, f, vb, vh, medF)) {
          ut.push({ figur: i, storlek: `${vb}×${vh}`, text: t });
          sett.add(t);
        }
      }
      // Samma prövning som testRamOchFigurerVaxerIHop.
      const a = figurYta(f, 640, 360), b = figurYta(f, 1280, 720);
      if (a && b) {
        const k = f.ankare === 'vanster' || f.ankare === 'hoger' ? 'h' : 'b';
        if (Math.abs(b[k] - 2 * a[k]) > 1) ut.push({ figur: i, text: 'växer inte i takt med ramen (minBredd/maxBredd)' });
      }
    });
    return ut;
  }

  // ---------------------------------------------------------------------------------------------------
  // Scenen

  const scenFonster = () => scen.contentWindow;
  const scenDok = () => scen.contentDocument;
  const bas = () => '/ramar/' + lage.motiv + '/';

  function fonstretFor(p, vb, vh) {
    const k = skalad(p.kant, p, vb, vh), m = skalad(p.overhang, p, vb, vh);
    return { W: vb + k.vanster + k.hoger + m.vanster + m.hoger, H: vh + k.topp + k.botten + m.topp + m.botten };
  }

  // Väntar tills iframen har fått sin nya storlek. requestAnimationFrame körs inte i en dold flik, därför också en timer.
  const nastaRuta = () => new Promise((r) => {
    requestAnimationFrame(() => requestAnimationFrame(r));
    setTimeout(r, 60);
  });

  // Ritar ramen från datan. `ny` betyder att ram.js ska börja om (motiv, storlek eller antal figurer ändrat).
  let antalRitade = -1;
  function rita(ny) {
    const p = lage.paket;
    const w = scenFonster();
    if (!p || !w || !w.hc) return;
    if (ny || antalRitade !== p.figurer.length) {
      w.hc.sattRam(p, bas());
      antalRitade = p.figurer.length;
      for (const img of scenDok().querySelectorAll('#hc-figurer img')) img.addEventListener('load', ritaOverlager);
    } else {
      w.dispatchEvent(new w.Event('resize'));
    }
    ritaOverlager();
    visaPanel();
  }

  // Byter storlek eller motiv. Kommer ett nytt byte medan det förra väntar, gäller bara det senaste.
  let bytNummer = 0;
  async function bytStorlek() {
    const nummer = ++bytNummer;
    const l = LAGEN[lage.storlek];
    const { W, H } = fonstretFor(lage.paket, l.vb, l.vh);
    lage.W = W; lage.H = H;
    fonster.style.width = W + 'px';
    fonster.style.height = H + 'px';
    scen.style.width = W + 'px';
    scen.style.height = H + 'px';
    passaZoom();
    await nastaRuta();
    if (nummer !== bytNummer) return;
    rita(true);
    const v = scenDok().getElementById('video').getBoundingClientRect();
    scenDok().getElementById('matt').textContent = `${Math.round(v.width)} × ${Math.round(v.height)} pt`;
    if (Math.round(v.width) !== l.vb || Math.round(v.height) !== l.vh)
      besked(`Videon blev ${Math.round(v.width)}×${Math.round(v.height)} i stället för ${l.vb}×${l.vh}.`, true);
    ritaPenna();
  }

  function passaZoom() {
    const marg = 48;
    const tb = skrivbord.clientWidth - 2 * marg, th = skrivbord.clientHeight - 2 * marg;
    const z = Math.min(1, tb / lage.W, th / lage.H);
    lage.zoom = z;
    fonster.style.transform = `scale(${z})`;
    fonster.style.left = Math.max(marg, (skrivbord.clientWidth - lage.W * z) / 2) + 'px';
    fonster.style.top = Math.max(marg, (skrivbord.clientHeight - lage.H * z) / 2) + 'px';
    $('zoom').textContent = `Fönster ${lage.W}×${lage.H} pt · visas i ${Math.round(z * 100)} %`;
    pennduk.width = Math.round(lage.W * 2);
    pennduk.height = Math.round(lage.H * 2);
  }

  // Videons läge i fönstret, läst ur sidan som ram.js har ritat.
  function videoRekt() {
    const r = scenDok().getElementById('video').getBoundingClientRect();
    return { x: Math.round(r.left), y: Math.round(r.top), b: Math.round(r.width), h: Math.round(r.height) };
  }

  function figurRekt(i) {
    const img = scenDok().getElementById('hc-figur-' + i);
    if (!img || img.style.display === 'none') return null;
    const r = img.getBoundingClientRect();
    return { x: r.left, y: r.top, b: r.width, h: r.height };
  }

  function div(klass, forelder, stil) {
    const d = document.createElement('div');
    d.className = klass;
    Object.assign(d.style, stil || {});
    forelder.appendChild(d);
    return d;
  }
  const px = (n) => n + 'px';

  let over = -1;
  function ritaOverlager() {
    if (!lage.paket) return;
    const v = videoRekt();
    lage.video = v;
    // Förbjudna ytor och gränserna för hur långt figurer får gå in.
    regler.replaceChildren();
    regler.hidden = !$('visaRegler').checked;
    const ned = div('zon', regler, { left: px(v.x), top: px(v.y + v.h - FRI_NEDERST), width: px(v.b), height: px(FRI_NEDERST) });
    ned.innerHTML = '<span>YouTubes kontroller, 60 pt</span>';
    const horn = div('zon', regler, { left: px(v.x + v.b - FRI_HORNET), top: px(v.y), width: px(FRI_HORNET), height: px(FRI_HORNET) });
    horn.innerHTML = '<span>60×60</span>';
    const u = rund(MAX_UPPIFRAN * v.h), s = rund(MAX_FRAN_SIDAN * v.b);
    div('grans vagrat', regler, { left: px(v.x), top: px(v.y + u), width: px(v.b), height: '0' }).innerHTML = '<span>12 % uppifrån</span>';
    div('grans lodratt', regler, { left: px(v.x + s), top: px(v.y), width: '0', height: px(v.h) }).innerHTML = '<span>10 %</span>';
    div('grans lodratt', regler, { left: px(v.x + v.b - s), top: px(v.y), width: '0', height: px(v.h) }).innerHTML = '<span>10 %</span>';
    // Etiketterna behåller sin storlek när scenen visas förminskad.
    for (const e of regler.querySelectorAll('span')) {
      e.style.transform = `scale(${1 / lage.zoom})`;
      e.style.transformOrigin = e.parentNode.classList.contains('zon') ? '100% 100%' : '0 0';
    }

    // Markörer runt figurerna: vald, under musen, eller röd om figuren bryter mot en regel i den här storleken.
    markorer.replaceChildren();
    const p = lage.paket;
    p.figurer.forEach((f, i) => {
      const r = figurRekt(i);
      if (!r) return;
      const m = div('markor', markorer, { left: px(r.x), top: px(r.y), width: px(r.b), height: px(r.h) });
      const fel = figurFel(p, f, v.b, v.h, true);
      if (fel.length) {
        m.classList.add('fel');
        const lapp = div('lapp', m);
        lapp.textContent = fel.join(' · ');
        lapp.style.transform = `scale(${1 / lage.zoom})`;
        lapp.style.transformOrigin = '0 0';
      }
      if (i === lage.vald) m.classList.add('vald');
      if (i === over) m.classList.add('over');
    });
  }

  // ---------------------------------------------------------------------------------------------------
  // Panelen

  const namn = (f) => f.bild.replace(/^figur-/, '').replace(/\.png$/, '').replace(/-/g, ' ');

  function visaPanel() {
    const p = lage.paket;
    const problem = allaProblem(p);
    const lista = $('figurlista');
    lista.replaceChildren();
    if (!p.figurer.length) {
      const li = document.createElement('li');
      li.className = 'tom';
      li.textContent = 'Inga figurer.';
      lista.appendChild(li);
    }
    p.figurer.forEach((f, i) => {
      const li = document.createElement('li');
      li.className = i === lage.vald ? 'vald' : '';
      const n = problem.filter((x) => x.figur === i).length;
      li.innerHTML = `<span></span>${n ? `<span class="fel">${n} fel</span>` : ''}`;
      li.firstChild.textContent = namn(f);
      li.onclick = () => valj(i);
      lista.appendChild(li);
    });

    const status = $('regelstatus');
    status.replaceChildren();
    if (!problem.length) {
      const li = document.createElement('li');
      li.className = 'ok';
      li.textContent = 'Inga regelbrott i Liten, Stor eller Stående (och 270×480, som testerna prövar).';
      status.appendChild(li);
    }
    // Samma fel i flera storlekar blir en rad.
    const rader = new Map();
    for (const x of problem) {
      const nyckel = x.figur + '|' + x.text;
      if (!rader.has(nyckel)) rader.set(nyckel, { ...x, storlekar: [] });
      if (x.storlek) rader.get(nyckel).storlekar.push(x.storlek);
    }
    for (const x of rader.values()) {
      const li = document.createElement('li');
      li.className = 'fel';
      li.textContent = (x.figur >= 0 ? namn(p.figurer[x.figur]) + ': ' : '') + x.text + (x.storlekar.length ? ` (vid ${x.storlekar.join(', ')})` : '');
      status.appendChild(li);
    }

    const andrad = JSON.stringify(p) !== lage.sparad;
    // Regelbrott är bara varningar: Johan bestämmer själv (2026-11-05).
    $('sparaRam').disabled = !andrad;
    $('sparaRam').title = andrad ? (problem.length ? 'Sparas trots varningarna' : '') : 'Inget är ändrat';
    $('andrat').textContent = andrad ? 'Ändrat sedan filen lästes in. Inget är sparat än.' : `Samma som ramar/${lage.motiv}/ram.json.`;
    $('angra').disabled = !historik.bak.length;
    $('gorOm').disabled = !historik.fram.length;

    const f = p.figurer[lage.vald];
    $('egenskaper').hidden = !f;
    if (f) {
      $('egenskaperRubrik').textContent = namn(f);
      $('ankare').value = f.ankare;
      $('bredd').value = f.bredd;
      const v = LAGEN[lage.storlek];
      $('storlekVarde').textContent = `${f.bredd} av kortsidan, ${matt(f, v.vb, v.vh).langd} pt här`;
      for (const k of ['x', 'y', 'inskjut']) if (document.activeElement !== $(k)) $(k).value = f[k];
      $('x').disabled = sida(f.ankare);
      $('y').disabled = vagrat(f.ankare);
      $('enhet').checked = f.enhet === 'kortsida';
    }
  }

  function valj(i) {
    lage.vald = i;
    ritaOverlager();
    visaPanel();
  }

  // ---------------------------------------------------------------------------------------------------
  // Ändringar och ångra

  function spara(typ) {
    // Ändringar av samma slag inom en halv sekund (scroll, piltangenter) blir ett enda ångra-steg.
    const nu = Date.now();
    if (typ && typ === historik.typ && nu - historik.senast < 600) { historik.senast = nu; return; }
    historik.bak.push(JSON.stringify(lage.paket));
    if (historik.bak.length > 60) historik.bak.shift();
    historik.fram = [];
    historik.senast = nu;
    historik.typ = typ || '';
  }

  function angra(fram) {
    const fran = fram ? historik.fram : historik.bak, till = fram ? historik.bak : historik.fram;
    if (!fran.length) return;
    till.push(JSON.stringify(lage.paket));
    lage.paket = JSON.parse(fran.pop());
    historik.typ = '';
    if (lage.vald >= lage.paket.figurer.length) lage.vald = lage.paket.figurer.length - 1;
    rita(true);
  }

  function minMax(f) {
    const s = lage.paket.skala || { kortsida: 360, minsta: 0.6, storsta: 2.5 };
    f.minBredd = Math.round(f.bredd * s.kortsida * s.minsta);
    f.maxBredd = Math.round(f.bredd * s.kortsida * s.storsta);
  }

  function sattBredd(f, b) {
    f.bredd = fyra(Math.min(Math.max(b, 0.03), 1.5));
    minMax(f);
  }

  // Flyttar figuren dx, dy punkter i fönstret från läget `start` (en kopia av figuren när draget började).
  function flytta(f, start, dx, dy) {
    const v = LAGEN[lage.storlek];
    const { enhet, ex, ey } = matt(start, v.vb, v.vh);
    const a = f.ankare;
    if (vagrat(a)) {
      f.x = fyra(start.x + (a.endsWith('-hoger') ? -dx : dx) / ex);
      f.inskjut = fyra(start.inskjut + (a.startsWith('topp') ? dy : -dy) / enhet);
    } else {
      f.y = fyra(start.y + dy / ey);
      f.inskjut = fyra(start.inskjut + (a.startsWith('vanster') ? dx : -dx) / enhet);
    }
  }

  // Byter fäste så att figuren står kvar där den är, så långt det går.
  function bytAnkare(f, nytt) {
    const v = LAGEN[lage.storlek];
    const r = figurYta(f, v.vb, v.vh);
    const { langd, ex, ey } = matt(f, v.vb, v.vh);
    const somForut = vagrat(f.ankare) === vagrat(nytt);
    f.ankare = nytt;
    if (!r || !somForut) { f.x = 0; f.y = 0; return; }
    if (vagrat(nytt)) {
      if (nytt.endsWith('-vanster')) f.x = fyra(r.x / ex);
      else if (nytt.endsWith('-hoger')) f.x = fyra((v.vb - r.x - langd) / ex);
      else f.x = fyra((r.x + langd / 2 - v.vb / 2) / ex);
    } else {
      f.y = nytt.endsWith('-topp') ? fyra(r.y / ey) : fyra((r.y + langd / 2 - v.vh / 2) / ey);
    }
  }

  function bytEnhet(f, kortsida) {
    const v = LAGEN[lage.storlek];
    const fore = matt(f, v.vb, v.vh);
    if (kortsida) f.enhet = 'kortsida'; else delete f.enhet;
    const efter = matt(f, v.vb, v.vh);
    f.x = fyra(f.x * fore.ex / efter.ex);
    f.y = fyra(f.y * fore.ey / efter.ey);
  }

  // ---------------------------------------------------------------------------------------------------
  // Mus: dra, scrolla, välja

  function lokal(e) {
    const r = fonster.getBoundingClientRect();
    return { x: (e.clientX - r.left) / lage.zoom, y: (e.clientY - r.top) / lage.zoom };
  }

  function traff(pt) {
    const p = lage.paket;
    // Den valda figuren först, sedan den som ritas överst (sist i listan).
    const ordning = p.figurer.map((_, i) => i).reverse();
    if (lage.vald >= 0) ordning.unshift(lage.vald);
    for (const i of ordning) {
      const r = figurRekt(i);
      if (r && pt.x >= r.x && pt.x <= r.x + r.b && pt.y >= r.y && pt.y <= r.y + r.h && pt.x >= 0 && pt.y >= 0 && pt.x <= lage.W && pt.y <= lage.H) return i;
    }
    return -1;
  }

  let drag = null;
  markorer.addEventListener('pointerdown', (e) => {
    const pt = lokal(e);
    const i = traff(pt);
    lage.vald = i;
    if (i >= 0) {
      drag = { i, fran: pt, start: { ...lage.paket.figurer[i] }, flyttad: false };
      markorer.setPointerCapture(e.pointerId);
      markorer.classList.add('drar');
    }
    ritaOverlager();
    visaPanel();
  });
  markorer.addEventListener('pointermove', (e) => {
    const pt = lokal(e);
    if (!drag) {
      const i = traff(pt);
      if (i !== over) { over = i; markorer.classList.toggle('over', i >= 0); ritaOverlager(); }
      return;
    }
    let dx = pt.x - drag.fran.x, dy = pt.y - drag.fran.y;
    if (e.shiftKey) { if (Math.abs(dx) > Math.abs(dy)) dy = 0; else dx = 0; }
    if (!drag.flyttad) {
      if (Math.hypot(dx, dy) < 2) return;
      spara();
      drag.flyttad = true;
    }
    flytta(lage.paket.figurer[drag.i], drag.start, dx, dy);
    rita(false);
  });
  const slapp = () => { drag = null; markorer.classList.remove('drar'); };
  markorer.addEventListener('pointerup', slapp);
  markorer.addEventListener('pointercancel', slapp);
  markorer.addEventListener('pointerleave', () => { if (over !== -1) { over = -1; markorer.classList.remove('over'); ritaOverlager(); } });

  markorer.addEventListener('wheel', (e) => {
    const i = traff(lokal(e));
    if (i < 0) return;
    e.preventDefault();
    if (lage.vald !== i) lage.vald = i;
    spara('scroll' + i);
    const f = lage.paket.figurer[i];
    sattBredd(f, f.bredd * Math.exp(-e.deltaY * 0.0015));
    rita(false);
  }, { passive: false });

  // ---------------------------------------------------------------------------------------------------
  // Panelens fält

  function andraVald(typ, fn) {
    const f = lage.paket.figurer[lage.vald];
    if (!f) return;
    spara(typ);
    fn(f);
    rita(false);
  }

  $('ankare').onchange = (e) => andraVald('', (f) => bytAnkare(f, e.target.value));
  $('bredd').oninput = (e) => andraVald('bredd', (f) => sattBredd(f, parseFloat(e.target.value)));
  for (const k of ['x', 'y', 'inskjut']) {
    $(k).oninput = (e) => {
      const v = parseFloat(e.target.value);
      if (Number.isFinite(v)) andraVald('falt-' + k, (f) => { f[k] = fyra(v); });
    };
  }
  $('enhet').onchange = (e) => andraVald('', (f) => bytEnhet(f, e.target.checked));
  $('duplicera').onclick = () => {
    const f = lage.paket.figurer[lage.vald];
    if (!f) return;
    spara();
    const kopia = JSON.parse(JSON.stringify(f));
    if (vagrat(kopia.ankare)) kopia.x = fyra(kopia.x + 0.05); else kopia.y = fyra(kopia.y + 0.05);
    lage.paket.figurer.splice(lage.vald + 1, 0, kopia);
    lage.vald += 1;
    rita(true);
  };
  $('taBort').onclick = () => {
    if (lage.vald < 0) return;
    spara();
    lage.paket.figurer.splice(lage.vald, 1);
    lage.vald = -1;
    rita(true);
  };

  function laddaBild(src) {
    return new Promise((ok, fel) => {
      const img = new Image();
      img.onload = () => ok(img);
      img.onerror = fel;
      img.src = src;
    });
  }

  $('laggTill').onclick = async () => {
    const bild = $('nyFigur').value;
    if (!bild) return;
    const img = await laddaBild(bas() + bild);
    spara();
    const f = { bild, ankare: 'topp', bredd: 0.2, minBredd: 0, maxBredd: 0, x: 0, y: 0, inskjut: 0.05,
      proportion: fyra(img.naturalHeight / img.naturalWidth) };
    minMax(f);
    lage.paket.figurer.push(f);
    lage.vald = lage.paket.figurer.length - 1;
    rita(true);
  };

  // ---------------------------------------------------------------------------------------------------
  // Tangentbordet

  document.addEventListener('keydown', (e) => {
    const iFalt = ['INPUT', 'TEXTAREA', 'SELECT'].includes(document.activeElement.tagName);
    const mod = e.metaKey || e.ctrlKey;
    if (mod && e.key.toLowerCase() === 'z' && !iFalt) {
      e.preventDefault();
      angra(e.shiftKey);
      return;
    }
    if (iFalt || mod) return;
    if (e.key === 'p' || e.key === 'P') { vaxlaPenna(); return; }
    const f = lage.paket && lage.paket.figurer[lage.vald];
    if (!f) return;
    const steg = e.shiftKey ? 10 : 1;
    const d = { ArrowLeft: [-steg, 0], ArrowRight: [steg, 0], ArrowUp: [0, -steg], ArrowDown: [0, steg] }[e.key];
    if (d) {
      e.preventDefault();
      spara('pil');
      flytta(f, { ...f }, d[0], d[1]);
      rita(false);
    } else if (e.key === 'Backspace' || e.key === 'Delete') {
      e.preventDefault();
      $('taBort').click();
    } else if (e.key === 'Escape') {
      valj(-1);
    }
  });

  // ---------------------------------------------------------------------------------------------------
  // Pennan

  const pennnyckel = () => lage.motiv + '/' + lage.storlek;
  const mittStreck = () => (streck[pennnyckel()] = streck[pennnyckel()] || []);

  function vaxlaPenna() {
    lage.penna = !lage.penna;
    $('penna').classList.toggle('aktiv', lage.penna);
    pennduk.classList.toggle('pa', lage.penna);
    $('pennpanel').hidden = !lage.penna;
  }
  $('penna').onclick = vaxlaPenna;

  function ritaStreck(ctx, skala) {
    ctx.save();
    ctx.scale(skala, skala);
    ctx.strokeStyle = '#e3261b';
    ctx.lineWidth = 4;
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    for (const s of mittStreck()) {
      ctx.beginPath();
      s.forEach((pt, i) => (i ? ctx.lineTo(pt.x, pt.y) : ctx.moveTo(pt.x, pt.y)));
      if (s.length === 1) ctx.lineTo(s[0].x + 0.1, s[0].y);
      ctx.stroke();
    }
    ctx.restore();
  }

  function ritaPenna() {
    const ctx = pennduk.getContext('2d');
    ctx.clearRect(0, 0, pennduk.width, pennduk.height);
    ritaStreck(ctx, pennduk.width / lage.W);
  }

  let pennStreck = null;
  pennduk.addEventListener('pointerdown', (e) => {
    pennStreck = [lokal(e)];
    mittStreck().push(pennStreck);
    pennduk.setPointerCapture(e.pointerId);
    ritaPenna();
  });
  pennduk.addEventListener('pointermove', (e) => {
    if (!pennStreck) return;
    pennStreck.push(lokal(e));
    ritaPenna();
  });
  pennduk.addEventListener('pointerup', () => { pennStreck = null; });
  $('rensaPenna').onclick = () => { streck[pennnyckel()] = []; ritaPenna(); };

  // Ritar scenen på en canvas: skrivbordet, videons platshållare, höljet (9-slice som border-image),
  // figurerna där ram.js har lagt dem, och strecken. Måtten läses ur sidan som ram.js har ritat.
  async function scenSomBild() {
    const KANT = 24, S = 2;
    const W = lage.W, H = lage.H;
    const c = document.createElement('canvas');
    c.width = (W + 2 * KANT) * S;
    c.height = (H + 2 * KANT) * S;
    const ctx = c.getContext('2d');
    ctx.scale(S, S);
    const g = ctx.createLinearGradient(0, 0, W + 2 * KANT, H + 2 * KANT);
    g.addColorStop(0, '#6f8da3'); g.addColorStop(0.6, '#8a9a8f'); g.addColorStop(1, '#a59383');
    ctx.fillStyle = g;
    ctx.fillRect(0, 0, W + 2 * KANT, H + 2 * KANT);
    ctx.translate(KANT, KANT);
    ctx.save();
    ctx.beginPath();
    ctx.rect(0, 0, W, H);
    ctx.clip();

    const v = videoRekt();
    const vg = ctx.createLinearGradient(v.x, v.y, v.x + v.b, v.y + v.h);
    vg.addColorStop(0, '#2b3a4a'); vg.addColorStop(0.45, '#46607a'); vg.addColorStop(0.7, '#6d8196'); vg.addColorStop(1, '#3a4756');
    ctx.fillStyle = vg;
    ctx.fillRect(v.x, v.y, v.b, v.h);
    ctx.fillStyle = 'rgba(255,255,255,.75)';
    ctx.font = '600 15px -apple-system, sans-serif';
    ctx.textAlign = 'center';
    ctx.fillText('VIDEO', v.x + v.b / 2, v.y + v.h / 2);

    const holje = scenDok().getElementById('hc-holje');
    if (holje) {
      const img = await laddaBild(bas() + lage.paket.holje);
      const r = holje.getBoundingClientRect();
      // CSS kortar ner fyra lika värden till färre (topp, höger, botten, vänster), så de fylls ut igen här.
      const fyraVarden = (t) => {
        const v = t.trim().split(/\s+/).map(parseFloat);
        return [v[0], v[1] ?? v[0], v[2] ?? v[0], v[3] ?? v[1] ?? v[0]];
      };
      const bw = fyraVarden(holje.style.borderImageWidth);
      const sl = fyraVarden(holje.style.borderImageSlice);
      let [wt, wr, wb, wl] = bw;
      const f = Math.min(1, r.width / (wl + wr), r.height / (wt + wb));
      wt *= f; wr *= f; wb *= f; wl *= f;
      const [st, sr, sb, sv] = sl, iw = img.naturalWidth, ih = img.naturalHeight;
      const x = r.left, y = r.top, B = r.width, Hh = r.height;
      const bit = (sx, sy, sw, sh, dx, dy, dw, dh) => { if (sw > 0 && sh > 0 && dw > 0 && dh > 0) ctx.drawImage(img, sx, sy, sw, sh, dx, dy, dw, dh); };
      bit(0, 0, sv, st, x, y, wl, wt);
      bit(iw - sr, 0, sr, st, x + B - wr, y, wr, wt);
      bit(0, ih - sb, sv, sb, x, y + Hh - wb, wl, wb);
      bit(iw - sr, ih - sb, sr, sb, x + B - wr, y + Hh - wb, wr, wb);
      bit(sv, 0, iw - sv - sr, st, x + wl, y, B - wl - wr, wt);
      bit(sv, ih - sb, iw - sv - sr, sb, x + wl, y + Hh - wb, B - wl - wr, wb);
      bit(0, st, sv, ih - st - sb, x, y + wt, wl, Hh - wt - wb);
      bit(iw - sr, st, sr, ih - st - sb, x + B - wr, y + wt, wr, Hh - wt - wb);
    }
    for (let i = 0; i < lage.paket.figurer.length; i++) {
      const r = figurRekt(i);
      if (!r) continue;
      const img = await laddaBild(bas() + lage.paket.figurer[i].bild);
      ctx.drawImage(img, r.x, r.y, r.b, r.h);
    }
    ctx.restore();
    ritaStreck(ctx, 1);
    return c.toDataURL('image/png');
  }

  $('sparaMarkering').onclick = async () => {
    const l = LAGEN[lage.storlek];
    const png = await scenSomBild();
    const svar = await posta('/api/markering', JSON.stringify({
      motiv: lage.motiv, storlek: `${l.namn} (${l.vb}×${l.vh})`, png, anteckning: $('anteckning').value, tillstand: lage.paket,
    }));
    if (svar.ok) besked(`Markeringen är sparad: <code>${esc(svar.png)}</code> och <code>${esc(svar.txt.split('/').pop())}</code>.`);
    else besked('Markeringen sparades inte: ' + esc((svar.fel || []).join(', ')), true);
  };

  // ---------------------------------------------------------------------------------------------------
  // Filer

  const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

  async function posta(url, kropp) {
    try {
      const r = await fetch(url, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: kropp });
      return await r.json();
    } catch (e) {
      return { ok: false, fel: ['servern svarar inte (' + e.message + ')'] };
    }
  }

  let beskedTimer = 0;
  function besked(html, fel) {
    const b = $('besked');
    b.innerHTML = html;
    b.className = fel ? 'fel' : '';
    b.hidden = false;
    clearTimeout(beskedTimer);
    beskedTimer = setTimeout(() => { b.hidden = true; }, fel ? 9000 : 7000);
  }

  let laddNummer = 0;
  async function laddaMotiv(m) {
    const nummer = ++laddNummer;
    const [ram, bilder] = await Promise.all([
      fetch(`/ramar/${m}/ram.json`, { cache: 'no-store' }).then((r) => r.json()),
      fetch(`/api/figurer/${m}`).then((r) => r.json()),
    ]);
    if (nummer !== laddNummer) return;
    lage.motiv = m;
    $('motiv').value = m;
    lage.paket = ram;
    lage.sparad = JSON.stringify(ram);
    lage.vald = -1;
    lage.figurbilder = bilder.figurer || [];
    historik.bak = []; historik.fram = []; historik.typ = '';
    const sel = $('nyFigur');
    sel.replaceChildren();
    for (const b of lage.figurbilder) {
      const o = document.createElement('option');
      o.value = b; o.textContent = b;
      sel.appendChild(o);
    }
    if (!lage.figurbilder.length) {
      const o = document.createElement('option');
      o.value = ''; o.textContent = 'Inga figur-*.png i mappen';
      sel.appendChild(o);
    }
    $('laggTill').disabled = !lage.figurbilder.length;
    await bytStorlek();
  }

  const andrad = () => lage.paket && JSON.stringify(lage.paket) !== lage.sparad;

  $('motiv').onchange = async (e) => {
    if (andrad() && !confirm('Ändringarna i ' + lage.motiv + ' är inte sparade. Byta motiv ändå?')) {
      e.target.value = lage.motiv;
      return;
    }
    await laddaMotiv(e.target.value);
  };
  $('laddaOm').onclick = async () => {
    if (andrad() && !confirm('Släppa ändringarna och läsa in ram.json igen?')) return;
    await laddaMotiv(lage.motiv);
  };
  for (const b of document.querySelectorAll('#lagen button')) {
    b.onclick = async () => {
      lage.storlek = b.dataset.lage;
      for (const x of document.querySelectorAll('#lagen button')) x.classList.toggle('vald', x === b);
      await bytStorlek();
    };
  }
  $('visaRegler').onchange = ritaOverlager;
  $('angra').onclick = () => angra(false);
  $('gorOm').onclick = () => angra(true);

  $('sparaRam').onclick = async () => {
    const svar = await posta('/api/ram/' + lage.motiv, JSON.stringify(lage.paket, null, 2));
    if (svar.ok) {
      lage.sparad = JSON.stringify(lage.paket);
      visaPanel();
      besked(`Sparat i <code>${esc(svar.fil)}</code>.` + (svar.backup ? ` Den gamla filen ligger i <code>${esc(svar.backup)}</code>.` : '') +
        ' Hover Cat visar ramen efter nästa bygge.');
    } else {
      besked('Ramen sparades inte: ' + esc((svar.fel || []).join(' · ')), true);
    }
  };

  window.addEventListener('beforeunload', (e) => { if (andrad()) { e.preventDefault(); e.returnValue = ''; } });
  window.addEventListener('resize', () => { if (lage.paket) { passaZoom(); ritaOverlager(); ritaPenna(); } });

  // Verkstaden går att styra från konsolen vid felsökning.
  window.verkstad = { lage, allaProblem, figurYta, rita, laddaMotiv };

  function start() {
    laddaMotiv($('motiv').value).catch((e) => besked('Kunde inte läsa ramen: ' + esc(e.message), true));
  }
  if (scen.contentDocument && scen.contentDocument.readyState === 'complete' && scenFonster().hc) start();
  else scen.addEventListener('load', start, { once: true });
})();
