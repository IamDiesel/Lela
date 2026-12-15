#include "WebHaEditor.h"
#include "WebSetupLogic.h"
#include "SharedData.h"
#include "HaConfigLogic.h"
#include "HaEntityCatalog.h"
#include "HaEntityCache.h"
#include "HaWebsocketLogic.h"
#include "HaPsramAllocator.h"
#include "ViewHomeAssistant.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include "I18n.h"
#include <LittleFS.h>
#include <ArduinoJson.h>

namespace {

static const char HA_EDITOR_HTML[] PROGMEM = R"HTML(<!DOCTYPE html>
<html lang="de">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width,initial-scale=1.0">
<title>Lela OS – HA Konfigurator</title>
<style>
:root{
  --bg:#0f1318;--card:#191f27;--card2:#232b36;--border:#2e3846;--text:#f1f5f9;--muted:#94a3b8;
  --accent:#0ea5e9;--ok:#22c55e;--danger:#ef4444;--warn:#f59e0b;
}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--text);font-family:'Segoe UI',system-ui,sans-serif;font-size:14px}
header{display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:10px;padding:12px 16px;background:var(--card);border-bottom:1px solid var(--border);position:sticky;top:0;z-index:20}
.title{display:flex;align-items:center;gap:10px;font-weight:700;font-size:17px}
.title a{color:var(--muted);text-decoration:none;font-size:13px;font-weight:500;padding:4px 8px;border:1px solid var(--border);border-radius:8px}
.bar{display:flex;flex-wrap:wrap;align-items:center;gap:8px}
select,input,textarea,button{font:inherit;color:var(--text)}
select,input[type=text],input[type=number],textarea{background:var(--card2);border:1px solid var(--border);border-radius:8px;padding:7px 9px;width:100%}
select:focus,input:focus,textarea:focus{outline:none;border-color:var(--accent)}
button{background:var(--card2);border:1px solid var(--border);border-radius:8px;padding:7px 12px;cursor:pointer;font-weight:600;white-space:nowrap}
button:hover{border-color:var(--accent)}
.btn-primary{background:var(--accent);border-color:var(--accent);color:#fff}
.btn-ok{background:var(--ok);border-color:var(--ok);color:#082012}
.btn-danger{background:#5c1d22;border-color:#8f2932;color:#fecaca}
.btn-sm{padding:4px 8px;font-size:12px}
.tabs-bar{display:flex;flex-wrap:wrap;align-items:center;gap:6px;padding:10px 16px;background:#141920;border-bottom:1px solid var(--border)}
.tab-btn{padding:6px 12px;border-radius:99px;background:var(--card2);border:1px solid var(--border)}
.tab-btn.active{background:var(--accent);border-color:var(--accent);color:#fff}
.main{display:grid;grid-template-columns:1fr 390px;gap:14px;padding:14px;align-items:start}
@media(max-width:1080px){.main{grid-template-columns:1fr}}
.canvas-panel{background:var(--card);border:1px solid var(--border);border-radius:14px;padding:12px;overflow:hidden}
.canvas-head{display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:8px;margin-bottom:10px}
.canvas-wrap{position:relative;width:100%;overflow-y:auto;overflow-x:hidden;border-radius:10px;border:1px solid var(--border);background:#090c10;touch-action:pan-y}
.canvas-sizer{position:relative;width:100%;overflow:hidden}
.canvas{position:relative;width:1280px;min-height:640px;transform-origin:0 0;background-image:linear-gradient(to right,rgba(255,255,255,.04) 1px,transparent 1px),linear-gradient(to bottom,rgba(255,255,255,.04) 1px,transparent 1px);background-size:20px 20px}
.fold-line{position:absolute;left:0;right:0;top:640px;border-top:2px dashed rgba(56,189,248,.45);pointer-events:none;z-index:2;display:none}
.fold-tag{position:absolute;right:8px;top:-20px;font-size:11px;padding:1px 7px;border-radius:6px;background:rgba(15,23,42,.85);color:#7dd3fc}
.fmt-bar{display:none;align-items:center;justify-content:space-between;flex-wrap:wrap;gap:8px;padding:8px 12px;margin-bottom:8px;border-radius:10px;background:rgba(245,158,11,.14);border:1px solid var(--warn);font-size:13px}
.fmt-bar.show{display:flex}
.canvas.fmt-mode .tile{cursor:crosshair}
.tile.fmt-src{outline:2px dashed var(--warn);outline-offset:2px}
.tile.fmt-flash{box-shadow:0 0 0 3px var(--ok)!important;border-color:var(--ok)!important}
.btn-warn{background:#78350f;border-color:var(--warn);color:#fef3c7}
.tile{position:absolute;border:2px solid #354152;border-radius:16px;background:#1c2026;padding:8px;display:flex;flex-direction:column;justify-content:space-between;user-select:none;touch-action:none;cursor:grab;overflow:hidden}
.tile:active{cursor:grabbing}
.tile.sel{border-color:#38bdf8;box-shadow:0 0 0 2px rgba(56,189,248,.35)}
.tile-top{display:flex;align-items:center;justify-content:space-between;gap:6px}
.tile-badge{font-size:11px;padding:2px 7px;border-radius:99px;background:rgba(255,255,255,.09);color:var(--muted);max-width:110px;overflow:hidden;text-overflow:ellipsis}
.tile-dot{width:12px;height:12px;border-radius:99px;flex-shrink:0}
.tile-name{font-weight:600;font-size:14px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;text-align:center}
.tile-ent{font-size:11px;color:var(--muted);white-space:nowrap;overflow:hidden;text-overflow:ellipsis;text-align:center}
.resize-h{position:absolute;right:0;bottom:0;width:22px;height:22px;cursor:nwse-resize;touch-action:none;background:linear-gradient(135deg,transparent 50%,rgba(56,189,248,.6) 50%);border-bottom-right-radius:14px}
.inspector{background:var(--card);border:1px solid var(--border);border-radius:14px;padding:14px;display:flex;flex-direction:column;gap:10px;max-height:calc(100vh - 140px);overflow-y:auto}
@media(max-width:1080px){.inspector{max-height:none}}
.sec{border-top:1px solid var(--border);padding-top:10px;display:flex;flex-direction:column;gap:8px}
.sec-title{font-size:12px;font-weight:700;text-transform:uppercase;letter-spacing:.05em;color:var(--muted)}
.grid2{display:grid;grid-template-columns:1fr 1fr;gap:8px}
.grid3{display:grid;grid-template-columns:1fr 1fr 1fr;gap:8px}
.fld{display:flex;flex-direction:column;gap:4px}
.fld label{font-size:12px;color:var(--muted)}
.row{display:flex;align-items:center;gap:8px}
.ac-wrap{position:relative}
.ac-list{position:absolute;left:0;right:0;top:100%;margin-top:2px;background:#11161d;border:1px solid var(--accent);border-radius:8px;max-height:190px;overflow-y:auto;z-index:40;display:none}
.ac-item{padding:7px 9px;cursor:pointer;border-bottom:1px solid var(--border);font-size:12px}
.ac-item:hover{background:var(--card2)}
.ac-item small{display:block;color:var(--muted)}
.cond-row{display:grid;grid-template-columns:1fr 68px 80px 30px;gap:4px;align-items:center}
.toast{position:fixed;right:16px;bottom:16px;padding:10px 14px;border-radius:10px;background:#1e293b;border:1px solid var(--accent);color:#fff;z-index:60;display:none;font-weight:600}
.muted{color:var(--muted);font-size:12px}
</style>
</head>
<body>
<header>
  <div class="title">
    <span>Lela OS · HA Konfigurator</span>
    <a href="/">← Setup</a>
  </div>
  <div class="bar">
    <select id="selStyle" style="width:auto" title="Kachelstil" onchange="saveAppearance()">
      <option value="0">1. Standard Kachel</option>
      <option value="1">2. Weich &amp; Rund</option>
      <option value="2">3. Farbstark</option>
      <option value="3">4. Nordisch Klar</option>
      <option value="4">5. Wand-Kontrast</option>
      <option value="5">6. Wohnlich Warm</option>
    </select>
    <select id="selPalette" style="width:auto" title="Standard-Farbpalette" onchange="saveAppearance()">
      <option value="0">Modern Klassisch</option>
      <option value="1">Wohnlich Warm</option>
      <option value="2">Leuchtend</option>
      <option value="3">Nordisch Sanft</option>
      <option value="4">Ozean &amp; Smaragd</option>
      <option value="5">Abendrot</option>
      <option value="6">Signalkontrast</option>
      <option value="7">Graphit Akzent</option>
    </select>
    <label class="row" style="font-size:12px;color:var(--muted);cursor:pointer">
      <input type="checkbox" id="chkAdapt" style="width:auto" onchange="saveAppearance()"> Gegenfarben
    </label>
    <button onclick="loadAll()">Neu laden</button>
    <button class="btn-ok" onclick="saveConfig()">Speichern &amp; auf Tab5 anwenden</button>
    <button class="btn-danger" onclick="stopServer()">Server beenden</button>
  </div>
</header>

<div class="tabs-bar" id="tabsBar"></div>

<div class="main">
  <div class="canvas-panel">
    <div class="canvas-head">
      <div class="bar">
        <button class="btn-primary" onclick="addNewWidget()">+ Widget hinzufügen</button>
        <select id="newType" style="width:auto"></select>
        <button id="btnFmtPaint" onclick="toggleFormatPaint()" disabled title="Formatattribute des gewählten Widgets auf andere übertragen">Format übertragen</button>
      </div>
      <div class="muted" id="canvasInfo">1280 × 640 px · Ziehen = Position · Ecke unten rechts = Größe</div>
    </div>
    <div class="fmt-bar" id="fmtBar">
      <span id="fmtBarTxt">Format-Übertragung aktiv: Ziel-Widget anklicken</span>
      <div class="row">
        <label class="row" style="font-size:12px;cursor:pointer">
          <input type="checkbox" id="chkFmtSize" style="width:auto" onchange="fmtIncSize=this.checked"> inkl. Größe (B×H)
        </label>
        <button class="btn-sm" onclick="stopFormatPaint()">Fertig (Esc)</button>
      </div>
    </div>
    <div class="canvas-wrap" id="canvasWrap">
      <div class="canvas-sizer" id="canvasSizer">
        <div class="canvas" id="canvas"></div>
      </div>
    </div>
  </div>

  <aside class="inspector" id="inspector">
    <div class="muted">Klicke auf eine Kachel links oder füge rechts oben ein neues Widget hinzu.</div>
  </aside>
</div>

<div class="toast" id="toast"></div>

<script>
const TYPES = [
  'light','action','sensor','binary_sensor','weather','climate','cover','fan',
  'humidifier','water_heater','valve','lawn_mower','siren','remote','update',
  'lock','alarm_control_panel','timer','date','todo','calendar','markdown',
  'history_graph','power_flow','energy','media_player','vacuum','select',
  'number','text','map','remote_pad','folder'
];
const PALETTE_DEF = [
  '#FFB300','#F3B659','#FFD166','#E5C07B','#F5B742','#F6AD55','#FACC15','#60A5FA'
];
let cfg = { tabs: [] };
let curTab = 0;
let selIdx = -1;
let scale = 1;
let canvasH = 640;
let entTimer = null;
let fmtSrc = null;
let fmtSrcRef = null;
let fmtIncSize = false;

function esc(s){return String(s==null?'':s).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;').replace(/"/g,'&quot;');}
function toast(msg, err){
  const t = document.getElementById('toast');
  t.textContent = msg;
  t.style.borderColor = err ? 'var(--danger)' : 'var(--ok)';
  t.style.display = 'block';
  clearTimeout(t._tm);
  t._tm = setTimeout(()=>t.style.display='none', 3200);
}

function initTypeSelect(){
  document.getElementById('newType').innerHTML = TYPES.map(t=>`<option value="${t}">${t}</option>`).join('');
}

async function loadAll(){
  try{
    const [cr, ar] = await Promise.all([
      fetch('/api/ha/config',{cache:'no-store'}),
      fetch('/api/ha/appearance',{cache:'no-store'})
    ]);
    if(cr.ok){
      const d = await cr.json();
      if(d && Array.isArray(d.tabs)) cfg = d;
    }
    if(ar.ok){
      const a = await ar.json();
      document.getElementById('selStyle').value = a.style ?? 0;
      document.getElementById('selPalette').value = a.palette ?? 0;
      document.getElementById('chkAdapt').checked = (a.auto_adapt !== false);
    }
    if(!cfg.tabs.length) cfg.tabs.push({name:'Wohnen',widgets:[]});
    if(curTab >= cfg.tabs.length) curTab = 0;
    selIdx = -1;
    renderTabs();
    renderCanvas();
    renderInspector();
    // Katalog still im Hintergrund anstossen
    fetch('/api/ha/entities?q=').catch(()=>{});
  }catch(e){
    toast('Laden fehlgeschlagen: ' + e.message, true);
  }
}

async function saveAppearance(){
  try{
    const body = {
      style: parseInt(document.getElementById('selStyle').value,10)||0,
      palette: parseInt(document.getElementById('selPalette').value,10)||0,
      auto_adapt: document.getElementById('chkAdapt').checked
    };
    const r = await fetch('/api/ha/appearance',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body)});
    if(!r.ok) throw new Error('HTTP '+r.status);
    renderCanvas();
    toast('Design auf Tab5 aktualisiert');
  }catch(e){toast('Design-Fehler: '+e.message,true);}
}

async function saveConfig(){
  try{
    const r = await fetch('/api/ha/config',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(cfg)});
    const j = await r.json().catch(()=>({ok:r.ok}));
    if(!r.ok || !j.ok) throw new Error(j.error || ('HTTP '+r.status));
    toast('Gespeichert & Tab5 lädt neu!');
  }catch(e){toast('Speichern fehlgeschlagen: '+e.message,true);}
}

async function stopServer(){
  if(!confirm('HA Web-Konfigurator auf dem Tab5 wirklich beenden?')) return;
  try{
    await fetch('/api/ha/editor/stop',{method:'POST'});
    toast('Web-Server auf dem Tab5 beendet.');
  }catch(e){
    toast('Web-Server wurde beendet.');
  }
}

function renderTabs(){
  const bar = document.getElementById('tabsBar');
  let h = cfg.tabs.map((t,i)=>`
    <button class="tab-btn ${i===curTab?'active':''}" onclick="switchTab(${i})">${esc(t.name)}</button>
  `).join('');
  h += `<button class="btn-sm" onclick="addTab()">+ Tab</button>`;
  h += `<button class="btn-sm" onclick="renameTab()">Umbenennen</button>`;
  h += `<button class="btn-sm" onclick="moveTab(-1)">←</button>`;
  h += `<button class="btn-sm" onclick="moveTab(1)">→</button>`;
  if(cfg.tabs.length>1) h += `<button class="btn-sm btn-danger" onclick="delTab()">Tab löschen</button>`;
  bar.innerHTML = h;
}
function switchTab(i){curTab=i;selIdx=-1;renderTabs();renderCanvas();renderInspector();}
function addTab(){const n=prompt('Neuer Tab-Name:','Neuer Tab');if(!n)return;cfg.tabs.push({name:n.trim()||'Tab',widgets:[]});curTab=cfg.tabs.length-1;selIdx=-1;renderTabs();renderCanvas();renderInspector();}
function renameTab(){const n=prompt('Tab umbenennen:',cfg.tabs[curTab].name);if(!n)return;cfg.tabs[curTab].name=n.trim()||cfg.tabs[curTab].name;renderTabs();}
function moveTab(d){const n=curTab+d;if(n<0||n>=cfg.tabs.length)return;const t=cfg.tabs[curTab];cfg.tabs[curTab]=cfg.tabs[n];cfg.tabs[n]=t;curTab=n;renderTabs();}
function delTab(){if(cfg.tabs.length<=1)return;if(!confirm('Tab "'+cfg.tabs[curTab].name+'" wirklich löschen?'))return;cfg.tabs.splice(curTab,1);curTab=Math.max(0,curTab-1);selIdx=-1;renderTabs();renderCanvas();renderInspector();}

function calcCanvasHeight(minExtra=0){
  const ws = (cfg.tabs[curTab]&&cfg.tabs[curTab].widgets)||[];
  let maxB = 640;
  for(const w of ws){
    const b = (w.y|0) + (w.h||105);
    if(b > maxB) maxB = b;
  }
  const needed = (maxB > 640) ? (maxB + 120) : 640;
  return Math.max(needed, minExtra, 640);
}

let prevOverScroll = false;
function applyCanvasSize(h){
  canvasH = Math.max(640, Math.round(h));
  const cv = document.getElementById('canvas');
  const sizer = document.getElementById('canvasSizer');
  const fold = document.getElementById('foldLine');
  const info = document.getElementById('canvasInfo');
  if(cv) cv.style.height = canvasH + 'px';
  if(sizer) sizer.style.height = Math.round(canvasH * scale) + 'px';
  if(fold) fold.style.display = (canvasH > 640) ? 'block' : 'none';
  if(info){
    info.textContent = (canvasH > 640)
      ? `1280 × ${canvasH} px (Scrollbar) · Ziehen = Position · Ecke unten rechts = Größe`
      : '1280 × 640 px · Ziehen = Position · Ecke unten rechts = Größe';
  }
  const over = (canvasH > 640);
  if(over !== prevOverScroll){
    prevOverScroll = over;
    fitCanvas();
  }
}

function fitCanvas(){
  const wrap = document.getElementById('canvasWrap');
  const cv = document.getElementById('canvas');
  const w = wrap.clientWidth || 640;
  scale = w / 1280;
  cv.style.transform = `scale(${scale})`;
  wrap.style.height = Math.round(640 * scale) + 'px';
  applyCanvasSize(canvasH);
}
window.addEventListener('resize', fitCanvas);

function updateFmtUi(){
  const btn = document.getElementById('btnFmtPaint');
  const bar = document.getElementById('fmtBar');
  const txt = document.getElementById('fmtBarTxt');
  const cv = document.getElementById('canvas');
  if(btn){
    btn.disabled = (!fmtSrc && selIdx < 0);
    btn.classList.toggle('btn-warn', !!fmtSrc);
    btn.textContent = fmtSrc ? 'Format übertragen (aktiv)' : 'Format übertragen';
  }
  if(bar) bar.classList.toggle('show', !!fmtSrc);
  if(txt && fmtSrc) txt.textContent = `Format von „${fmtSrc.srcName}“ aktiv – Ziel-Widget anklicken (auch in anderem Tab)`;
  if(cv) cv.classList.toggle('fmt-mode', !!fmtSrc);
}

function toggleFormatPaint(){
  if(fmtSrc){ stopFormatPaint(); return; }
  if(selIdx < 0 || !cfg.tabs[curTab] || !cfg.tabs[curTab].widgets[selIdx]){
    toast('Bitte zuerst ein Quell-Widget auswählen.', true);
    return;
  }
  const w = cfg.tabs[curTab].widgets[selIdx];
  fmtSrcRef = w;
  fmtSrc = {
    srcName: w.name || w.entity || ('Widget #' + (selIdx+1)),
    srcType: w.type,
    w: w.w || 160,
    h: w.h || 105,
    color_on: w.color_on || '',
    color_off: w.color_off || '',
    color_adapt: w.color_adapt,
    icon_align: w.icon_align,
    text_align: w.text_align,
    state_align: w.state_align,
    icon_margin: w.icon_margin,
    text_margin: w.text_margin,
    state_margin: w.state_margin,
    snap_to_grid: w.snap_to_grid,
    sensor_look: w.sensor_look,
    show_chart: w.show_chart,
    chart_w_pct: w.chart_w_pct,
    chart_h_pct: w.chart_h_pct,
    chart_x_ofs: w.chart_x_ofs,
    chart_y_ofs: w.chart_y_ofs
  };
  renderCanvas();
  updateFmtUi();
}

function stopFormatPaint(){
  if(!fmtSrc) return;
  fmtSrc = null;
  fmtSrcRef = null;
  renderCanvas();
  updateFmtUi();
}

function applyFormatTo(idx){
  if(!fmtSrc) return;
  const target = cfg.tabs[curTab].widgets[idx];
  if(!target) return;
  if(fmtSrc.color_on) target.color_on = fmtSrc.color_on; else delete target.color_on;
  if(fmtSrc.color_off) target.color_off = fmtSrc.color_off; else delete target.color_off;
  if(fmtSrc.color_adapt === false) target.color_adapt = false; else delete target.color_adapt;
  const copyKeys = ['icon_align','text_align','state_align','icon_margin','text_margin','state_margin','snap_to_grid'];
  for(const k of copyKeys){
    if(fmtSrc[k] !== undefined) target[k] = fmtSrc[k]; else delete target[k];
  }
  if(fmtSrc.srcType === 'sensor' && target.type === 'sensor'){
    for(const k of ['sensor_look','show_chart','chart_w_pct','chart_h_pct','chart_x_ofs','chart_y_ofs']){
      if(fmtSrc[k] !== undefined) target[k] = fmtSrc[k]; else delete target[k];
    }
  }
  if(fmtIncSize){
    target.w = fmtSrc.w;
    target.h = fmtSrc.h;
    target.x = Math.min(target.x|0, Math.max(0, 1280 - target.w));
  }
  selIdx = idx;
  renderCanvas();
  renderInspector();
  const tel = document.querySelector(`.tile[data-idx="${idx}"]`);
  if(tel){ tel.classList.add('fmt-flash'); setTimeout(()=>tel.classList.remove('fmt-flash'), 450); }
  toast(`Format auf „${target.name || target.entity || ('Widget #' + (idx+1))}“ übertragen`);
}

window.addEventListener('keydown', e => {
  if(e.key === 'Escape' && fmtSrc) stopFormatPaint();
});

function renderCanvas(){
  const targetH = calcCanvasHeight();
  canvasH = targetH;
  fitCanvas();
  const cv = document.getElementById('canvas');
  const ws = (cfg.tabs[curTab]&&cfg.tabs[curTab].widgets)||[];
  const palCol = PALETTE_DEF[parseInt(document.getElementById('selPalette').value,10)||0] || '#03A9F4';
  cv.innerHTML = ws.map((w,idx)=>{
    const col = (w.color_on && w.color_on.startsWith('#')) ? w.color_on : palCol;
    const isSrc = (fmtSrc && fmtSrcRef === w);
    const cls = 'tile' + (idx===selIdx?' sel':'') + (isSrc?' fmt-src':'');
    return `<div class="${cls}" data-idx="${idx}" style="left:${w.x|0}px;top:${w.y|0}px;width:${w.w||160}px;height:${w.h||105}px">
      <div class="tile-top"><span class="tile-badge">${esc(w.type)}</span><span class="tile-dot" style="background:${esc(col)}"></span></div>
      <div class="tile-name">${esc(w.name||w.entity||'Ohne Namen')}</div>
      <div class="tile-ent">${esc(w.entity||'')}</div>
      <div class="resize-h" data-ridx="${idx}"></div>
    </div>`;
  }).join('') + `<div class="fold-line" id="foldLine" style="display:${canvasH>640?'block':'none'}"><span class="fold-tag">640 px (ab hier Scrollbereich)</span></div>`;

  applyCanvasSize(canvasH);
  updateFmtUi();

  cv.querySelectorAll('.tile').forEach(el=>{
    el.addEventListener('pointerdown', startDrag);
  });
  cv.querySelectorAll('.resize-h').forEach(el=>{
    el.addEventListener('pointerdown', startResize);
  });
}

function startDrag(e){
  if(e.target.classList.contains('resize-h')) return;
  e.stopPropagation();
  const idx = parseInt(e.currentTarget.dataset.idx,10);
  if(fmtSrc){
    e.preventDefault();
    applyFormatTo(idx);
    return;
  }
  if(selIdx !== idx){selIdx = idx; renderCanvas(); renderInspector();}
  const w = cfg.tabs[curTab].widgets[idx];
  const wrap = document.getElementById('canvasWrap');
  const sizer = document.getElementById('canvasSizer');
  const startScroll = wrap ? wrap.scrollTop : 0;
  const sx = e.clientX, sy = e.clientY, ox = w.x|0, oy = w.y|0;
  const el = document.querySelector(`.tile[data-idx="${idx}"]`);
  const onMove = ev => {
    if(wrap){
      const r = wrap.getBoundingClientRect();
      if(ev.clientY > r.bottom - 36){
        if(sizer && wrap.scrollTop + wrap.clientHeight >= sizer.clientHeight - 20) applyCanvasSize(canvasH + 120);
        wrap.scrollTop += 18;
      } else if(ev.clientY < r.top + 36 && wrap.scrollTop > 0){
        wrap.scrollTop = Math.max(0, wrap.scrollTop - 18);
      }
    }
    const curScroll = wrap ? wrap.scrollTop : 0;
    let nx = ox + (ev.clientX - sx) / scale;
    let ny = oy + ((ev.clientY - sy) + (curScroll - startScroll)) / scale;
    if(w.snap_to_grid !== false){nx = Math.round(nx/10)*10; ny = Math.round(ny/10)*10;}
    nx = Math.max(0, Math.min(1280 - (w.w||160), nx));
    ny = Math.max(0, ny);
    w.x = nx; w.y = ny;
    if(ny + (w.h||105) + 80 > canvasH) applyCanvasSize(ny + (w.h||105) + 120);
    if(el){el.style.left = nx+'px'; el.style.top = ny+'px';}
    const ix=document.getElementById('f_x'), iy=document.getElementById('f_y');
    if(ix) ix.value=nx; if(iy) iy.value=ny;
  };
  const onUp = () => {
    window.removeEventListener('pointermove', onMove);
    window.removeEventListener('pointerup', onUp);
    applyCanvasSize(calcCanvasHeight());
  };
  window.addEventListener('pointermove', onMove);
  window.addEventListener('pointerup', onUp);
}

function startResize(e){
  e.stopPropagation();
  const idx = parseInt(e.currentTarget.dataset.ridx,10);
  selIdx = idx;
  const w = cfg.tabs[curTab].widgets[idx];
  const wrap = document.getElementById('canvasWrap');
  const sizer = document.getElementById('canvasSizer');
  const startScroll = wrap ? wrap.scrollTop : 0;
  const sx = e.clientX, sy = e.clientY, ow = w.w||160, oh = w.h||105;
  const el = document.querySelector(`.tile[data-idx="${idx}"]`);
  const onMove = ev => {
    if(wrap){
      const r = wrap.getBoundingClientRect();
      if(ev.clientY > r.bottom - 36){
        if(sizer && wrap.scrollTop + wrap.clientHeight >= sizer.clientHeight - 20) applyCanvasSize(canvasH + 120);
        wrap.scrollTop += 18;
      }
    }
    const curScroll = wrap ? wrap.scrollTop : 0;
    let nw = ow + (ev.clientX - sx) / scale;
    let nh = oh + ((ev.clientY - sy) + (curScroll - startScroll)) / scale;
    if(w.snap_to_grid !== false){nw = Math.round(nw/10)*10; nh = Math.round(nh/10)*10;}
    nw = Math.max(80, Math.min(1280-(w.x|0), nw));
    nh = Math.max(70, nh);
    w.w = nw; w.h = nh;
    if((w.y|0) + nh + 80 > canvasH) applyCanvasSize((w.y|0) + nh + 120);
    if(el){el.style.width = nw+'px'; el.style.height = nh+'px';}
    const iw=document.getElementById('f_w'), ih=document.getElementById('f_h');
    if(iw) iw.value=nw; if(ih) ih.value=nh;
  };
  const onUp = () => {
    window.removeEventListener('pointermove', onMove);
    window.removeEventListener('pointerup', onUp);
    applyCanvasSize(calcCanvasHeight());
  };
  window.addEventListener('pointermove', onMove);
  window.addEventListener('pointerup', onUp);
}

function addNewWidget(){
  const t = document.getElementById('newType').value;
  let w = 160, h = 105;
  if(['weather','todo','calendar','history_graph','power_flow','energy'].includes(t)){w=340;h=230;}
  else if(['cover','vacuum','climate','water_heater','valve','lawn_mower','timer','humidifier','alarm_control_panel','text','folder'].includes(t)){w=340;h=115;}
  else if(t==='markdown'){w=340;h=160;}
  else if(t==='remote_pad'){w=340;h=210;}
  else if(t==='map'){w=520;h=340;}
  const obj = {entity:'',type:t,x:20,y:20,w:w,h:h,icon_align:2,text_align:5,state_align:9,icon_margin:6,text_margin:6,state_margin:0,snap_to_grid:true};
  if(t==='markdown') obj.md_text = '# Info\n- Bereit';
  if(t==='map'){obj.map_ents=['zone.home'];obj.map_zoom=16;}
  cfg.tabs[curTab].widgets.push(obj);
  selIdx = cfg.tabs[curTab].widgets.length - 1;
  renderCanvas();
  renderInspector();
}

function delSel(){if(selIdx<0)return;cfg.tabs[curTab].widgets.splice(selIdx,1);selIdx=-1;renderCanvas();renderInspector();}
function dupSel(){if(selIdx<0)return;const copy=JSON.parse(JSON.stringify(cfg.tabs[curTab].widgets[selIdx]));copy.x=(copy.x|0)+20;copy.y=(copy.y|0)+20;cfg.tabs[curTab].widgets.push(copy);selIdx=cfg.tabs[curTab].widgets.length-1;renderCanvas();renderInspector();}
function zOrder(front){if(selIdx<0)return;const ws=cfg.tabs[curTab].widgets;const [w]=ws.splice(selIdx,1);if(front){ws.push(w);selIdx=ws.length-1;}else{ws.unshift(w);selIdx=0;}renderCanvas();}

function upd(key, val, rerenderCanvas=true){
  if(selIdx<0) return;
  const w = cfg.tabs[curTab].widgets[selIdx];
  if(val==='' || val===null || val===undefined) delete w[key];
  else w[key] = val;
  if(rerenderCanvas) renderCanvas();
}

function searchEnt(q, boxId, onPick){
  clearTimeout(entTimer);
  const box = document.getElementById(boxId);
  if(!q || q.length<2){if(box)box.style.display='none';return;}
  entTimer = setTimeout(async()=>{
    try{
      const r = await fetch('/api/ha/entities?q='+encodeURIComponent(q));
      const d = await r.json();
      if(!box) return;
      if(!d.ready){
        box.innerHTML = `<div class="ac-item">Katalog lädt von HA... bitte kurz warten</div>`;
        box.style.display='block';
        return;
      }
      if(!d.items || !d.items.length){box.style.display='none';return;}
      box.innerHTML = d.items.map(it=>`<div class="ac-item" data-id="${esc(it.i)}" data-n="${esc(it.n||'')}" data-ic="${esc(it.ic||'')}">${esc(it.n||it.i)}<small>${esc(it.i)}</small></div>`).join('');
      box.style.display='block';
      box.querySelectorAll('.ac-item').forEach(el=>{
        el.onclick=()=>{
          onPick(el.dataset.id, el.dataset.n, el.dataset.ic);
          box.style.display='none';
        };
      });
    }catch(e){}
  }, 220);
}

function renderInspector(){
  const pan = document.getElementById('inspector');
  if(selIdx<0 || !cfg.tabs[curTab] || !cfg.tabs[curTab].widgets[selIdx]){
    pan.innerHTML = `<div class="muted">Wähle eine Kachel auf der Zeichenfläche aus, um Position, Design, Farben, Typ-Extras oder Bedingungen zu bearbeiten.</div>`;
    return;
  }
  const w = cfg.tabs[curTab].widgets[selIdx];
  const extra = Array.isArray(w.extra_ents) ? w.extra_ents : [];
  const conds = Array.isArray(w.conditions) ? w.conditions : [];
  const alignOpts = v => [[2,'Oben'],[9,'Mitte'],[5,'Unten'],[7,'Links'],[8,'Rechts']].map(([k,l])=>`<option value="${k}" ${(v??9)==k?'selected':''}>${l}</option>`).join('');

  let extraHtml = '';
  if(w.type==='sensor'){
    extraHtml += `<div class="sec"><div class="sec-title">Sensor &amp; Diagramm</div>
      <div class="fld"><label>Darstellung (Look)</label><select onchange="upd('sensor_look',parseInt(this.value,10))">
        <option value="0" ${(w.sensor_look|0)===0?'selected':''}>Text / Diagramm</option>
        <option value="1" ${(w.sensor_look|0)===1?'selected':''}>Füllbalken</option>
        <option value="2" ${(w.sensor_look|0)===2?'selected':''}>Bogen (Gauge)</option>
        <option value="3" ${(w.sensor_look|0)===3?'selected':''}>Sparkline</option>
      </select></div>
      <label class="row"><input type="checkbox" style="width:auto" ${w.show_chart?'checked':''} onchange="upd('show_chart',this.checked)"> Großes Diagramm aktiv</label>
      <div class="grid2">
        <div class="fld"><label>Min</label><input type="text" value="${esc(w.chart_min||'')}" oninput="upd('chart_min',this.value,false)"></div>
        <div class="fld"><label>Max</label><input type="text" value="${esc(w.chart_max||'')}" oninput="upd('chart_max',this.value,false)"></div>
      </div>
    </div>`;
  }
  if(w.type==='lock'||w.type==='alarm_control_panel'){
    const p=w.pin||''; const pm=p==='confirm'?'confirm':(p?'local':'');
    extraHtml += `<div class="sec"><div class="sec-title">PIN / Absicherung</div>
      <div class="grid2">
        <div class="fld"><label>Modus</label><select onchange="if(this.value!=='local')upd('pin',this.value,false);renderInspector();">
          <option value="" ${pm===''?'selected':''}>HA-Code / Bestätigung</option>
          <option value="confirm" ${pm==='confirm'?'selected':''}>Nur Bestätigen</option>
          <option value="local" ${pm==='local'?'selected':''}>Lokaler PIN</option>
        </select></div>
        <div class="fld"><label>Lokaler PIN</label><input type="text" value="${esc(p==='confirm'?'':p)}" oninput="upd('pin',this.value,false)" placeholder="1234"></div>
      </div></div>`;
  }
  if(w.type==='markdown'){
    extraHtml += `<div class="sec"><div class="sec-title">Markdown / Jinja2-Template</div>
      <textarea rows="5" oninput="upd('md_text',this.value,false)">${esc(w.md_text||'')}</textarea></div>`;
  }
  if(w.type==='power_flow'){
    const lbls=['Solar / PV','Netz / Grid','Akku','Haus','Extra 1','Extra 2'];
    extraHtml += `<div class="sec"><div class="sec-title">Leistungsfluss-Slots</div>` +
      lbls.map((l,i)=>`<div class="fld"><label>${l}</label><input type="text" value="${esc(extra[i]||'')}" oninput="setSlot(${i},this.value)" placeholder="sensor.xyz"></div>`).join('') + `</div>`;
  }
  if(w.type==='energy'){
    const lbls=['Solar (Wh/kWh)','Netzbezug','Einspeisung','Akku Laden','Akku Entladen'];
    extraHtml += `<div class="sec"><div class="sec-title">Energie-Slots (leer = HA-Auto)</div>` +
      lbls.map((l,i)=>`<div class="fld"><label>${l}</label><input type="text" value="${esc(extra[i]||'')}" oninput="setSlot(${i},this.value)" placeholder="optional"></div>`).join('') + `</div>`;
  }
  if(w.type==='calendar'||w.type==='history_graph'||w.type==='remote'){
    const isH = (w.type==='history_graph');
    const lbl = (w.type==='remote') ? 'Schnellbefehle (kommagetrennt)' : 'Zusatz-Entitäten (kommagetrennt)';
    extraHtml += `<div class="sec"><div class="sec-title">Spezial</div>` +
      (isH?`<div class="fld"><label>Zeitraum</label><select onchange="upd('hist_h',parseInt(this.value,10),false)">
        <option value="6" ${(w.hist_h||24)==6?'selected':''}>6 Stunden</option>
        <option value="24" ${(w.hist_h||24)==24?'selected':''}>24 Stunden</option>
        <option value="168" ${(w.hist_h||24)==168?'selected':''}>7 Tage</option>
      </select></div>`:'') +
      `<div class="fld"><label>${lbl}</label><input type="text" value="${esc(extra.join(', '))}" oninput="setExtraCsv(this.value)"></div></div>`;
  }
  if(w.type==='map'){
    extraHtml += `<div class="sec"><div class="sec-title">Karte</div>
      <div class="fld"><label>Tracker / Zonen (kommagetrennt)</label><input type="text" value="${esc((w.map_ents||[]).join(', '))}" oninput="w.map_ents=this.value.split(',').map(s=>s.trim()).filter(Boolean)"></div>
      <div class="grid2">
        <div class="fld"><label>Max Zoom</label><input type="number" value="${w.map_zoom||16}" oninput="w.map_zoom=parseInt(this.value,10)||16"></div>
        <div class="fld"><label>Verlauf (h)</label><input type="number" step="0.5" value="${w.map_hours||0}" oninput="w.map_hours=parseFloat(this.value)||0"></div>
      </div></div>`;
  }
  if(w.type==='remote_pad'){
    extraHtml += `<div class="sec"><div class="sec-title">Touchmaus &amp; Fernbedienung</div>
      <div class="muted">Entity-ID oben auf Zielgerät-Index (0, 1, …) oder Namen (z.B. „Windows PC“) setzen. Zielgeräte werden am Tab5 im Fernbedienungs-Dialog (⚙) eingerichtet.</div></div>`;
  }

  pan.innerHTML = `
    <div class="row" style="justify-content:space-between">
      <strong>Widget #${selIdx+1}</strong>
      <div class="row">
        <button class="btn-sm" onclick="zOrder(false)" title="Nach hinten">↓</button>
        <button class="btn-sm" onclick="zOrder(true)" title="Nach vorn">↑</button>
        <button class="btn-sm" onclick="toggleFormatPaint()" title="Format auf anderes Widget übertragen">Format</button>
        <button class="btn-sm" onclick="dupSel()">Duplizieren</button>
        <button class="btn-sm btn-danger" onclick="delSel()">Löschen</button>
      </div>
    </div>

    <div class="grid2">
      <div class="fld"><label>Typ</label><select onchange="upd('type',this.value);renderInspector();">${TYPES.map(t=>`<option value="${t}" ${w.type===t?'selected':''}>${t}</option>`).join('')}</select></div>
      <div class="fld"><label>MDI Icon</label><input type="text" value="${esc(w.mdi_icon||'')}" oninput="upd('mdi_icon',this.value,false)" placeholder="mdi:lightbulb"></div>
    </div>

    <div class="fld ac-wrap">
      <label>Entity-ID (Autocomplete ab 2 Zeichen)</label>
      <input type="text" id="f_ent" value="${esc(w.entity||'')}" placeholder="z.B. light.wohnzimmer"
        oninput="upd('entity',this.value);searchEnt(this.value,'acMain',(id,n,ic)=>{document.getElementById('f_ent').value=id;upd('entity',id);if(!w.name&&n){document.getElementById('f_name').value=n;upd('name',n);}if(!w.mdi_icon&&ic)upd('mdi_icon',ic,false);})">
      <div class="ac-list" id="acMain"></div>
    </div>

    <div class="fld"><label>Anzeigename</label><input type="text" id="f_name" value="${esc(w.name||'')}" oninput="upd('name',this.value)"></div>

    <div class="sec"><div class="sec-title">Position &amp; Größe</div>
      <div class="grid2">
        <div class="fld"><label>X</label><input type="number" id="f_x" value="${w.x|0}" oninput="upd('x',parseInt(this.value,10)||0)"></div>
        <div class="fld"><label>Y</label><input type="number" id="f_y" value="${w.y|0}" oninput="upd('y',parseInt(this.value,10)||0)"></div>
        <div class="fld"><label>Breite</label><input type="number" id="f_w" value="${w.w||160}" oninput="upd('w',parseInt(this.value,10)||160)"></div>
        <div class="fld"><label>Höhe</label><input type="number" id="f_h" value="${w.h||105}" oninput="upd('h',parseInt(this.value,10)||105)"></div>
      </div>
      <label class="row"><input type="checkbox" style="width:auto" ${w.snap_to_grid!==false?'checked':''} onchange="upd('snap_to_grid',this.checked,false)"> Am 10-px-Raster einrasten</label>
    </div>

    <div class="sec"><div class="sec-title">Individuelle Farben (leer = Standardpalette)</div>
      <div class="grid2">
        <div class="fld"><label>Aktiv</label><div class="row">
          <input type="color" style="width:42px;height:34px;padding:2px" value="${esc(w.color_on||'#FFB300')}" oninput="upd('color_on',this.value);document.getElementById('f_con').value=this.value">
          <input type="text" id="f_con" value="${esc(w.color_on||'')}" oninput="upd('color_on',this.value)" placeholder="Standard">
          <button class="btn-sm" onclick="upd('color_on','');renderInspector()">↺</button>
        </div></div>
        <div class="fld"><label>Inaktiv</label><div class="row">
          <input type="color" style="width:42px;height:34px;padding:2px" value="${esc(w.color_off||'#555555')}" oninput="upd('color_off',this.value);document.getElementById('f_coff').value=this.value">
          <input type="text" id="f_coff" value="${esc(w.color_off||'')}" oninput="upd('color_off',this.value)" placeholder="Standard">
          <button class="btn-sm" onclick="upd('color_off','');renderInspector()">↺</button>
        </div></div>
      </div>
      <label class="row"><input type="checkbox" style="width:auto" ${w.color_adapt!==false?'checked':''} onchange="upd('color_adapt',this.checked,false)"> Gegenfarbe im Hellmodus automatisch</label>
    </div>

    <div class="sec"><div class="sec-title">Layout (Ausrichtung &amp; Abstand)</div>
      <div class="grid3">
        <div class="fld"><label>Icon</label><select onchange="upd('icon_align',parseInt(this.value,10),false)">${alignOpts(w.icon_align??2)}</select></div>
        <div class="fld"><label>Text</label><select onchange="upd('text_align',parseInt(this.value,10),false)">${alignOpts(w.text_align??5)}</select></div>
        <div class="fld"><label>Wert</label><select onchange="upd('state_align',parseInt(this.value,10),false)">${alignOpts(w.state_align??9)}</select></div>
        <div class="fld"><label>Icon px</label><input type="number" value="${w.icon_margin??5}" oninput="upd('icon_margin',parseInt(this.value,10)||0,false)"></div>
        <div class="fld"><label>Text px</label><input type="number" value="${w.text_margin??5}" oninput="upd('text_margin',parseInt(this.value,10)||0,false)"></div>
        <div class="fld"><label>Wert px</label><input type="number" value="${w.state_margin??0}" oninput="upd('state_margin',parseInt(this.value,10)||0,false)"></div>
      </div>
    </div>

    ${extraHtml}

    <div class="sec"><div class="sec-title">Klick-Aktion (optional)</div>
      <div class="grid3">
        <input type="text" placeholder="Domain" value="${esc(w.ta_dom||'')}" oninput="upd('ta_dom',this.value,false)">
        <input type="text" placeholder="Service" value="${esc(w.ta_srv||'')}" oninput="upd('ta_srv',this.value,false)">
        <input type="text" placeholder="Ziel-ID" value="${esc(w.ta_tgt||'')}" oninput="upd('ta_tgt',this.value,false)">
      </div>
    </div>

    <div class="sec">
      <div class="row" style="justify-content:space-between">
        <span class="sec-title">Sichtbarkeitsbedingungen</span>
        <div class="row">
          <select style="width:auto;padding:3px 7px;font-size:12px" onchange="upd('conditions_type',this.value,false)">
            <option value="AND" ${(w.conditions_type||'AND')==='AND'?'selected':''}>UND</option>
            <option value="OR" ${w.conditions_type==='OR'?'selected':''}>ODER</option>
          </select>
          <button class="btn-sm" onclick="addCond()">+</button>
        </div>
      </div>
      ${conds.map((c,ci)=>`<div class="cond-row">
        <input type="text" placeholder="entity" value="${esc(c.entity||'')}" oninput="setCond(${ci},'entity',this.value)">
        <select onchange="setCond(${ci},'op',this.value)">
          ${['==','!=','>','<','>=','<='].map(o=>`<option value="${o}" ${c.op===o?'selected':''}>${o}</option>`).join('')}
        </select>
        <input type="text" placeholder="wert" value="${esc(c.value||'')}" oninput="setCond(${ci},'value',this.value)">
        <button class="btn-sm btn-danger" onclick="delCond(${ci})">×</button>
      </div>`).join('')}
    </div>
  `;
}

function setSlot(i,v){
  const w=cfg.tabs[curTab].widgets[selIdx];
  if(!Array.isArray(w.extra_ents)) w.extra_ents=[];
  w.extra_ents[i]=v.trim();
  while(w.extra_ents.length && !w.extra_ents[w.extra_ents.length-1]) w.extra_ents.pop();
}
function setExtraCsv(v){
  const w=cfg.tabs[curTab].widgets[selIdx];
  w.extra_ents = v.split(',').map(s=>s.trim()).filter(Boolean);
}
function addCond(){
  const w=cfg.tabs[curTab].widgets[selIdx];
  if(!Array.isArray(w.conditions)) w.conditions=[];
  w.conditions.push({entity:'',op:'==',value:''});
  renderInspector();
}
function setCond(ci,k,v){cfg.tabs[curTab].widgets[selIdx].conditions[ci][k]=v;}
function delCond(ci){cfg.tabs[curTab].widgets[selIdx].conditions.splice(ci,1);renderInspector();}

initTypeSelect();
loadAll();
</script>
</body>
</html>)HTML";

} // namespace

void WebHaEditor_RegisterRoutes() {
    server.on("/ha_editor", HTTP_GET, []() {
        WebSetupLogic_TouchActivity();
        server.sendHeader("Cache-Control", "no-store");
        server.send_P(200, "text/html; charset=utf-8", HA_EDITOR_HTML);
    });

    server.on("/api/ha/config", HTTP_GET, []() {
        WebSetupLogic_TouchActivity();
        if (HaConfigLogic::dashboards.empty()) {
            HaConfigLogic::Load();
        }
        if (!LittleFS.exists("/ha_config.json")) {
            HaConfigLogic::Save();
        }
        File f = LittleFS.open("/ha_config.json", "r");
        if (!f) {
            server.send(500, "application/json", "{\"ok\":false,\"error\":\"Konfigurationsdatei nicht lesbar\"}");
            return;
        }
        server.sendHeader("Cache-Control", "no-store");
        server.streamFile(f, "application/json");
        f.close();
    });

    server.on("/api/ha/config", HTTP_POST, []() {
        WebSetupLogic_TouchActivity();
        const String body = server.arg("plain");
        if (body.length() == 0 || body.length() > HaConfigLogic::MAX_FILE_BYTES) {
            server.send(400, "application/json", "{\"ok\":false,\"error\":\"Leere oder zu grosse Konfiguration\"}");
            return;
        }

        File f = LittleFS.open(HaConfigLogic::UPLOAD_PATH, "w");
        if (!f) {
            server.send(500, "application/json", "{\"ok\":false,\"error\":\"LittleFS Schreibfehler\"}");
            return;
        }
        const size_t written = f.print(body);
        f.close();
        if (written != body.length()) {
            LittleFS.remove(HaConfigLogic::UPLOAD_PATH);
            server.send(500, "application/json", "{\"ok\":false,\"error\":\"Schreibfehler (Flash voll?)\"}");
            return;
        }

        String err;
        if (!HaConfigLogic::ImportFromFile(HaConfigLogic::UPLOAD_PATH, err)) {
            JsonDocument res(HaPsramAlloc());
            res["ok"] = false;
            res["error"] = err;
            String out; serializeJson(res, out);
            server.send(400, "application/json", out);
            return;
        }

        HaWebsocketLogic_UpdateTrackedEntities();
        ViewHomeAssistant::pendingHaReload = true;
        server.send(200, "application/json", "{\"ok\":true}");
    });

    server.on("/api/ha/entities", HTTP_GET, []() {
        WebSetupLogic_TouchActivity();
        if (!HaEntityCatalog::IsReady() && !HaEntityCatalog::IsLoading()) {
            HaWebsocketLogic_Start();
            HaEntityCatalog::RequestLoad();
        }
        const String q = server.hasArg("q") ? server.arg("q") : String("");
        const String itemsJson = HaEntityCatalog::ExportJson(q, 60);

        String out;
        out.reserve(itemsJson.length() + 48);
        out += "{\"ready\":";
        out += HaEntityCatalog::IsReady() ? "true" : "false";
        out += ",\"loading\":";
        out += HaEntityCatalog::IsLoading() ? "true" : "false";
        out += ",\"items\":";
        out += itemsJson;
        out += "}";
        server.sendHeader("Cache-Control", "no-store");
        server.send(200, "application/json", out);
    });

    server.on("/api/ha/editor/stop", HTTP_POST, []() {
        server.sendHeader("Cache-Control", "no-store");
        server.send(200, "application/json", "{\"ok\":true}");
        WebSetupLogic_SetEditorEnabled(false);
        WebSetupLogic_RequestStop();
    });

    server.on("/api/ha/appearance", HTTP_GET, []() {
        WebSetupLogic_TouchActivity();
        char buf[160];
        snprintf(buf, sizeof(buf),
                 "{\"style\":%u,\"palette\":%u,\"auto_adapt\":%s,\"dark\":%s}",
                 (unsigned)HaTheme::style(),
                 (unsigned)HaTheme::paletteId(),
                 HaTheme::autoAdapt() ? "true" : "false",
                 UiTheme::isDark() ? "true" : "false");
        server.sendHeader("Cache-Control", "no-store");
        server.send(200, "application/json", buf);
    });

    server.on("/api/ha/appearance", HTTP_POST, []() {
        WebSetupLogic_TouchActivity();
        JsonDocument doc(HaPsramAlloc());
        if (deserializeJson(doc, server.arg("plain"))) {
            server.send(400, "application/json", "{\"ok\":false}");
            return;
        }
        if (!doc["style"].isNull())      HaTheme::setStyle((HaThemeStyle)(doc["style"].as<uint8_t>()));
        if (!doc["palette"].isNull())    HaTheme::setPaletteId((HaColorPalette)(doc["palette"].as<uint8_t>()));
        if (!doc["auto_adapt"].isNull()) HaTheme::setAutoAdapt(doc["auto_adapt"].as<bool>());
        ViewHomeAssistant::pendingHaReload = true;
        server.send(200, "application/json", "{\"ok\":true}");
    });
}
