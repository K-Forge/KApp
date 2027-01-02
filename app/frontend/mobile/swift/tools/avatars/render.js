// Writes each avatar's pieces into the app's asset catalog: `node render.js` (needs Playwright).
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

// `who` joins body, head, what is worn and what is held; here each is drawn on its own.
const source = fs.readFileSync(path.join(__dirname, 'drawings.js'), 'utf8')
  .replace(/const who=.*;\n/, "const who=(body,wear='',hold='')=>({clothes:body,extras:wear,object:hold});\n");
const drawings = { exports: {} };
new Function('module', source)(drawings);
const { A, C, head } = drawings.exports;

// In the order of `A`; the names are the ones `AvatarFigure` has in Swift.
const keys = ['graduate', 'plain', 'systems', 'maths', 'industrial', 'safety', 'psychology',
  'data', 'software', 'marketing', 'trade', 'management', 'professor', 'staff'];
const catalog = path.join(__dirname, '../../KApp/Assets.xcassets/Avatars');
const behind = body => `<g transform="translate(60 56) scale(.9) translate(-60 -56)">${body}</g>`;
const front = body => `<g transform="translate(60 120) scale(.86) translate(-60 -120)">${body}</g>`;

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 360, height: 360 } });
  async function write(name, body) {
    await page.setContent(`<style>body{margin:0;background:transparent}svg{display:block}</style>` +
      `<svg width="360" height="360" viewBox="0 0 120 120">${body}</svg>`);
    const folder = path.join(catalog, `${name}.imageset`);
    fs.mkdirSync(folder, { recursive: true });
    await page.screenshot({ path: path.join(folder, `${name}.png`), omitBackground: true });
    const contents = { images: [{ filename: `${name}.png`, idiom: 'universal', scale: '3x' }], info: { author: 'xcode', version: 1 } };
    fs.writeFileSync(path.join(folder, 'Contents.json'), JSON.stringify(contents, null, 2) + '\n');
  }
  fs.mkdirSync(catalog, { recursive: true });
  fs.writeFileSync(path.join(catalog, 'Contents.json'), JSON.stringify({ info: { author: 'xcode', version: 1 } }, null, 2) + '\n');
  await write('avatar-base', front(head()));
  for (const [i, [, , [from, to], background, character]] of A.entries()) {
    const { clothes, extras, object } = character();
    const fill = `<defs><linearGradient id="g" x1="0" y1="0" x2=".7" y2="1"><stop stop-color="${from}"/>` +
      `<stop offset="1" stop-color="${to}"/></linearGradient></defs><rect width="120" height="120" fill="url(#g)"/>` +
      C(60, 58, 42, '#fff', 'opacity=".12"');
    await write(`avatar-${keys[i]}-background`, fill + behind(background()));
    await write(`avatar-${keys[i]}-clothes`, front(clothes));
    await write(`avatar-${keys[i]}-extras`, front(extras));
    await write(`avatar-${keys[i]}-object`, front(object));
  }
  await browser.close();
})();
