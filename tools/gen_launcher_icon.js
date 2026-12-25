// Render the Android launcher icons from app/assets/mascot/icon.svg.
//   node tools/gen_launcher_icon.js      (needs Playwright with Chromium)
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const root = path.join(__dirname, '..', 'app');
const res = path.join(root, 'android/app/src/main/res');
const full = fs.readFileSync(path.join(root, 'assets/mascot/icon.svg'), 'utf8');
// Adaptive foreground: the cloud alone, inside the central safe zone (66 of 108 dp).
const cloud = full
  .replace(/<rect x="0" y="0" width="240" height="240"[^>]*\/>/, '')
  .replace('viewBox="0 0 240 240"', 'viewBox="-52 -52 344 344"');
const densities = { mdpi: 1, hdpi: 1.5, xhdpi: 2, xxhdpi: 3, xxxhdpi: 4 };

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage();
  const render = async (svg, size, radius, out) => {
    await page.setViewportSize({ width: size, height: size });
    await page.setContent(`<style>body{margin:0}svg{display:block;width:${size}px;height:${size}px;border-radius:${radius}px}</style>${svg}`);
    await page.screenshot({ path: out, omitBackground: true });
  };
  for (const [name, k] of Object.entries(densities)) {
    await render(full, 48 * k, 10 * k, path.join(res, `mipmap-${name}/ic_launcher.png`));
    await render(cloud, 108 * k, 0, path.join(res, `mipmap-${name}/ic_launcher_foreground.png`));
  }
  await browser.close();
})();
