// Render the drawables of the Android home screen widget from the app's SVGs.
//   node tools/gen_widget_images.js      (needs Playwright with Chromium)
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const root = path.join(__dirname, '..', 'app');
const out = path.join(root, 'android/app/src/main/res/drawable-nodpi');
const sets = { items: ['item', 160], weather: ['weather', 144], mascot: ['mascot', 192] };

(async () => {
  fs.mkdirSync(out, { recursive: true });
  const browser = await chromium.launch();
  const page = await browser.newPage();
  for (const [dir, [prefix, size]] of Object.entries(sets)) {
    await page.setViewportSize({ width: size, height: size });
    for (const file of fs.readdirSync(path.join(root, 'assets', dir))) {
      if (!file.endsWith('.svg') || file === 'icon.svg') continue;
      const svg = fs.readFileSync(path.join(root, 'assets', dir, file), 'utf8');
      await page.setContent(`<style>body{margin:0}svg{display:block;width:${size}px;height:${size}px}</style>${svg}`);
      await page.screenshot({ path: path.join(out, `widget_${prefix}_${path.basename(file, '.svg')}.png`), omitBackground: true });
    }
  }
  await browser.close();
})();
