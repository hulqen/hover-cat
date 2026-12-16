// Samlingen: bokmärkena visas i en egen ruta bredvid videon (Samlingsfonster.swift) och fyller hela rutan.
// Sidan innehåller bara samlingen. Videon spelar i sitt eget fönster och påverkas inte.
//
// hc.visaSamling(lista, vy, id)  öppnar samlingen. `lista` är bokmärkena (nyast först), som array eller JSON-text.
//                             `vy` är 'skivback' (skivback.js) eller 'vhs' (vhs.js). Finns inte vyn används skivbacken.
//                             `id` är videon som spelas. Samlingen börjar där om videon finns i listan.
// hc.uppdateraSamling(lista) listan har ändrats utanför samlingen. Den aktuella posten behålls.
// hc.bytSamlingsvy(vy)       byter utseende. Den aktuella posten behålls.
// hc.stangSamling(tyst)      stänger samlingen. Med tyst = true skickas inget stang (appen stänger själv).
// hc.samlingOppen            true medan samlingen visas.
//
// Meddelanden till appen (hcSamling), som JSON-text:
//   {typ: "valj", id}    Johan valde en video. Appen laddar den, och samlingen står kvar.
//   {typ: "tabort", id}  Johan tog bort en video ur samlingen.
//   {typ: "stang"}       Johan stängde samlingen (Esc eller stängknappen). Appen stänger rutan.
//   {typ: "bytVy", vy}   Johan bytte utseende i växlaren. Appen sparar valet.
// Utan appen (provsidan) går meddelandena till hc.provSkicka(meddelande) om den finns.
//
// Vyer registreras i hc.samlingsvyer[namn] = { skapa(yta, api) }. skapa returnerar ett objekt med
//   uppdatera()        listan eller den aktuella posten har ändrats
//   storlek()          ytan har ändrat storlek
//   dra(i, klar)       (valfri) animation när post i väljs. Anropa klar() när den är slut.
//   tangent(e)         (valfri) returnerar true om vyn tog hand om tangenten
//   riv()              (valfri) vyn tas bort
// api ger vyn: lista(), index(), sattIndex(i), valj(i), meny(i, x, y), omslag(post), reducerad.
//
// Skriptet ligger direkt i sidan (webfil i main.swift), eftersom WebKit spärrar skript från hcres:// på en https-sida.
(function () {
  const hc = (window.hc = window.hc || {});
  const vyer = (hc.samlingsvyer = hc.samlingsvyer || {});
  const TOMT = 'Samlingen är tom. Spara en video med bokmärket i listen.';

  let rot = null;        // #hc-samling
  let yta = null;        // vyns yta
  let lista = [];
  let index = 0;
  let vynamn = 'skivback';
  let vy = null;
  let valjer = false;    // en dra-animation pågår
  let vantandeLista = null;   // lista som kom under dra-animationen och ritas när den är slut
  let meny = null;
  hc.samlingOppen = false;

  const reducerad = () => window.matchMedia && matchMedia('(prefers-reduced-motion: reduce)').matches;

  function skicka(m) {
    try { webkit.messageHandlers.hcSamling.postMessage(JSON.stringify(m)); return; } catch (e) {}
    if (typeof hc.provSkicka === 'function') hc.provSkicka(m);
  }

  // Omslaget ligger i appens omslagsmapp. Provsidan kan ge egna omslag i post.omslag.
  function omslag(post) {
    if (post.omslag) return post.omslag;
    return /^[A-Za-z0-9_-]+$/.test(post.id) ? 'hcres://omslag/' + post.id + '.jpg' : '';
  }

  const stil = `
#hc-samling { position: fixed; inset: 0; overflow: hidden; outline: none; display: none;
  background: radial-gradient(120% 90% at 50% -10%, #5a4334 0%, #2c201a 55%, #1d1512 100%);
  color: #f1e6cc; font: 12px -apple-system, system-ui, sans-serif; user-select: none; -webkit-user-select: none; }
#hc-samling.oppen { display: block; }
#hc-samling .hc-yta { position: absolute; inset: 0; }
#hc-samling .hc-tom { position: absolute; left: 12%; right: 12%; top: 30%; transform: translateY(-50%); z-index: 4;
  text-align: center; font: 13px/1.5 "American Typewriter", "Courier New", serif; color: #e9dcc0; display: none; }
#hc-samling.tom .hc-tom { display: block; }
/* Växlaren ligger i det övre högra hörnet och stängknappen i det övre vänstra. */
#hc-samling .hc-vaxlare { position: absolute; top: 8px; right: 8px; display: flex; gap: 2px; padding: 2px;
  border-radius: 14px; background: rgba(20, 14, 11, .72); box-shadow: 0 1px 0 rgba(255,255,255,.08) inset, 0 2px 6px rgba(0,0,0,.4); z-index: 5; }
#hc-samling .hc-vaxlare button { width: 22px; height: 22px; border: 0; border-radius: 11px; padding: 0; cursor: pointer;
  background: transparent; color: #b9a58a; display: grid; place-items: center; }
#hc-samling .hc-vaxlare button[aria-pressed="true"] { background: #e3b341; color: #241a16; }
#hc-samling .hc-vaxlare button:focus-visible { outline: 2px solid #e3b341; outline-offset: 1px; }
#hc-samling .hc-vaxlare svg { width: 14px; height: 14px; display: block; }
#hc-samling .hc-stang { position: absolute; top: 8px; left: 8px; width: 26px; height: 26px; border: 0; border-radius: 13px; padding: 0;
  cursor: pointer; background: rgba(20, 14, 11, .72); color: #b9a58a; box-shadow: 0 1px 0 rgba(255,255,255,.08) inset, 0 2px 6px rgba(0,0,0,.4);
  display: grid; place-items: center; z-index: 5; }
#hc-samling .hc-stang:hover { color: #f1e6cc; }
#hc-samling .hc-stang:focus-visible { outline: 2px solid #e3b341; outline-offset: 1px; }
#hc-samling .hc-stang svg { width: 10px; height: 10px; display: block; }
#hc-samling .hc-meny { position: absolute; z-index: 10; padding: 4px; border-radius: 6px; background: #f1e6cc;
  box-shadow: 0 6px 18px rgba(0,0,0,.5); }
#hc-samling .hc-meny button { display: block; border: 0; background: transparent; color: #2b2118; padding: 5px 10px;
  border-radius: 4px; font: 12px "American Typewriter", "Courier New", serif; cursor: pointer; white-space: nowrap; }
#hc-samling .hc-meny button:hover, #hc-samling .hc-meny button:focus { background: #8a2f22; color: #f1e6cc; outline: none; }
`;

  const ikoner = {
    skivback: '<svg viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="7" fill="currentColor"/><circle cx="8" cy="8" r="4.6" fill="none" stroke="rgba(0,0,0,.35)" stroke-width=".6"/><circle cx="8" cy="8" r="2.2" fill="rgba(0,0,0,.45)"/><circle cx="8" cy="8" r=".8" fill="currentColor"/></svg>',
    vhs: '<svg viewBox="0 0 16 16" aria-hidden="true"><rect x="1" y="3.5" width="14" height="9" rx="1.2" fill="currentColor"/><circle cx="5.2" cy="8" r="1.9" fill="rgba(0,0,0,.45)"/><circle cx="10.8" cy="8" r="1.9" fill="rgba(0,0,0,.45)"/><rect x="4" y="10.6" width="8" height="1.2" fill="rgba(0,0,0,.3)"/></svg>',
  };

  function bygg() {
    if (rot) return;
    const s = document.createElement('style');
    s.textContent = stil;
    document.head.appendChild(s);
    rot = document.createElement('div');
    rot.id = 'hc-samling';
    rot.tabIndex = -1;
    rot.setAttribute('role', 'dialog');
    rot.setAttribute('aria-label', 'Samlingen');
    rot.innerHTML = '<div class="hc-yta"></div><div class="hc-tom"></div>'
      + '<button type="button" class="hc-stang" title="Stäng (Esc)" aria-label="Stäng samlingen">'
      + '<svg viewBox="0 0 10 10" aria-hidden="true"><path d="M1 1l8 8M9 1l-8 8" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/></svg></button>'
      + '<div class="hc-vaxlare" role="group" aria-label="Utseende">'
      + '<button type="button" data-vy="skivback" title="Skivback" aria-label="Skivback">' + ikoner.skivback + '</button>'
      + '<button type="button" data-vy="vhs" title="VHS" aria-label="VHS">' + ikoner.vhs + '</button></div>';
    rot.querySelector('.hc-tom').textContent = TOMT;
    document.body.appendChild(rot);
    yta = rot.querySelector('.hc-yta');

    rot.querySelectorAll('.hc-vaxlare button').forEach((b) => {
      b.addEventListener('click', (e) => {
        e.stopPropagation();
        const ny = b.dataset.vy;
        if (ny === vynamn) return;
        skicka({ typ: 'bytVy', vy: ny });
        startaVy(ny);
        rot.focus();
      });
    });
    rot.querySelector('.hc-stang').addEventListener('click', (e) => { e.stopPropagation(); hc.stangSamling(); });
    // På dokumentet, så att tangenterna når samlingen även om fokus inte ligger på rot.
    document.addEventListener('keydown', tangent);
    rot.addEventListener('mousedown', (e) => { if (meny && !meny.contains(e.target)) stangMeny(); });
    rot.addEventListener('contextmenu', (e) => e.preventDefault());

    // Rutan följer videons höjd.
    window.addEventListener('resize', () => { if (vy && vy.storlek) vy.storlek(); });
  }

  const api = {
    lista: () => lista,
    index: () => index,
    sattIndex(i) {
      if (!lista.length) return;
      const ny = Math.max(0, Math.min(lista.length - 1, i));
      if (ny === index) return;
      index = ny;
      stangMeny();
      if (vy) vy.uppdatera();
    },
    valj(i) {
      if (valjer || !lista[i]) return;
      valjer = true;
      stangMeny();
      const id = lista[i].id;
      const klar = () => { valjer = false; skicka({ typ: 'valj', id }); uppdateraVantande(); };
      if (vy && vy.dra) vy.dra(i, klar); else klar();
    },
    meny: visaMeny,
    omslag,
    get reducerad() { return reducerad(); },
  };

  function startaVy(namn) {
    if (!vyer[namn]) namn = 'skivback';
    if (vy && vynamn === namn) { vy.uppdatera(); return; }
    if (vy && vy.riv) vy.riv();
    valjer = false;   // en pågående dra-animation avbryts av riv
    yta.innerHTML = '';
    yta.className = 'hc-yta hc-vy-' + namn;
    vynamn = namn;
    vy = vyer[namn] ? vyer[namn].skapa(yta, api) : null;
    rot.querySelectorAll('.hc-vaxlare button').forEach((b) => b.setAttribute('aria-pressed', String(b.dataset.vy === namn)));
    if (vy) { vy.storlek && vy.storlek(); vy.uppdatera(); }
    uppdateraVantande();
  }

  function uppdateraVantande() {
    if (vantandeLista === null) return;
    const data = vantandeLista;
    vantandeLista = null;
    hc.uppdateraSamling(data);
  }

  function visaMeny(i, x, y) {
    stangMeny();
    if (!lista[i]) return;
    const id = lista[i].id;
    meny = document.createElement('div');
    meny.className = 'hc-meny';
    meny.setAttribute('role', 'menu');
    const b = document.createElement('button');
    b.type = 'button';
    b.setAttribute('role', 'menuitem');
    b.textContent = 'Ta bort ur samlingen';
    b.addEventListener('click', (e) => { e.stopPropagation(); stangMeny(); taBort(id); });
    meny.appendChild(b);
    rot.appendChild(meny);
    // Menyn hålls inom ytan.
    const r = rot.getBoundingClientRect();
    const mx = Math.max(4, Math.min(x - r.left, r.width - meny.offsetWidth - 4));
    const my = Math.max(4, Math.min(y - r.top, r.height - meny.offsetHeight - 4));
    meny.style.left = Math.round(mx) + 'px';
    meny.style.top = Math.round(my) + 'px';
    b.focus();
  }

  function stangMeny() {
    if (!meny) return;
    meny.remove();
    meny = null;
    if (hc.samlingOppen) rot.focus();
  }

  function taBort(id) {
    const i = lista.findIndex((p) => p.id === id);
    if (i < 0) return;
    lista.splice(i, 1);
    if (index > i || index >= lista.length) index = Math.max(0, index - 1);
    skicka({ typ: 'tabort', id });
    rot.classList.toggle('tom', lista.length === 0);
    if (vy) vy.uppdatera();
  }

  function tangent(e) {
    if (!hc.samlingOppen) return;
    if (e.key === 'Escape') {
      e.preventDefault();
      if (meny) stangMeny(); else hc.stangSamling();
      return;
    }
    if (meny || e.metaKey || e.ctrlKey || e.altKey) return;
    if (vy && vy.tangent && vy.tangent(e)) { e.preventDefault(); return; }
    if (!lista.length) return;
    const steg = { ArrowLeft: -1, ArrowUp: -1, ArrowRight: 1, ArrowDown: 1 }[e.key];
    if (steg) { e.preventDefault(); api.sattIndex(index + steg); return; }
    if (e.key === 'Home') { e.preventDefault(); api.sattIndex(0); return; }
    if (e.key === 'End') { e.preventDefault(); api.sattIndex(lista.length - 1); return; }
    // På stängknappen och växlaren gör Enter och mellanslag det knappen gör.
    if (e.target.closest && e.target.closest('button')) return;
    if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); api.valj(index); }
  }

  function lasLista(data) {
    let l;
    try { l = typeof data === 'string' ? JSON.parse(data) : (data || []); } catch (e) { l = []; }
    return Array.isArray(l) ? l : [];
  }

  // Vyn byggs om från grunden. Då följer ändrade titlar och nya omslag med, och hyllan behåller sitt scrollläge.
  function ritaOm(namn) {
    if (vy && vy.riv) vy.riv();
    vy = null;
    startaVy(namn);
  }

  hc.visaSamling = function (data, namn, aktuellId) {
    bygg();
    lista = lasLista(data);
    vantandeLista = null;
    // Börja vid videon som spelas, om den finns i samlingen, annars vid den nyaste.
    index = Math.max(0, lista.findIndex((p) => p.id === aktuellId));
    hc.samlingOppen = true;
    rot.classList.add('oppen');
    rot.classList.toggle('tom', lista.length === 0);
    ritaOm(namn || 'skivback');
    rot.focus();
  };

  hc.uppdateraSamling = function (data) {
    if (!hc.samlingOppen) return;
    // Ombyggnaden skulle avbryta dra-animationen, och då skulle valet aldrig gå fram.
    if (valjer) { vantandeLista = data; return; }
    const id = lista[index] && lista[index].id;
    lista = lasLista(data);
    const i = lista.findIndex((p) => p.id === id);
    index = i >= 0 ? i : Math.max(0, Math.min(index, lista.length - 1));
    rot.classList.toggle('tom', lista.length === 0);
    stangMeny();
    ritaOm(vynamn);
  };

  hc.bytSamlingsvy = function (namn) {
    if (!hc.samlingOppen) return;
    stangMeny();
    startaVy(namn);
  };

  hc.stangSamling = function (tyst) {
    if (!hc.samlingOppen) return;
    stangMeny();
    hc.samlingOppen = false;
    valjer = false;
    vantandeLista = null;
    rot.classList.remove('oppen');
    if (vy && vy.riv) vy.riv();
    vy = null;
    yta.innerHTML = '';
    if (tyst !== true) skicka({ typ: 'stang' });
  };
})();
