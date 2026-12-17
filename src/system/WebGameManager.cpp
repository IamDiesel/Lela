#include "WebGameManager.h"
#include "WebSetupLogic.h"
#include "SharedData.h"
#include "../gui/game/GameStorage.h"

#include <ArduinoJson.h>
#include <WebServer.h>
#include <vector>

namespace {

static bool s_uploadOk      = false;
static bool s_uploadToSd    = false;
static String s_uploadMsg   = "";
static String s_uploadId    = "";
static String s_uploadPath  = "";

static bool requireEnabled() {
    if (!WebSetupLogic_IsGamesServerEnabled()) {
        server.send(403, "application/json", "{\"ok\":false,\"error\":\"WLAN-Spielemanager im Launcher nicht aktiv\"}");
        return false;
    }
    WebSetupLogic_TouchActivity();
    return true;
}

static const char GAME_MANAGER_HTML[] PROGMEM = R"HTML(<!DOCTYPE html>
<html lang="de"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Lela Spiele-Manager</title>
<style>
:root{color-scheme:dark;--bg:#0b1120;--card:#111827;--bd:#243247;--pri:#38bdf8;--ok:#10b981;--warn:#f59e0b;--err:#ef4444;--txt:#e2e8f0;--mut:#94a3b8}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--txt);font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif;padding:20px;line-height:1.45}
.wrap{max-width:1100px;margin:0 auto;display:grid;gap:16px}
.card{background:var(--card);border:1px solid var(--bd);border-radius:16px;padding:18px}
h1,h2,h3{margin:0 0 10px}h1{font-size:22px;display:flex;align-items:center;justify-content:space-between;gap:10px;flex-wrap:wrap}
.pill{font-size:13px;padding:4px 12px;border-radius:999px;font-weight:600}
.sd{background:#064e3b;color:#6ee7b7}.lfs{background:#451a03;color:#fcd34d}
.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(270px,1fr));gap:12px}
.gcard{border:1px solid var(--bd);border-radius:12px;padding:14px;background:#0f172a;display:flex;flex-direction:column;gap:8px}
.row{display:flex;gap:8px;align-items:center;flex-wrap:wrap}
input,textarea,button,select{font:inherit;border-radius:10px;border:1px solid var(--bd);background:#0f172a;color:var(--txt);padding:8px 11px}
textarea{width:100%;font-family:ui-monospace,Consolas,monospace;font-size:13px;min-height:220px}
button{cursor:pointer;font-weight:600;background:#1e293b}
button.pri{background:var(--pri);color:#062033;border-color:transparent}
button.ok{background:var(--ok);color:#04241a;border-color:transparent}
button.err{background:#7f1d1d;color:#fecaca;border-color:#991b1b}
.mut{color:var(--mut);font-size:13px}
pre{background:#090d16;border:1px solid var(--bd);padding:12px;border-radius:10px;overflow:auto;font-size:12px;margin:0}
</style></head><body><div class="wrap">
<div class="card">
  <h1><span>Lela Spiele-Manager (Lua 5.4 + Direct-PPA)</span><span id="stPill" class="pill lfs">Prüfe Speicher...</span></h1>
  <div id="stInfo" class="mut">Lade Spieleliste...</div>
</div>

<div class="card">
  <div class="row" style="justify-content:space-between;margin-bottom:10px">
    <h2 style="margin:0">Installierte Spiele</h2>
    <button onclick="loadList()">Aktualisieren</button>
  </div>
  <div id="games" class="grid"></div>
</div>

<div class="card">
  <h2>Spiel oder Ordner hochladen</h2>
  <p class="mut">Jedes Spiel bekommt eine eigene ID (z.B. <code>flappy_lola</code>) mit <code>main.lua</code>, optional <code>game.json</code>, <code>icon.png</code>, <code>sprites/*.png</code>, <code>sfx/*.wav</code>.</p>
  <div class="row" style="margin-bottom:10px">
    <label>Spiel-ID: <input id="upId" value="mein_spiel" pattern="[A-Za-z0-9_-]+"></label>
    <input type="file" id="upFiles" multiple>
    <button class="pri" onclick="uploadSelected()">Dateien hochladen</button>
  </div>
  <div id="upLog" class="mut"></div>
</div>

<div class="card">
  <h2>Schnell-Editor (direkt im Browser programmieren)</h2>
  <div class="row" style="margin-bottom:8px">
    <label>Spiel-ID: <input id="edId" value="mini_demo"></label>
    <button class="ok" onclick="saveEditor()">Beide Dateien speichern</button>
  </div>
  <div style="display:grid;grid-template-columns:1fr;gap:10px">
    <div><div class="mut">game.json</div><textarea id="edJson" style="min-height:110px">{
  "title": "Mini Demo",
  "subtitle": "Direkt im Browser geschrieben",
  "author": "Du",
  "version": "1.0",
  "controls": "platformer",
  "color": "#38bdf8"
}</textarea></div>
    <div><div class="mut">main.lua</div><textarea id="edLua">local x, y, vx, vy = 320, 220, 0, 0
local score = 0
local lola

function on_init()
  lola = gfx.builtin_sprite("lola_sit")
  sfx.bgm(true)
  game.set_hud("Punkte: 0")
end

function on_update(dt)
  if input.left() then x = x - 180 * dt end
  if input.right() then x = x + 180 * dt end
  if input.jump_pressed() then
    vy = -260
    score = score + 1
    sfx.play("jump")
    game.set_hud("Punkte: " .. score)
    game.save_score(score)
  end
  vy = vy + 680 * dt
  y = y + vy * dt
  if y > 240 then y = 240; vy = 0 end
  x = math.max(20, math.min(600, x))
end

function on_draw()
  gfx.gradient(80, 175, 245, 200, 238, 255)
  gfx.rect(0, 280, 640, 56, gfx.rgb(74, 222, 128))
  if lola then gfx.sprite(lola, x - 32, y - 40, false, 0.42) end
  gfx.text(16, 16, "Hallo vom Tab5! Tippe SPRUNG!", gfx.rgb(15, 23, 42), 2)
end</textarea></div>
  </div>
  <div id="edLog" class="mut" style="margin-top:8px"></div>
</div>

<div class="card">
  <h3>Lua 5.4 API Kurzreferenz (640×336 Puffer → 1280×672 Hardware-PPA)</h3>
  <pre>Callbacks: on_init() | on_update(dt) | on_draw()
gfx: width() height() rgb(r,g,b) clear(col) gradient(r1,g1,b1,r2,g2,b2)
     rect(x,y,w,h,col) rect_outline(x,y,w,h,fill,rim) rect_alpha(x,y,w,h,col,alpha)
     circle(cx,cy,r,col) line(x0,y0,x1,y1,col) text(x,y,str,col[,scale]) text_width(str[,scale])
     load_sprite("sprite.png") builtin_sprite("lola_jump"|"salmon"|"milk"|"kibble"|"baby_chase_0"|...)
     sprite(id,x,y[,flipX,scale]) sprite_size(id)
input: left() right() up() down() jump() action() jump_pressed() action_pressed() touches()->{{x,y}} key()
sfx: play("click"|"jump"|"meow"|"salmon"|"kibble"|"milk"|"splash"|"purr"|"hurt"|"clear"|"victory")
     bgm(true/false) tone(freq,ms) load_wav("sound.wav") play_wav(id[,loop]) stop()
game: time() fps() high_score() save_score(n) set_hud(str) exit()
controls in game.json: "platformer" (&lt;,&gt;,A,SPRUNG) | "dpad" (&lt;,&gt;,^,v,A,B) | "tap" | "none"</pre>
</div></div>
<script>
async function loadList(){
  const r=await fetch('/api/games/list'); const d=await r.json();
  const pill=document.getElementById('stPill'), info=document.getElementById('stInfo'), box=document.getElementById('games');
  if(d.sdMounted){
    pill.className='pill sd'; pill.textContent='microSD bereit ('+d.sdFreeMB+' MB frei)';
  }else{
    pill.className='pill lfs'; pill.textContent='Interner Speicher (Fallback)';
  }
  info.textContent='Ziel für Uploads: '+(d.storageTarget==='sd'?'microSD (/sdcard/games)':'Interner Flash (/games, max 512 KB)')+' · Im Tab5-Launcher nach Upload ggf. "Neu laden" tippen.';
  box.innerHTML='';
  d.games.forEach(g=>{
    const c=document.createElement('div'); c.className='gcard';
    const src=g.source===0?'Standard (Flash)':(g.source===1?'SD-Karte':'Intern');
    c.innerHTML=`<div class="row" style="justify-content:space-between"><strong>${g.title}</strong><span class="mut">${src}</span></div>
      <div class="mut">${g.subtitle}</div>
      <div class="mut">ID: <code>${g.id}</code> · Rekord: ${g.highScore}</div>`;
    if(g.source!==0){
      const row=document.createElement('div'); row.className='row';
      const bEd=document.createElement('button'); bEd.textContent='In Editor laden'; bEd.onclick=()=>loadIntoEditor(g.id,g.source);
      const bDel=document.createElement('button'); bDel.className='err'; bDel.textContent='Löschen'; bDel.onclick=()=>delGame(g.id,g.source);
      row.append(bEd,bDel); c.appendChild(row);
    }
    box.appendChild(c);
  });
}
async function uploadOne(id,relPath,blob){
  const fd=new FormData(); fd.append('file',blob,relPath);
  const r=await fetch(`/api/games/upload?id=${encodeURIComponent(id)}&path=${encodeURIComponent(relPath)}`,{method:'POST',body:fd});
  const j=await r.json(); if(!r.ok||!j.ok) throw new Error(j.error||'Upload fehlgeschlagen');
  return j;
}
async function uploadSelected(){
  const id=document.getElementById('upId').value.trim();
  const files=document.getElementById('upFiles').files;
  const log=document.getElementById('upLog');
  if(!id||!files.length){log.textContent='Bitte Spiel-ID angeben und Dateien wählen.';return;}
  log.textContent='Lade hoch...';
  try{
    for(const f of files){
      let p=(f.webkitRelativePath||f.name).replace(/\\/g,'/');
      const parts=p.split('/'); if(parts.length>1) p=parts.slice(1).join('/');
      await uploadOne(id,p,f);
      log.textContent=`Hochgeladen: ${id}/${p}`;
    }
    log.textContent=`Fertig (${files.length} Datei(en)) für '${id}'.`;
    await loadList();
  }catch(e){log.textContent='Fehler: '+e.message;}
}
async function saveEditor(){
  const id=document.getElementById('edId').value.trim();
  const log=document.getElementById('edLog');
  try{
    log.textContent='Speichere...';
    await uploadOne(id,'game.json',new Blob([document.getElementById('edJson').value],{type:'application/json'}));
    await uploadOne(id,'main.lua',new Blob([document.getElementById('edLua').value],{type:'text/plain'}));
    log.textContent=`Gespeichert unter '${id}'! Auf dem Tab5 im Launcher "Neu laden" tippen.`;
    await loadList();
  }catch(e){log.textContent='Fehler: '+e.message;}
}
async function loadIntoEditor(id,source){
  document.getElementById('edId').value=id;
  const r1=await fetch(`/api/games/file?id=${encodeURIComponent(id)}&source=${source}&path=main.lua`);
  if(r1.ok) document.getElementById('edLua').value=await r1.text();
  const r2=await fetch(`/api/games/file?id=${encodeURIComponent(id)}&source=${source}&path=game.json`);
  if(r2.ok) document.getElementById('edJson').value=await r2.text();
}
async function delGame(id,source){
  if(!confirm(`Spiel '${id}' wirklich löschen?`)) return;
  const body=new URLSearchParams({id,source:String(source)});
  const r=await fetch('/api/games/delete',{method:'POST',body});
  if(r.ok) await loadList();
}
loadList();
</script></body></html>)HTML";

} // namespace

void WebGameManager_RegisterRoutes() {
    server.on("/games", HTTP_GET, []() {
        if (!requireEnabled()) return;
        server.send_P(200, "text/html; charset=utf-8", GAME_MANAGER_HTML);
    });

    server.on("/api/games/list", HTTP_GET, []() {
        if (!requireEnabled()) return;
        std::vector<GameEntry> games;
        GameStorage_Scan(games);

        uint64_t tot = 0, fre = 0;
        const bool sdOk = GameStorage_IsSdMounted();
        if (sdOk) GameStorage_GetSdSpace(&tot, &fre);

        JsonDocument doc;
        doc["ok"] = true;
        doc["sdMounted"] = sdOk;
        doc["sdTotalMB"] = (unsigned long)(tot / (1024ULL * 1024ULL));
        doc["sdFreeMB"]  = (unsigned long)(fre / (1024ULL * 1024ULL));
        doc["storageTarget"] = sdOk ? "sd" : "littlefs";

        JsonArray arr = doc["games"].to<JsonArray>();
        for (const GameEntry& g : games) {
            JsonObject o = arr.add<JsonObject>();
            o["id"]        = g.id;
            o["title"]     = g.title;
            o["subtitle"]  = g.subtitle;
            o["author"]    = g.author;
            o["version"]   = g.version;
            o["controls"]  = g.controls;
            o["source"]    = (int)g.source;
            o["highScore"] = GameStorage_LoadHighScore(g.id);
        }

        String json;
        serializeJson(doc, json);
        server.send(200, "application/json", json);
    });

    server.on("/api/games/file", HTTP_GET, []() {
        if (!requireEnabled()) return;
        const String id  = server.arg("id");
        const int    src = server.arg("source").toInt();
        const String rel = server.arg("path");
        if (!GameStorage_ValidId(id.c_str())) {
            server.send(400, "text/plain", "Ungueltige ID");
            return;
        }
        std::vector<GameEntry> games;
        GameStorage_Scan(games);
        for (const GameEntry& g : games) {
            if (strcmp(g.id, id.c_str()) == 0 && (int)g.source == src) {
                uint8_t* buf = nullptr;
                size_t len = 0;
                if (!GameStorage_ReadFile(g, rel.c_str(), &buf, &len, 512u * 1024u)) {
                    server.send(404, "text/plain", "Nicht gefunden");
                    return;
                }
                server.send(200, "text/plain; charset=utf-8", String((const char*)buf, len));
                free(buf);
                return;
            }
        }
        server.send(404, "text/plain", "Spiel nicht gefunden");
    });

    server.on("/api/games/upload", HTTP_POST,
        []() {
            if (!requireEnabled()) return;
            if (s_uploadOk) {
                JsonDocument doc;
                doc["ok"] = true;
                doc["id"] = s_uploadId;
                doc["path"] = s_uploadPath;
                doc["target"] = s_uploadToSd ? "sd" : "littlefs";
                String out;
                serializeJson(doc, out);
                server.send(200, "application/json", out);
            } else {
                String err = "{\"ok\":false,\"error\":\"" + s_uploadMsg + "\"}";
                server.send(400, "application/json", err);
            }
        },
        []() {
            HTTPUpload& up = server.upload();
            if (up.status == UPLOAD_FILE_START) {
                s_uploadOk   = false;
                s_uploadToSd = false;
                s_uploadMsg  = "";
                s_uploadId   = server.arg("id");
                s_uploadPath = server.arg("path");
                if (s_uploadPath.isEmpty()) s_uploadPath = up.filename;

                if (!WebSetupLogic_IsGamesServerEnabled()) {
                    s_uploadMsg = "Spiele-Manager deaktiviert";
                    return;
                }
                WebSetupLogic_TouchActivity();
                if (!GameStorage_ValidId(s_uploadId.c_str())) {
                    s_uploadMsg = "Ungueltige Spiel-ID";
                    return;
                }
                char clean[96];
                if (!GameStorage_SafeRelPath(s_uploadPath.c_str(), clean, sizeof(clean))) {
                    s_uploadMsg = "Ungueltiger Dateipfad";
                    return;
                }
                s_uploadPath = clean;
                if (!GameStorage_WriteGameFile(s_uploadId.c_str(), s_uploadPath.c_str(), nullptr, 0, false, &s_uploadToSd)) {
                    s_uploadMsg = "Speicher nicht bereit oder voll";
                    return;
                }
                s_uploadOk = true;
            } else if (up.status == UPLOAD_FILE_WRITE) {
                if (!s_uploadOk) return;
                if (!GameStorage_WriteGameFile(s_uploadId.c_str(), s_uploadPath.c_str(), up.buf, up.currentSize, true, &s_uploadToSd)) {
                    s_uploadOk = false;
                    s_uploadMsg = "Schreibfehler / Speicherlimit erreicht";
                }
            } else if (up.status == UPLOAD_FILE_END) {
                if (s_uploadOk) {
                    Serial.printf("[WebGames] Upload OK: %s/%s (%u B -> %s)\n",
                                  s_uploadId.c_str(), s_uploadPath.c_str(),
                                  (unsigned)up.totalSize, s_uploadToSd ? "SD" : "LittleFS");
                }
            }
        }
    );

    server.on("/api/games/delete", HTTP_POST, []() {
        if (!requireEnabled()) return;
        const String id  = server.arg("id");
        const int    src = server.arg("source").toInt();
        if (!GameStorage_ValidId(id.c_str()) || (src != (int)GameSource::SdCard && src != (int)GameSource::LittleFs)) {
            server.send(400, "application/json", "{\"ok\":false,\"error\":\"Ungueltige Parameter\"}");
            return;
        }
        const bool ok = GameStorage_DeleteGame(id.c_str(), (GameSource)src);
        server.send(ok ? 200 : 400, "application/json", ok ? "{\"ok\":true}" : "{\"ok\":false}");
    });
}
