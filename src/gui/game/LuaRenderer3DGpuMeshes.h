// Lola-Kart 3D · Freigestellte Modelle auf der Grafikeinheit (r3d.scene: Mathespiel, Duell, Katzenstrand, Huetchen, Garage),
// eingebunden von LuaRenderer3DGpu.cpp
//
// Die Teile sind dieselben wie bei den Karts (kartModel), gezeichnet mit denselben Programmen. Sie kommen in ein eigenes
// durchsichtiges Bild mit eigener Tiefe und von dort wie jedes andere Bild in die Reihe der Anzeigen. So stimmt die Reihenfolge
// mit Schrift davor und dahinter, und die Tiefe der Strecke bleibt, wie sie ist. Der Prozessor rastert und kopiert dafuer nichts mehr.
#pragma once

struct MeshPic { GLuint fbo = 0, tex = 0, depth = 0; int w = 0, h = 0; };
static constexpr int MESH_PICS = 12;                           // so viele je Bild, mehr zeichnet der Prozessor
static MeshPic  s_meshPic[MESH_PICS];
static int      s_meshAt = 0;
static uint32_t s_meshFrame = 0;

static bool meshPic(MeshPic& p, int w, int h) {
    if (p.w >= w && p.h >= h && p.w * p.h <= w * h * 3) return true;
    if (p.fbo) { glDeleteFramebuffers(1, &p.fbo); glDeleteTextures(1, &p.tex); glDeleteRenderbuffers(1, &p.depth); p = MeshPic(); }
    const int W = (w + 63) & ~63, H = (h + 63) & ~63;            // wachsende Kaesten (Tor geht auf) bauen nicht jedes Bild neu
    glActiveTexture(GL_TEXTURE0);
    p.tex = target2D(GL_RGBA8, W, H);
    glGenRenderbuffers(1, &p.depth);
    glBindRenderbuffer(GL_RENDERBUFFER, p.depth);
    glRenderbufferStorage(GL_RENDERBUFFER, GL_DEPTH_COMPONENT24, W, H);
    glGenFramebuffers(1, &p.fbo);
    glBindFramebuffer(GL_FRAMEBUFFER, p.fbo);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, p.tex, 0);
    glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_RENDERBUFFER, p.depth);
    p.w = W; p.h = H;
    return glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE;
}

bool meshes(const Frame& f, float x, float y, float dw, float dh, bool smooth) {
    if (!s_canvas || !f.karts || !f.fixed || !staticReady()) return false;
    if (s_meshFrame != s_frameNo) { s_meshFrame = s_frameNo; s_meshAt = 0; }
    if (s_meshAt >= MESH_PICS) return false;
    dropChanged();
    worldDone();
    MeshPic& P = s_meshPic[s_meshAt];
    const bool ok = meshPic(P, f.w, f.h);
    const GLboolean cut = glIsEnabled(GL_SCISSOR_TEST);
    if (ok) {
        s_meshAt++;
        glBindFramebuffer(GL_FRAMEBUFFER, P.fbo);
        glDisable(GL_SCISSOR_TEST);
        glDisable(GL_BLEND);
        glEnable(GL_DEPTH_TEST);
        glDepthMask(GL_TRUE);
        glDepthFunc(GL_GREATER);
        glClearDepthf(0.0f);
        glClearColor(0.0f, 0.0f, 0.0f, 0.0f);
        glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT);
        glViewport(0, 0, f.w, f.h);
        const float view[4] = { 2.0f / (float)f.w, 2.0f / (float)f.h, -1.0f, -1.0f };
        staticUpload(*f.fixed, f, view);
        if (s_coatTex) bindTex(4, GL_TEXTURE_2D, s_coatTex);
        glActiveTexture(GL_TEXTURE0);
        KartGeo g = *f.karts;
        for (int from = 0; from < f.karts->partCount; from += KART_PARTS) {
            g.parts = f.karts->parts + from;
            g.partCount = std::min(KART_PARTS, f.karts->partCount - from);
            kartUpload(g, f, view);
            drawKarts(f);
        }
        s_kaNow = nullptr;
        static const GLenum DEPTH = GL_DEPTH_ATTACHMENT;
        glInvalidateFramebuffer(GL_FRAMEBUFFER, 1, &DEPTH);
    }
    glBindFramebuffer(GL_FRAMEBUFFER, s_fbo);
    glViewport(0, 0, s_w, s_h);
    glDepthMask(GL_FALSE);
    if (cut) glEnable(GL_SCISSOR_TEST); else glDisable(GL_SCISSOR_TEST);
    glActiveTexture(GL_TEXTURE0);
    if (!ok) return false;
    const GLint look = smooth ? GL_LINEAR : GL_NEAREST;
    glBindTexture(GL_TEXTURE_2D, P.tex);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, look);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, look);
    Quad2* q = addQuad(P.tex, false);
    place(q, x, y, x + dw, y + dh, NEAR, 0, 0, (float)f.w / (float)P.w, (float)f.h / (float)P.h);
    paint(q, 0xFFFF, 255, K_READY);
    return true;
}
