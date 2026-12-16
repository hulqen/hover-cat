// Skivbacken: samlingens första vy. Videorna står som LP-skivor i en trälåda som ses snett ovanifrån.
// Den aktuella skivan står upplyft längst fram. Bläddrar man fälls den framåt och nästa lyfts upp.
// Bara skivorna nära den aktuella ritas (FONSTER bakåt och framåt), så att även långa samlingar går jämnt.
// Registrerar sig i hc.samlingsvyer (se samling.js). Utseendet står i skivback.css.
(function () {
  const hc = (window.hc = window.hc || {});
  const vyer = (hc.samlingsvyer = hc.samlingsvyer || {});
  const FONSTER = 15;
  const SYNLIGA_BAKOM = 14;     // så många skivor står synligt bakom den aktuella
  const STEG_PX = 36;           // så mycket scroll motsvarar en skiva
  const STEG_MS = 55;           // högst en skiva per så många millisekunder vid scroll

  function farg(id) {
    let h = 0;
    for (let i = 0; i < id.length; i++) h = (h * 31 + id.charCodeAt(i)) >>> 0;
    return h % 360;
  }

  vyer.skivback = {
    skapa(yta, api) {
      yta.innerHTML =
        '<div class="sb-scen"><div class="sb-lada">'
        + '<div class="sb-golv"></div><div class="sb-bakvagg"></div>'
        + '<div class="sb-sida sb-vanster"></div><div class="sb-sida sb-hoger"></div>'
        + '<div class="sb-skivor"></div>'
        + '<div class="sb-front"><div class="sb-grepp"></div><div class="sb-stampel">Hover Cat</div>'
        + '<div class="sb-lapp"><div class="sb-titel"></div><div class="sb-kanal"></div></div></div>'
        + '</div></div>';
      const scen = yta.querySelector('.sb-scen');
      const skivor = yta.querySelector('.sb-skivor');
      const titel = yta.querySelector('.sb-titel');
      const kanal = yta.querySelector('.sb-kanal');
      const lapp = yta.querySelector('.sb-lapp');
      const element = new Map();   // id → skivans element
      let S = 100;

      function nySkiva(post) {
        const el = document.createElement('div');
        el.className = 'sb-skiva';
        el.dataset.id = post.id;
        el.style.setProperty('--etikett', farg(post.id));
        // Baksidan först och framsidan sist, så att framsidan hamnar överst även där WebKit plattar till 3D-lagren.
        el.innerHTML = '<div class="sb-bak"></div><div class="sb-vinyl"><div class="sb-etikett"></div></div>'
          + '<div class="sb-fram"><div class="sb-neutral"><div class="sb-hal"></div><div class="sb-ntitel"></div></div></div>';
        el.querySelector('.sb-ntitel').textContent = post.titel || post.id;
        const src = api.omslag(post);
        if (src) {
          const img = document.createElement('img');
          img.alt = '';
          img.draggable = false;
          img.decoding = 'async';
          img.onerror = () => img.remove();   // inget omslag: det neutrala fodralet syns
          img.src = src;
          el.querySelector('.sb-fram').appendChild(img);
        }
        return el;
      }

      // Skivorna bakom den aktuella står lite högre för varje steg bakåt, så att deras överkanter
      // syns ovanför den aktuella, som när man ser ner i en låda.
      function placering(d) {
        const gap = S * 0.05;
        if (d < 0) {
          // Fälld framåt mot betraktaren och borta.
          return { t: 'translate3d(0,' + Math.round(S * 0.1) + 'px,' + Math.round(S * 0.3) + 'px) rotateX(-62deg)', o: 0 };
        }
        if (d === 0) {
          return { t: 'translate3d(0,' + -Math.round(S * 0.18) + 'px,' + Math.round(S * 0.14) + 'px) rotateX(4deg)', o: 1 };
        }
        const k = Math.min(d, SYNLIGA_BAKOM);
        const y = -Math.round(S * (0.2 + k * 0.018));
        return { t: 'translate3d(0,' + y + 'px,' + Math.round(S * 0.1 - k * gap) + 'px) rotateX(6deg)', o: d > SYNLIGA_BAKOM ? 0 : 1 };
      }

      function uppdatera() {
        const lista = api.lista();
        const nu = api.index();
        const fran = Math.max(0, nu - FONSTER), till = Math.min(lista.length - 1, nu + FONSTER);
        const kvar = new Set();
        for (let i = fran; i <= till; i++) {
          const post = lista[i];
          kvar.add(post.id);
          let el = element.get(post.id);
          if (!el) {
            el = nySkiva(post);
            element.set(post.id, el);
            // En ny skiva börjar där den ska stå, utan animation.
            const p = placering(i - nu);
            el.style.transition = 'none';
            el.style.transform = p.t;
            el.style.opacity = p.o;
            el.style.pointerEvents = p.o === 0 ? 'none' : '';
            skivor.appendChild(el);
            void el.offsetWidth;
            el.style.transition = '';
          }
          const d = i - nu;
          const p = placering(d);
          el.dataset.i = i;
          el.style.transform = p.t;
          el.style.opacity = p.o;
          // Fällda och osynliga skivor får inte fånga klick som är menade för skivorna bakom.
          el.style.pointerEvents = p.o === 0 ? 'none' : '';
          el.style.zIndex = String(1000 - d);
          el.classList.toggle('aktuell', d === 0);
          el.classList.toggle('falld', d < 0);
          el.setAttribute('aria-hidden', d === 0 ? 'false' : 'true');
        }
        for (const [id, el] of element) {
          if (!kvar.has(id)) { el.remove(); element.delete(id); }
        }
        const post = lista[nu];
        lapp.style.visibility = post ? '' : 'hidden';
        titel.textContent = post ? (post.titel || post.id) : '';
        kanal.textContent = post ? (post.kanal || '') : '';   // ingen räknare (Johans beslut 2026-11-11)
        lapp.setAttribute('aria-live', 'polite');
      }

      function storlek() {
        const B = yta.clientWidth, H = yta.clientHeight;
        // Skivans sida. Lådan, lyftet och vinylen ryms i både liggande och stående ruta.
        S = Math.max(48, Math.round(Math.min(B * 0.54, H * 0.55)));
        scen.style.setProperty('--s', S + 'px');
        // Lådan med skivstapeln är ungefär 1,9 s hög. Den står mitt i ytan, men aldrig närmare
        // nederkanten än 0,2 s. Kameran sitter en bit ovanför lådan, oavsett hur hög ytan är.
        const golv = Math.round(Math.max(S * 0.2, (H - S * 1.9) / 2));
        scen.style.setProperty('--golv', golv + 'px');
        scen.style.perspectiveOrigin = '50% ' + Math.round(H - golv - S * 2.1) + 'px';
        scen.classList.toggle('liten', S < 110);
        scen.classList.toggle('mellan', S < 170);
        for (const el of element.values()) el.style.transition = 'none';
        uppdatera();
        void scen.offsetWidth;
        for (const el of element.values()) el.style.transition = '';
      }

      function skivaFor(e) {
        const el = e.target.closest && e.target.closest('.sb-skiva');
        return el && !el.classList.contains('falld') ? Number(el.dataset.i) : -1;
      }

      yta.addEventListener('click', (e) => {
        const i = skivaFor(e);
        if (i < 0) return;
        if (i === api.index()) api.valj(i); else api.sattIndex(i);
      });
      yta.addEventListener('contextmenu', (e) => {
        e.preventDefault();
        const i = skivaFor(e);
        if (i >= 0) api.meny(i, e.clientX, e.clientY);
      });

      // Scroll: en skiva per STEG_PX, men högst en per STEG_MS, så att en snabb styrplatta inte rusar iväg.
      // Det som samlats medan spärren gällde tas ut efteråt, högst tre skivor.
      let samlat = 0, senast = 0, vantar = null, draTimer = null;
      function taUt() {
        vantar = null;
        if (Math.abs(samlat) < STEG_PX) return;
        const kvar = STEG_MS - (performance.now() - senast);
        if (kvar > 0) { vantar = setTimeout(taUt, kvar); return; }
        senast = performance.now();
        const steg = samlat > 0 ? 1 : -1;
        samlat -= steg * STEG_PX;
        api.sattIndex(api.index() + steg);
        if (Math.abs(samlat) >= STEG_PX) vantar = setTimeout(taUt, STEG_MS);
      }
      yta.addEventListener('wheel', (e) => {
        e.preventDefault();
        const delta = Math.abs(e.deltaY) >= Math.abs(e.deltaX) ? e.deltaY : e.deltaX;
        if (samlat && Math.sign(delta) !== Math.sign(samlat)) samlat = 0;   // byte av riktning
        samlat += e.deltaMode === 1 ? delta * 16 : delta;
        samlat = Math.max(-STEG_PX * 3, Math.min(STEG_PX * 3, samlat));
        if (!vantar) taUt();
      }, { passive: false });

      return {
        uppdatera,
        storlek,
        // Klick: skivan dras upp och vinylen glider halvvägs ur fodralet. Därefter väljs videon,
        // och skivan går tillbaka eftersom samlingen står kvar.
        dra(i, klar) {
          const post = api.lista()[i];
          const el = post && element.get(post.id);
          if (!el) { klar(); return; }
          el.classList.add('drar');
          draTimer = setTimeout(() => { el.classList.remove('drar'); klar(); }, api.reducerad ? 120 : 420);
        },
        // Rivs vyn (t.ex. Esc) medan skivan dras upp ska videon inte väljas efteråt.
        riv() { clearTimeout(vantar); vantar = null; clearTimeout(draTimer); draTimer = null; element.clear(); },
      };
    },
  };
})();
