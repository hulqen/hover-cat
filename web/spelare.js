// Spelarbryggan: håller reda på vilken video som spelas i YouTube-iframen (#video) och styr ljudet, med postMessage.
//
// hc.aktuellVideo  {id, titel, kanal} för videon som faktiskt spelas (även när en spellista gått vidare), annars null.
// hc.ljud(pa)      slår på (true) eller stänger av (false) ljudet. Valet tillämpas igen när spelaren är klar och
//                  varje gång videon byts. Ingen av delarna ändrar ljudet förrän sidan har fått ett val.
// hc.volym(v)      sätter volymen 0–100. Tillämpas som ljudet, men väntar medan ljudet är avstängt.
// hc.aldrigLjud    true i testbygget: unMute skickas aldrig till spelaren.
//
// Iframen måste ha enablejsapi=1. Ändras aktuellVideo skickas den till appen (hcSpelare), som uppdaterar bokmärkesknappen.
// Skriptet ligger direkt i sidan (se webfil i main.swift), eftersom WebKit spärrar skript från hcres:// på en https-sida.
(function () {
  const hc = (window.hc = window.hc || {});
  const YT = 'https://www.youtube.com';
  let data = {};          // senast kända videoData
  let tyst = null;        // Johans val från appen. null tills appen sagt något.
  let volym = null;       // 0–100. null: spelarens egen volym gäller.
  hc.aktuellVideo = null;

  function iframe() { return document.getElementById('video'); }

  function skicka(meddelande) {
    const f = iframe();
    if (!f || !f.contentWindow) return;
    try { f.contentWindow.postMessage(JSON.stringify(meddelande), YT); } catch (e) {}
  }

  function kommando(namn, args) { skicka({ event: 'command', func: namn, args: args || '' }); }

  function logg(t) { try { webkit.messageHandlers.hcLog.postMessage(t); } catch (e) {} }

  function tillampaVolym() {
    if (tyst !== false || volym === null) return;
    kommando('setVolume', [volym]);
    if (hc.aldrigLjud) kommando('mute');
  }

  function tillampaLjud() {
    if (tyst === null) return;
    tillampaVolym();   // före unMute, så att ljudet inte hinner höras på fel nivå
    if (!tyst && hc.aldrigLjud) { logg('ljud: unMute (spärrat i testbygget)'); return; }
    const namn = tyst ? 'mute' : 'unMute';
    logg('ljud: ' + namn);
    kommando(namn);
  }

  hc.ljud = function (pa) {
    tyst = !pa;
    tillampaLjud();
  };

  hc.volym = function (v) {
    volym = v;
    tillampaVolym();
  };

  // Spelaren börjar skicka infoDelivery först när vi sagt att vi lyssnar.
  let fatt = false;
  function lyssna() { skicka({ event: 'listening', id: 1, channel: 'widget' }); }

  function meldaAktuell() {
    const v = data.video_id ? { id: data.video_id, titel: data.title || '', kanal: data.author || '' } : null;
    const gammal = hc.aktuellVideo;
    if (gammal && v && gammal.id === v.id && gammal.titel === v.titel && gammal.kanal === v.kanal) return;
    if (!gammal && !v) return;
    hc.aktuellVideo = v;
    try { webkit.messageHandlers.hcSpelare.postMessage(JSON.stringify(v)); } catch (e) {}
  }

  window.addEventListener('message', (e) => {
    if (e.origin !== YT) return;
    const f = iframe();
    if (!f || e.source !== f.contentWindow) return;
    let m;
    try { m = typeof e.data === 'string' ? JSON.parse(e.data) : e.data; } catch (x) { return; }
    if (!m || (m.event !== 'infoDelivery' && m.event !== 'initialDelivery')) return;
    // Första svaret: spelaren är klar och tar emot kommandon.
    if (!fatt) { fatt = true; tillampaLjud(); }
    const info = m.info || {};
    if (info.videoData) {
      // Ny video (t.ex. när spellistan går vidare): börja om, så att den gamla titeln inte följer med det nya id:t.
      const nyttId = info.videoData.video_id;
      const bas = nyttId && nyttId !== data.video_id ? {} : data;
      const bytt = nyttId && nyttId !== data.video_id && data.video_id;
      data = Object.assign({}, bas, info.videoData);
      meldaAktuell();
      if (bytt) tillampaLjud();
    }
  });

  function koppla() {
    const f = iframe();
    if (!f || f.tagName !== 'IFRAME') return;   // startsidan har ingen iframe
    f.addEventListener('load', lyssna);
    lyssna();
    // Spelaren kan vara sen att lyssna. Försök tills den svarat.
    const t = setInterval(() => { if (fatt) clearInterval(t); else lyssna(); }, 500);
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', koppla); else koppla();
})();
