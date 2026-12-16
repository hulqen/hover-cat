// VHS-hyllan: samlingens andra vy. Videorna står som VHS-kassetter med ryggen utåt i en bokhylla.
// Varje kassett har ett litet omslag överst på ryggen och en handskriven etikett med titel och kanal.
// Hyllan får så många hyllplan som behövs och scrollar lodrätt. Hovring drar ut kassetten en bit och
// visar omslaget större. Klick drar ut den mer, och sedan väljs videon.
// Bara kassetterna på hyllplanen nära det synliga finns i DOM, så att även långa samlingar går jämnt.
// Registrerar sig i hc.samlingsvyer (se samling.js). Utseendet står i vhs.css.
(function () {
  const hc = (window.hc = window.hc || {});
  const vyer = (hc.samlingsvyer = hc.samlingsvyer || {});
  const EXTRA_PLAN = 1;          // så många hyllplan ovanför och under det synliga ritas också
  const VAXLARE = 36;            // växlaren uppe till höger tar så mycket plats överst

  // Hyllans scrolläge sparas när vyn rivs, så att Johan kommer tillbaka till samma ställe
  // efter att ha provat skivbacken. Gäller bara om den aktuella kassetten fortfarande syns där.
  let sparat = null;

  function hash(id) {
    let h = 0;
    for (let i = 0; i < id.length; i++) h = (h * 31 + id.charCodeAt(i)) >>> 0;
    return h;
  }

  // Fodralens färger. Svart plast är vanligast, som i en riktig hylla.
  const HYLSOR = ['svart', 'svart', 'svart', 'svart', 'bla', 'rod', 'gradde', 'senap', 'gron'];
  const REMSOR = ['#c4392f', '#2f6fb0', '#e0a526', '#3d8a5a', '#7b4fa0'];

  vyer.vhs = {
    skapa(yta, api) {
      yta.innerHTML = '<div class="vhs-vagg"><div class="vhs-innehall"></div></div>'
        + '<div class="vhs-omslag" aria-hidden="true"><div class="vhs-ostor"><img alt="" draggable="false"></div>'
        + '<div class="vhs-otitel"></div><div class="vhs-okanal"></div></div>';
      const vagg = yta.querySelector('.vhs-vagg');
      const innehall = yta.querySelector('.vhs-innehall');
      const omslag = yta.querySelector('.vhs-omslag');
      const oimg = omslag.querySelector('img');
      const otitel = omslag.querySelector('.vhs-otitel');
      const okanal = omslag.querySelector('.vhs-okanal');

      const element = new Map();   // id → kassettens element
      const plan = [];             // hyllplanens element
      // Mått i hela punkter. Sätts i storlek().
      let B = 0, H = 0, h = 100, w = 20, g = 2, per = 1, vanster = 0, T = VAXLARE, R = 130, luft = 16, tjock = 8;
      let hovrad = -1;           // kassetten under muspekaren
      let tangentlage = false;   // senaste bläddringen gjordes med tangenterna
      let franScroll = false;    // indexet ändrades av att Johan scrollade, så hyllan ska inte flyttas
      let senasteIndex = -1;
      let scrollVantar = null, ritVantar = 0, draTimer = null;

      const rad = (i) => Math.floor(i / per);
      const lage = (i) => ({ x: vanster + (i % per) * (w + g), y: T + rad(i) * R + luft });

      function nyKassett(post) {
        const el = document.createElement('div');
        el.className = 'vhs-kassett';
        el.dataset.id = post.id;
        const k = hash(post.id);
        el.innerHTML = '<div class="vhs-rygg"><div class="vhs-bild"></div>'
          + '<div class="vhs-etikett"><span class="vhs-titel"></span><span class="vhs-kanal"></span></div>'
          + '<div class="vhs-marke">E-180</div></div>';
        const rygg = el.firstChild;
        rygg.classList.add('hylsa-' + HYLSOR[k % HYLSOR.length]);
        rygg.style.setProperty('--remsa', REMSOR[(k >>> 4) % REMSOR.length]);
        // Etiketten sitter lite snett, olika för varje kassett, som när den klistrats på för hand.
        rygg.style.setProperty('--lutning', (((k >>> 8) % 7) - 3) * 0.35 + 'deg');
        rygg.style.setProperty('--black', (k >>> 12) % 3 === 0 ? '#1b1a1a' : '#1f2b66');
        el.querySelector('.vhs-titel').textContent = post.titel || post.id;
        el.querySelector('.vhs-kanal').textContent = post.kanal || '';
        const src = api.omslag(post);
        const bild = el.querySelector('.vhs-bild');
        if (src) {
          const img = document.createElement('img');
          img.alt = '';
          img.draggable = false;
          img.decoding = 'async';
          img.onerror = () => { img.remove(); bild.classList.add('saknas'); };
          img.src = src;
          bild.appendChild(img);
        } else {
          bild.classList.add('saknas');
        }
        return el;
      }

      function placera(el, i) {
        const p = lage(i);
        el.style.transform = 'translate(' + p.x + 'px,' + p.y + 'px)';
      }

      // Ritar hyllplanen och kassetterna på de synliga hyllplanen. Kassetter som flyttats
      // (t.ex. när en tagits bort) glider till sin nya plats.
      function rita() {
        ritVantar = 0;
        const lista = api.lista();
        const nu = api.index();
        const rader = Math.max(1, Math.ceil(lista.length / per), Math.ceil((H - T) / R));
        innehall.style.height = (T + rader * R + Math.round(tjock * 1.5)) + 'px';
        while (plan.length < rader) {
          const p = document.createElement('div');
          p.className = 'vhs-plan';
          innehall.insertBefore(p, innehall.firstChild);
          plan.push(p);
        }
        while (plan.length > rader) plan.pop().remove();
        plan.forEach((p, r) => { p.style.top = (T + r * R + luft + h) + 'px'; });

        const top = vagg.scrollTop;
        const forsta = Math.max(0, Math.floor((top - T) / R) - EXTRA_PLAN);
        const sista = Math.floor((top + H - T) / R) + EXTRA_PLAN;
        const fran = forsta * per, till = Math.min(lista.length - 1, (sista + 1) * per - 1);
        const kvar = new Set();
        for (let i = fran; i <= till; i++) {
          const post = lista[i];
          kvar.add(post.id);
          let el = element.get(post.id);
          if (!el) {
            el = nyKassett(post);
            element.set(post.id, el);
            el.style.transition = 'none';
            placera(el, i);
            innehall.appendChild(el);
            void el.offsetWidth;
            el.style.transition = '';
          } else if (Number(el.dataset.i) !== i) {
            placera(el, i);
          }
          el.dataset.i = i;
          el.classList.toggle('aktuell', i === nu);
          el.classList.toggle('hovrad', i === hovrad);
        }
        for (const [id, el] of element) {
          if (!kvar.has(id)) { el.remove(); element.delete(id); }
        }
        visaOmslag();
      }

      function ritaSnart() { if (!ritVantar) ritVantar = requestAnimationFrame(rita); }

      // Det stora omslaget visas bredvid kassetten under muspekaren, eller bredvid den aktuella
      // när Johan bläddrar med tangenterna.
      function visaOmslag() {
        const lista = api.lista();
        const i = hovrad >= 0 ? hovrad : (tangentlage ? api.index() : -1);
        const post = lista[i];
        const el = post && element.get(post.id);
        if (!el || w < 14) { omslag.classList.remove('syns'); return; }
        if (omslag.dataset.id !== post.id) {
          omslag.dataset.id = post.id;
          const src = api.omslag(post);
          omslag.classList.toggle('utanbild', !src);
          oimg.onerror = () => omslag.classList.add('utanbild');
          if (src) oimg.src = src; else oimg.removeAttribute('src');
          otitel.textContent = post.titel || post.id;
          okanal.textContent = post.kanal || '';
        }
        const bredd = Math.round(Math.max(110, Math.min(B * 0.42, 260)));
        omslag.style.width = bredd + 'px';
        const p = lage(i);
        const kx = p.x, ky = p.y - vagg.scrollTop;
        // Till höger om kassetten om det får plats, annars till vänster. Alltid inom ytan.
        let x = kx + w + 10;
        if (x + bredd > B - 6) x = kx - bredd - 10;
        x = Math.max(6, Math.min(B - bredd - 6, x));
        const hojd = omslag.offsetHeight || bredd;
        const y = Math.max(6, Math.min(H - hojd - 6, ky));
        omslag.style.left = Math.round(x) + 'px';
        omslag.style.top = Math.round(y) + 'px';
        omslag.classList.add('syns');
      }

      // Den aktuella kassetten hålls synlig när Johan bläddrar med tangenterna.
      function visaAktuell(mjukt) {
        const nu = api.index();
        if (!api.lista().length) return;
        const y = T + rad(nu) * R;
        const overst = y + luft - VAXLARE + 4;    // kassettens överkant med plats för växlaren
        const nederst = y + R + 4;
        let mal = null;
        if (overst < vagg.scrollTop) mal = overst;
        else if (nederst > vagg.scrollTop + H) mal = nederst - H;
        if (mal === null) return;
        mal = Math.max(0, Math.round(mal));
        if (mjukt && !api.reducerad) vagg.scrollTo({ top: mal, behavior: 'smooth' });
        else vagg.scrollTop = mal;
      }

      function uppdatera() {
        const nu = api.index();
        const bytt = nu !== senasteIndex;
        senasteIndex = nu;
        rita();
        if (bytt && !franScroll) { visaAktuell(true); rita(); }
        franScroll = false;
      }

      function storlek() {
        B = yta.clientWidth; H = yta.clientHeight;
        if (!B || !H) return;
        // Kassettens höjd följer ytans höjd men hålls smal nog för flera kassetter i en stående ruta.
        h = Math.round(Math.max(84, Math.min(H * 0.42, B * 0.5, 210)));
        w = Math.max(18, Math.round(h * 0.19));
        g = Math.max(2, Math.round(w * 0.08));
        const sidor = Math.max(12, Math.round(w * 0.6));
        per = Math.max(1, Math.floor((B - 2 * sidor + g) / (w + g)));
        vanster = Math.round((B - (per * (w + g) - g)) / 2);
        luft = Math.round(h * 0.17);
        tjock = Math.max(8, Math.round(h * 0.075));
        T = VAXLARE - luft + 6;
        if (T < 4) T = 4;
        R = luft + h + tjock + Math.round(h * 0.06);
        const v = yta;
        v.style.setProperty('--h', h + 'px');
        v.style.setProperty('--w', w + 'px');
        v.style.setProperty('--tjock', tjock + 'px');
        v.style.setProperty('--sidor', sidor + 'px');
        vagg.classList.toggle('smal', w < 26);
        for (const el of element.values()) { el.style.transition = 'none'; el.dataset.i = -1; }
        rita();
        visaAktuell(false);
        rita();
        senasteIndex = api.index();
        void innehall.offsetWidth;
        for (const el of element.values()) el.style.transition = '';
      }

      function kassettFor(e) {
        const el = e.target.closest && e.target.closest('.vhs-kassett');
        return el ? Number(el.dataset.i) : -1;
      }

      yta.addEventListener('click', (e) => {
        const i = kassettFor(e);
        if (i < 0) return;
        api.sattIndex(i);
        api.valj(i);
      });
      yta.addEventListener('contextmenu', (e) => {
        e.preventDefault();
        const i = kassettFor(e);
        if (i >= 0) api.meny(i, e.clientX, e.clientY);
      });
      yta.addEventListener('mouseover', (e) => {
        const i = kassettFor(e);
        if (i === hovrad) return;
        tangentlage = false;
        hovrad = i;
        for (const el of element.values()) el.classList.toggle('hovrad', Number(el.dataset.i) === i);
        visaOmslag();
      });
      yta.addEventListener('mouseleave', () => {
        hovrad = -1;
        for (const el of element.values()) el.classList.remove('hovrad');
        visaOmslag();
      });

      // Scroll: hyllan ritas om, och har den aktuella kassetten scrollats ur sikte blir en kassett
      // i samma spalt på det översta synliga hyllplanet den aktuella. Då tappas inte läget när vyn byts.
      vagg.addEventListener('scroll', () => {
        ritaSnart();
        clearTimeout(scrollVantar);
        scrollVantar = setTimeout(() => {
          const lista = api.lista();
          if (!lista.length) return;
          const nu = api.index();
          const y = T + rad(nu) * R;
          if (y + luft >= vagg.scrollTop && y + R <= vagg.scrollTop + H) return;
          const forsta = Math.max(0, Math.ceil((vagg.scrollTop - T - luft + VAXLARE) / R));
          const ny = Math.min(lista.length - 1, forsta * per + (nu % per));
          if (ny === nu) return;
          franScroll = true;
          tangentlage = false;
          api.sattIndex(ny);
          franScroll = false;
        }, 160);
      }, { passive: true });

      // Bokhyllan ritas när ytan har sina mått. Det sparade scrollläget används om det fortfarande
      // visar den aktuella kassetten, annars hamnar den aktuella kassetten i bild.
      const start = sparat;
      sparat = null;

      return {
        uppdatera,
        storlek() {
          const forsta = !B;
          storlek();
          if (forsta && start) {
            vagg.scrollTop = start.top;
            rita();
            visaAktuell(false);
            rita();
            senasteIndex = api.index();
          }
        },
        tangent(e) {
          const steg = { ArrowUp: -per, ArrowDown: per, ArrowLeft: -1, ArrowRight: 1, Home: -Infinity, End: Infinity }[e.key];
          if (steg === undefined) return false;
          tangentlage = true;
          hovrad = -1;
          const n = api.lista().length;
          if (!n) return true;
          const nu = api.index();
          let ny = steg === -Infinity ? 0 : steg === Infinity ? n - 1 : nu + steg;
          // Uppåt och nedåt stannar vid första och sista hyllplanet i stället för att hoppa förbi.
          if (ny < 0) ny = e.key === 'ArrowUp' ? nu : 0;
          if (ny > n - 1) ny = (e.key === 'ArrowDown' && rad(n - 1) === rad(nu)) ? nu : n - 1;
          if (ny === nu) { visaOmslag(); return true; }
          api.sattIndex(ny);
          return true;
        },
        // Klick: kassetten dras ut ur hyllan. Därefter väljs videon, och kassetten går tillbaka
        // eftersom samlingen står kvar.
        dra(i, klar) {
          const post = api.lista()[i];
          const el = post && element.get(post.id);
          if (!el) { klar(); return; }
          el.classList.add('drar');
          draTimer = setTimeout(() => { el.classList.remove('drar'); klar(); }, api.reducerad ? 120 : 380);
        },
        riv() {
          ['--h', '--w', '--tjock', '--sidor'].forEach((n) => yta.style.removeProperty(n));
          sparat = B ? { top: vagg.scrollTop } : null;
          clearTimeout(scrollVantar);
          clearTimeout(draTimer);
          if (ritVantar) cancelAnimationFrame(ritVantar);
          element.clear();
        },
      };
    },
  };
})();
