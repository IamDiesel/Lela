// Erzeugt die Schaubilder fuer das README aus den Bildschirmfotos in docs/images/:
//   docs/images/showcase/hero.jpg          Titelbild (JPEG: die Farbverlaeufe machten ein PNG 2 MB gross)
//   docs/images/showcase/<name>.png        Bildschirmfoto im Tablet-Rahmen
//
// Aufruf im Projektordner (Node.js mit Playwright und dessen Chromium,
// einmalig: npm install -g playwright && npx playwright install chromium):
//   node tools/readme/make_showcase.cjs
//
// Nach neuen Bildschirmfotos (tools/diag/lela_remote.py) einfach erneut starten.
// Die Vorlage ist tools/readme/showcase.html; die Schrift Montserrat muss auf
// dem Rechner installiert sein, sonst nimmt der Browser eine Ersatzschrift.
const { chromium } = require("playwright");
const { pathToFileURL } = require("node:url");
const path = require("node:path");
const fs = require("node:fs");

const shots  = path.resolve(process.argv[2] || path.join(__dirname, "../../docs/images"));
const outDir = path.resolve(process.argv[3] || path.join(shots, "showcase"));

// Bildschirmfotos, die einzeln gerahmt werden (Dateiname ohne .png).
const FRAMES = ["home", "quick-settings", "home-assistant", "catmat", "baby-monitor", "baby-fullscreen",
                "baby-video-settings", "video-overlay", "settings"];

async function main() {
  for (const name of FRAMES) {
    if (!fs.existsSync(path.join(shots, `${name}.png`))) throw new Error(`Bildschirmfoto fehlt: ${name}.png in ${shots}`);
  }
  fs.mkdirSync(outDir, { recursive: true });

  const browser = await chromium.launch();
  try {
    // Doppelte Aufloesung: die Bilder bleiben auch auf hochaufloesenden Schirmen scharf.
    const page = await browser.newPage({ viewport: { width: 1400, height: 900 }, deviceScaleFactor: 2 });
    const url = pathToFileURL(path.join(__dirname, "showcase.html"));
    url.searchParams.set("shots", pathToFileURL(shots).href);
    url.searchParams.set("frames", FRAMES.join(","));
    await page.goto(url.href);
    await page.evaluate(() => document.fonts.ready);
    await page.waitForFunction(() => [...document.images].every((img) => img.complete && img.naturalWidth > 0));

    await page.locator("#hero").screenshot({ path: path.join(outDir, "hero.jpg"), type: "jpeg", quality: 90 });

    // Die gerahmten Bilder einzeln, mit durchsichtigem Hintergrund: passt auf helle und dunkle Seiten.
    for (const name of FRAMES) {
      await page.locator(`#frame-${name}`).screenshot({ path: path.join(outDir, `${name}.png`), omitBackground: true });
    }
  } finally {
    await browser.close();
  }
  console.log(`${FRAMES.length + 1} Bilder in ${outDir}`);
}

main().catch((error) => { console.error(error.message); process.exit(1); });
