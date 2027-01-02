// Lola-Kart 3D · Grafikeinheit: Partikel (eingebunden von LuaRenderer3DGpu.cpp)
//
// Konfetti, Federn, Fellflocken, Laub, Schnee, Sand, Staub, Grashalme und Wassertropfen. Ein Partikel wird nur einmal
// hochgeladen, naemlich wenn er entsteht: Ort, Geschwindigkeit, Geburt. Wo er gerade ist, rechnet die Grafikeinheit in jedem Bild
// selbst aus (Luftwiderstand, Schwerkraft, Wind, Taumeln). Auch tausende kosten den Prozessor deshalb fast nichts, und im geteilten
// Bild zeichnet jedes Fenster denselben Vorrat.
//
// Auf dem Boden bleiben die Partikel liegen: Wann sie ankommen, steht schon bei der Geburt fest (landing). Tropfen werden dort
// zu einem kleinen Ring. Alles ist nur Anzeige, das Fahren weiss nichts davon. Wer was ausstoesst: render/gpu_particles.lua
#pragma once

// ----- Kamera fuer alles, was die Grafikeinheit selbst in die Welt stellt (Partikel, Gras, Fell) -----

static View s_view;
static const char* GLSL_WORLD = R"(
uniform highp vec3 uCam, uRight, uUp, uFwd;
uniform highp vec4 uLens;                     // Brennweite und Bildmitte, schon im Mass der Ausgabe
highp vec4 place(highp vec3 w) {              // dieselbe Abbildung und Tiefe wie die Flaechen der Strecke
    highp vec3 d = w - uCam;
    highp float z = dot(d, uFwd);
    return vec4(dot(d, uRight) * uLens.x + uLens.z * z, uLens.w * z - dot(d, uUp) * uLens.y, 54000.0 * 2.0 / 65536.0 - z, z);
}
)";
struct WorldLoc { GLint cam, right, up, fwd, lens; };

static WorldLoc worldLoc(GLuint p) {
    return { glGetUniformLocation(p, "uCam"), glGetUniformLocation(p, "uRight"), glGetUniformLocation(p, "uUp"),
             glGetUniformLocation(p, "uFwd"), glGetUniformLocation(p, "uLens") };
}

static void setWorld(const WorldLoc& l) {
    const View& v = s_view;
    const float kx = 2.0f / (float)s_w, ky = 2.0f / (float)s_h;
    glUniform3fv(l.cam, 1, v.cam);
    glUniform3fv(l.right, 1, v.right);
    glUniform3fv(l.up, 1, v.up);
    glUniform3fv(l.fwd, 1, v.fwd);
    glUniform4f(l.lens, v.fov * kx, v.fov * ky, ((float)s_cell.x + (float)s_cell.w * 0.5f) * kx - 1.0f,
                ((float)s_cell.y + (float)s_cell.h * 0.5f) * ky - 1.0f);
}

// ----- Partikel -----

struct Mote {
    float   x, y, z, born;
    float   vx, vy, vz, life;
    float   land, size, drag, fall;           // land: Sekunden bis zum Boden; fall: Fallbeschleunigung
    uint8_t col[4];                           // Farbe, Deckkraft
    uint8_t kind, seed, sway, rest;           // sway: Taumeln in cm; rest: liegt so lange (Zehntelsekunden)
};
static_assert(sizeof(Mote) == 56, "Mote");

// Eigenschaften je Art, Reihenfolge wie MoteKind im Header
struct MoteLook { float fall, drag, sway; float rest; bool soft; };
static constexpr MoteLook MOTE[MOTE_KINDS] = {
    {  7.0f, 3.6f, 0.16f, 3.0f, false },      // Konfetti
    {  3.2f, 3.4f, 0.42f, 3.5f, false },      // Feder
    {  1.5f, 3.0f, 0.22f, 0.8f, false },      // Fellflocke
    {  6.0f, 3.0f, 0.30f, 2.5f, false },      // Blatt
    {  4.2f, 2.6f, 0.08f, 0.5f, false },      // Schnee
    { 11.0f, 0.9f, 0.00f, 0.4f, false },      // Sand
    {  0.2f, 2.4f, 0.00f, 0.0f, true  },      // Staub
    { 10.0f, 0.35f, 0.00f, 0.28f, false },    // Tropfen
    {  8.0f, 2.2f, 0.10f, 1.2f, false },      // Grashalm
};

// Zwei Ringspeicher: Staub kommt zuerst und laeuft weich aus, alles andere danach
struct MoteRing {
    int cap = 0, head = 0, live = 0;          // naechster Platz; so viele davor koennen noch leben
    std::vector<Mote> m;
    GLuint vbo = 0, vao = 0;
    int dirty = 0;                            // seit dem letzten Hochladen dazugekommen
};
static MoteRing s_ringHard, s_ringSoft;
static GLuint   s_progMote = 0, s_progDust = 0;
static WorldLoc s_moteLoc, s_dustLoc;
static GLint    s_uMoteTime, s_uMoteWind, s_uMoteRange, s_uDustTime, s_uDustWind, s_uDustRange;
static float    s_moteClock = 0.0f, s_wind[3] = { 0.5f, 0.0f, 0.3f };
static uint32_t s_moteSeed = 0x2545F491u;
static bool     s_moteBad = false;

static float moteRnd() {                      // eigener Zufall: das Spiel selbst soll davon unberuehrt bleiben
    s_moteSeed ^= s_moteSeed << 13; s_moteSeed ^= s_moteSeed >> 17; s_moteSeed ^= s_moteSeed << 5;
    return (float)(s_moteSeed >> 8) * (1.0f / 16777216.0f);
}

static const char* VS_MOTE = R"(
layout(location = 0) in highp vec4 aFrom;     // Ort, Geburt
layout(location = 1) in highp vec4 aGo;       // Geschwindigkeit, Dauer
layout(location = 2) in highp vec4 aHow;      // Landung, Groesse, Widerstand, Fallen
layout(location = 3) in mediump vec4 aCol;
layout(location = 4) in mediump uvec4 aKind;  // Art, Zufall, Taumeln, Liegezeit
uniform highp float uTime;
uniform highp vec3 uWind;
uniform highp vec2 uRange;                    // nur was zwischen diesen Entfernungen liegt
out highp vec2 vUv;
out mediump vec4 vCol;
flat out mediump int vKind;
flat out mediump float vSeed;
out highp float vIz;
flat out highp float vSoft;
highp vec3 at(highp float t) {
    highp vec3 end = uWind * 0.6 + vec3(0.0, -aHow.w / aHow.z, 0.0);        // so schnell treibt er am Ende
    return aFrom.xyz + end * t + (aGo.xyz - end) * (1.0 - exp(-aHow.z * t)) / aHow.z;
}
void main() {
    highp float age = uTime - aFrom.w, life = aGo.w, land = aHow.x, t = min(age, land);
    int kind = int(aKind.x);
    highp float seed = float(aKind.y) / 255.0, rest = float(aKind.w) * 0.1;
    highp float gone = min(life, land + rest);
    gl_Position = vec4(0.0, 0.0, 2.0, 1.0);                                  // ausserhalb: wird verworfen
    vUv = vec2(0.0); vCol = vec4(0.0); vKind = kind; vSeed = seed; vIz = 0.0; vSoft = 1.0;
    if (age < 0.0 || age >= gone) return;
    highp vec3 p = at(t);
    highp float sway = float(aKind.z) * 0.01 * min(t * 1.5, 1.0) * (1.0 - smoothstep(land - 0.35, land, age));
    highp float w1 = 3.1 + seed * 3.0, w2 = 2.3 + seed * 2.1;
    p += sway * vec3(sin(t * w1 + seed * 40.0), 0.35 * cos(t * w1 * 2.0 + seed * 40.0), cos(t * w2 + seed * 23.0));
    highp float z = dot(p - uCam, uFwd);
    if (z < 0.35 || z < uRange.x || z >= uRange.y) return;
    vec2 c = vec2(float((gl_VertexID & 1) * 2 - 1), float((gl_VertexID & 2) - 1));
    highp float size = aHow.y;
    mediump float fade = min((gone - age) * (kind == 6 ? 1.0 / max(life * 0.75, 0.05) : 3.5), 1.0) * (1.0 - smoothstep(48.0, 62.0, z)) * smoothstep(0.7, 2.6, z);
    highp vec3 side = uRight, up = uUp;
    mediump float shine = 1.0;
    bool down = age >= land;
    if (kind == 0 || kind == 1 || kind == 3 || kind == 8) {
        // Flaches Ding: taumelt um zwei Achsen und liegt am Ende flach
        highp float turn = kind == 1 ? 1.1 : kind == 3 ? 4.0 : 8.0;
        highp float a = seed * 6.28 + t * turn * (0.5 + seed), b = seed * 17.0 + (kind == 1 ? sin(t * w1 + 1.0) * 0.9 : t * turn * 0.8);
        highp float flat_ = smoothstep(land - 0.25, land, age);
        b *= 1.0 - flat_;
        side = vec3(cos(a), 0.0, sin(a));
        highp vec3 f = vec3(-sin(a), 0.0, cos(a));
        up = f * cos(b) + vec3(0.0, sin(b), 0.0);
        highp vec3 n = cross(side, up);
        shine = (kind == 1 ? 0.88 : 0.74) + (kind == 1 ? 0.12 : 0.26) * abs(n.y) + (kind == 0 ? 0.25 * pow(abs(dot(n, normalize(uCam - p))), 6.0) : 0.0);
        if (kind == 1) { c.x *= 1.0; side *= 1.9; up *= 0.95; }
        if (kind == 3) { side *= 1.25; }
        if (kind == 8) { side *= 1.7; up *= 0.28; }
        if (down) p.y += 0.02 + seed * 0.02;
    } else if (kind == 7) {
        if (down) {                                                          // Ring auf dem Boden
            highp float u = (age - land) / max(rest, 0.01);
            side = vec3(1.0, 0.0, 0.0); up = vec3(0.0, 0.0, 1.0);
            size *= 1.5 + 5.0 * u;
            p.y += 0.03;
            fade = (1.0 - u) * 0.8;
        } else {                                                             // Tropfen: lang in Flugrichtung
            highp vec3 v = (at(t + 0.02) - at(t)) * 50.0;
            highp vec2 s = vec2(dot(v, uRight), dot(v, uUp));
            highp float l = length(s);
            s = l > 0.1 ? s / l : vec2(0.0, 1.0);
            up = uRight * s.x + uUp * s.y;
            side = uRight * s.y - uUp * s.x;
            up *= 1.0 + min(l * 0.13, 1.6);
            side *= 1.0 - min(l * 0.05, 0.4);
        }
    } else if (kind == 6) {
        size *= 0.55 + 1.5 * sqrt(age / life);
        fade *= min(age * 9.0, 1.0);
        highp float a = seed * 6.28 + age * (seed - 0.5);
        side = uRight * cos(a) + uUp * sin(a); up = uUp * cos(a) - uRight * sin(a);
    } else if (kind == 2) {
        highp float a = seed * 6.28 + t * (seed - 0.5) * 5.0;
        side = uRight * cos(a) + uUp * sin(a); up = uUp * cos(a) - uRight * sin(a);
    }
    size = max(size, z * 1.1 / uLens.x * 0.0008);                            // in der Ferne nie duenner als ein Bildpunkt
    p += (side * c.x + up * c.y) * size;
    gl_Position = place(p);
    vIz = 54000.0 / max(dot(p - uCam, uFwd) - size * 0.3, 0.3);
    vSoft = z * z / (54000.0 * max(size * 0.6, 0.02));
    vUv = c;
    vCol = vec4(aCol.rgb * shine, aCol.a * fade);
    if (kind == 7 && down) vKind = 17;
})";

static const char* FS_MOTE = R"(#version 300 es
precision highp float;
in vec2 vUv;
in mediump vec4 vCol;
flat in mediump int vKind;
flat in mediump float vSeed;
out mediump vec4 oCol;
void main() {
    vec2 p = vUv;
    vec3 c = vCol.rgb;
    float a = vCol.a, r = length(p);
    float px = max(fwidth(p.x) + fwidth(p.y), 0.001);
    if (vKind == 0) {                                          // Schnipsel
    } else if (vKind == 1) {                                   // Feder: schmaler Kiel, breite Fahne, kleine Kerben
        float x = p.x * 0.5 + 0.5, bend = p.y + 0.35 * (x - 0.3) * (x - 0.3) - 0.05;
        float w = 1.35 * pow(max(x - 0.14, 0.0), 0.45) * pow(max(1.0 - x, 0.0), 0.55);
        w *= 1.0 - 0.18 * step(0.72, fract(x * 5.0 + vSeed * 3.0 + abs(bend) * 0.8));
        float quill = 0.045 + px * 0.4;
        float vane = smoothstep(px, -px, abs(bend) - w), stem = smoothstep(px, -px, abs(bend) - quill) * step(0.02, x);
        c *= 0.93 + 0.07 * sin((x * 1.4 + abs(bend)) * 34.0) * clamp(0.25 / px, 0.0, 1.0);
        c = mix(c, c * 0.72, stem);
        a *= max(vane, stem);
    } else if (vKind == 2) {                                   // Fellflocke: weicher Bausch, aus dem feine Haare stehen
        float g = atan(p.y, p.x) + 0.9 * r * (vSeed - 0.5), n = 15.0;
        float h = fract(sin(floor(g / 6.2832 * n + 0.5) * 12.99 + vSeed * 91.0) * 4375.5);
        float hair = abs(fract(g / 6.2832 * n + 0.5) - 0.5) * 6.2832 / n * r;
        float long_ = 0.55 + 0.42 * h;
        float cover = smoothstep(0.05 * (1.2 - r) + px, 0.0, hair) * smoothstep(long_, long_ - 0.2, r) * 0.9;
        float body = smoothstep(0.62, 0.15, r * (0.9 + 0.25 * sin(g * 3.0 + vSeed * 9.0)));
        c *= 0.84 + 0.26 * h * r + 0.14 * p.y;
        a *= max(cover, body * 0.92);
    } else if (vKind == 3) {                                   // Blatt mit Spitze und Mittelrippe
        float x = p.x * 0.5 + 0.5, w = 1.5 * sqrt(max(x - 0.1, 0.0)) * (1.0 - x) + 0.03;
        a *= smoothstep(px, -px, abs(p.y) - w * 1.6);
        c *= 1.0 - 0.30 * smoothstep(0.10 + px, 0.03, abs(p.y)) - 0.10 * step(0.0, p.y);
    } else if (vKind == 7) {                                   // Tropfen mit Glanzpunkt
        a *= smoothstep(1.0, 0.72, length(vec2(p.x * (1.0 + 0.35 * p.y), p.y)));
        c = mix(c, vec3(1.0), 0.75 * smoothstep(0.42, 0.10, length(p - vec2(-0.25, 0.25))) + 0.25 * smoothstep(0.4, 1.0, r));
    } else if (vKind == 17) {
        a *= smoothstep(0.30, 0.10, abs(r - 0.78));
    } else if (vKind == 8) {
        a *= step(abs(p.y), 1.0 - p.x * p.x);
    } else if (vKind == 4) {
        a *= smoothstep(1.0, 0.35, r);
    } else {
        a *= smoothstep(1.0, 0.7, r);
        c *= 0.85 + 0.3 * vSeed;
    }
    if (a < 0.02) discard;
    oCol = vec4(min(c, 1.0) * a, a);
})";

// Staub: weicher Fleck mit unruhigem Rand
static const char* FS_DUST = R"(
precision highp float;
in vec2 vUv;
in mediump vec4 vCol;
flat in mediump int vKind;
flat in mediump float vSeed;
in highp float vIz;
flat in highp float vSoft;
out mediump vec4 oCol;
void main() {
    float r = length(vUv), g = atan(vUv.y, vUv.x);
    float k = 1.0 - r * (1.0 + 0.14 * sin(g * 3.0 + vSeed * 20.0) + 0.09 * sin(g * 7.0 - vSeed * 31.0));
    if (k <= 0.0) discard;
    float a = vCol.a * k * (2.0 - k);
#ifdef SEES_DEPTH
    a *= clamp((vIz - gl_LastFragDepthARM * 65536.0) * vSoft, 0.0, 1.0);
#endif
    if (a < 0.015) discard;
    vec3 c = vCol.rgb * (0.92 + 0.12 * vUv.y * 0.5 + 0.08 * k);
    oCol = vec4(min(c, 1.0) * a, a);
})";

static bool seesDepth() {
    const char* ext = (const char*)glGetString(GL_EXTENSIONS);
    return ext && strstr(ext, "GL_ARM_shader_framebuffer_fetch_depth_stencil");
}

static bool setupMotes() {
    const std::string vs = std::string("#version 300 es\n") + GLSL_WORLD + VS_MOTE;
    s_progMote = program(vs.c_str(), FS_MOTE);
    if (seesDepth()) s_progDust = program(vs.c_str(), (std::string("#version 300 es\n#extension GL_ARM_shader_framebuffer_fetch_depth_stencil : require\n#define SEES_DEPTH\n") + FS_DUST).c_str());
    if (!s_progDust) s_progDust = program(vs.c_str(), (std::string("#version 300 es\n") + FS_DUST).c_str());
    if (!s_progMote || !s_progDust) return false;
    s_moteLoc = worldLoc(s_progMote);
    s_dustLoc = worldLoc(s_progDust);
    s_uMoteTime = glGetUniformLocation(s_progMote, "uTime"); s_uMoteWind = glGetUniformLocation(s_progMote, "uWind"); s_uMoteRange = glGetUniformLocation(s_progMote, "uRange");
    s_uDustTime = glGetUniformLocation(s_progDust, "uTime"); s_uDustWind = glGetUniformLocation(s_progDust, "uWind"); s_uDustRange = glGetUniformLocation(s_progDust, "uRange");
    return true;
}

static void setupRing(MoteRing& r) {
    if (!r.vbo) { glGenBuffers(1, &r.vbo); glGenVertexArrays(1, &r.vao); }
    glBindVertexArray(r.vao);
    glBindBuffer(GL_ARRAY_BUFFER, r.vbo);
    glBufferData(GL_ARRAY_BUFFER, (GLsizeiptr)(r.m.size() * sizeof(Mote)), r.m.data(), GL_DYNAMIC_DRAW);
    const auto at = [](size_t o) { return (const void*)o; };
    glVertexAttribPointer(0, 4, GL_FLOAT, GL_FALSE, sizeof(Mote), at(offsetof(Mote, x)));
    glVertexAttribPointer(1, 4, GL_FLOAT, GL_FALSE, sizeof(Mote), at(offsetof(Mote, vx)));
    glVertexAttribPointer(2, 4, GL_FLOAT, GL_FALSE, sizeof(Mote), at(offsetof(Mote, land)));
    glVertexAttribPointer(3, 4, GL_UNSIGNED_BYTE, GL_TRUE, sizeof(Mote), at(offsetof(Mote, col)));
    glVertexAttribIPointer(4, 4, GL_UNSIGNED_BYTE, sizeof(Mote), at(offsetof(Mote, kind)));
    for (int a = 0; a < 5; a++) { glEnableVertexAttribArray(a); glVertexAttribDivisor(a, 1); }
    r.dirty = 0;
}

void motesReset(int cap) {
    for (MoteRing* r : { &s_ringHard, &s_ringSoft }) {
        const int want = r == &s_ringSoft ? cap / 6 : cap;
        if (r->cap != want) { r->m.assign((size_t)want, Mote{}); r->cap = want; r->dirty = want; }
        r->head = r->live = 0;
    }
    s_moteClock = 0.0f;
}

static bool moteOver(const Mote& m) { return s_moteClock - m.born >= std::min(m.life, m.land + (float)m.rest * 0.1f); }

void motesStep(float dt, const float wind[3]) {
    s_moteClock += dt;
    memcpy(s_wind, wind, sizeof(s_wind));
    for (MoteRing* r : { &s_ringHard, &s_ringSoft })
        while (r->live > 0 && moteOver(r->m[(size_t)((r->head - r->live + r->cap) % r->cap)])) r->live--;
}

// Sekunden bis zum Boden. Erst grob abschreiten, dann einschachteln; 999 = kommt in seiner Lebenszeit nicht an
static float landing(const Mote& m, float floorY) {
    const float end = -m.fall / m.drag;
    const auto y = [&](float t) { return m.y + end * t + (m.vy - end) * (1.0f - expf(-m.drag * t)) / m.drag; };
    float a = 0.0f;
    for (int i = 1; i <= 16; i++) {
        float b = m.life * (float)i / 16.0f;
        if (y(b) > floorY) { a = b; continue; }
        for (int k = 0; k < 6; k++) { const float c = (a + b) * 0.5f; if (y(c) > floorY) a = c; else b = c; }
        return b;
    }
    return 999.0f;
}

void motesBurst(const Burst& b) {
    if (b.kind < 0 || b.kind >= MOTE_KINDS) return;
    const MoteLook& L = MOTE[b.kind];
    MoteRing& r = L.soft ? s_ringSoft : s_ringHard;
    for (int i = 0; i < b.count && r.cap > 0; i++) {
        Mote& m = r.m[(size_t)r.head];
        const auto side = [](float w) { return (moteRnd() * 2.0f - 1.0f) * w; };
        // Streuung als Kugel, nicht als Wuerfel
        float dx, dy, dz, l;
        do { dx = side(1.0f); dy = side(1.0f); dz = side(1.0f); l = dx * dx + dy * dy + dz * dz; } while (l > 1.0f);
        m.x = b.pos[0] + side(b.box[0]); m.y = b.pos[1] + side(b.box[1]); m.z = b.pos[2] + side(b.box[2]);
        m.vx = b.vel[0] + dx * b.spread; m.vy = b.vel[1] + dy * b.spread; m.vz = b.vel[2] + dz * b.spread;
        m.born = s_moteClock - moteRnd() * 0.016f;
        m.life = b.life * (0.7f + 0.6f * moteRnd());
        m.size = b.size * (0.7f + 0.6f * moteRnd());
        m.drag = L.drag * (0.85f + 0.3f * moteRnd());
        m.fall = L.fall * (0.85f + 0.3f * moteRnd());
        if (m.y < b.floorY + 0.02f) m.y = b.floorY + 0.02f;
        m.land = L.soft ? 999.0f : landing(m, b.floorY);
        if (L.rest > 0.0f && !L.soft && b.kind != 7) m.life += L.rest;
        const uint16_t c = b.col[(int)(moteRnd() * (float)b.cols) % b.cols];
        const float tone = 0.92f + 0.16f * moteRnd();
        m.col[0] = (uint8_t)std::min(255.0f, (float)((c >> 11) * 255 / 31) * tone);
        m.col[1] = (uint8_t)std::min(255.0f, (float)(((c >> 5) & 63) * 255 / 63) * tone);
        m.col[2] = (uint8_t)std::min(255.0f, (float)((c & 31) * 255 / 31) * tone);
        m.col[3] = b.alpha;
        m.kind = (uint8_t)b.kind;
        m.seed = (uint8_t)(moteRnd() * 255.0f);
        m.sway = (uint8_t)(L.sway * 100.0f * (0.6f + 0.8f * moteRnd()));
        m.rest = (uint8_t)(L.rest * 10.0f * (b.kind == 7 ? 1.0f : 0.6f + 0.8f * moteRnd()));
        r.head = (r.head + 1) % r.cap;
        r.live = std::min(r.live + 1, r.cap);
        r.dirty = std::min(r.dirty + 1, r.cap);
    }
}

int motesAlive() { return s_ringHard.live + s_ringSoft.live; }

static void drawRing(MoteRing& r) {
    if (r.live <= 0) return;
    if (!r.vbo || r.dirty >= r.cap) setupRing(r);
    glBindVertexArray(r.vao);
    glBindBuffer(GL_ARRAY_BUFFER, r.vbo);
    if (r.dirty > 0) {                                                       // nur die neuen hochladen
        const int from = (r.head - r.dirty + r.cap) % r.cap, one = std::min(r.dirty, r.cap - from);
        glBufferSubData(GL_ARRAY_BUFFER, (GLintptr)(from * sizeof(Mote)), (GLsizeiptr)(one * sizeof(Mote)), &r.m[(size_t)from]);
        if (r.dirty > one) glBufferSubData(GL_ARRAY_BUFFER, 0, (GLsizeiptr)((r.dirty - one) * sizeof(Mote)), r.m.data());
        r.dirty = 0;
    }
    // OpenGL ES 3.0 kennt keinen Anfang fuer Instanzen, deshalb die Zeiger verschieben
    const auto part = [&](int from, int n) {
        const auto at = [&](size_t o) { return (const void*)((size_t)from * sizeof(Mote) + o); };
        glVertexAttribPointer(0, 4, GL_FLOAT, GL_FALSE, sizeof(Mote), at(offsetof(Mote, x)));
        glVertexAttribPointer(1, 4, GL_FLOAT, GL_FALSE, sizeof(Mote), at(offsetof(Mote, vx)));
        glVertexAttribPointer(2, 4, GL_FLOAT, GL_FALSE, sizeof(Mote), at(offsetof(Mote, land)));
        glVertexAttribPointer(3, 4, GL_UNSIGNED_BYTE, GL_TRUE, sizeof(Mote), at(offsetof(Mote, col)));
        glVertexAttribIPointer(4, 4, GL_UNSIGNED_BYTE, sizeof(Mote), at(offsetof(Mote, kind)));
        glDrawArraysInstanced(GL_TRIANGLE_STRIP, 0, 4, n);
    };
    const int from = (r.head - r.live + r.cap) % r.cap, one = std::min(r.live, r.cap - from);
    part(from, one);
    if (r.live > one) part(0, r.live - one);
}

//! Partikel zwischen zwei Entfernungen ins laufende Bild zeichnen. Was bis dahin gesammelt ist, kommt vorher.
void motesDraw(float nearest, float farthest) {
    if (!s_canvas || motesAlive() == 0 || s_moteBad) return;
    if (!s_progMote && !setupMotes()) { s_moteBad = true; return; }
    flushQuads();
    glEnable(GL_DEPTH_TEST);
    glDepthFunc(GL_GEQUAL);
    glDepthMask(GL_FALSE);
    glEnable(GL_BLEND);
    glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
    for (int k = 0; k < 2; k++) {
        glUseProgram(k ? s_progMote : s_progDust);
        setWorld(k ? s_moteLoc : s_dustLoc);
        glUniform1f(k ? s_uMoteTime : s_uDustTime, s_moteClock);
        glUniform3fv(k ? s_uMoteWind : s_uDustWind, 1, s_wind);
        glUniform2f(k ? s_uMoteRange : s_uDustRange, nearest, farthest);
        drawRing(k ? s_ringHard : s_ringSoft);
    }
    glDisable(GL_BLEND);
}

float lifeClock() { return s_moteClock; }
