// Writes each avatar's pieces into the app's asset catalog: `node render.js` (needs Playwright).
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

// `who` joins body, head, what is worn and what is held; here each is drawn on its own.
const source = fs.readFileSync(path.join(__dirname, 'drawings.js'), 'utf8')
  .replace(/const who=.*;\n/, "const who=(body,wear='',hold='')=>({clothes:body,extras:wear,object:hold});\n");
const drawings = { exports: {} };
new Function('module', source)(drawings);
const { A, C, R, P, L, SKIN, head, held } = drawings.exports;

// In the order of `A`; the names are the ones `AvatarFigure` has in Swift.
const keys = ['graduate', 'plain', 'systems', 'maths', 'industrial', 'safety', 'psychology',
  'data', 'software', 'marketing', 'trade', 'management', 'professor', 'staff'];
const catalog = path.join(__dirname, '../../KApp/Assets.xcassets/Avatars');
const behind = body => `<g transform="translate(60 56) scale(.9) translate(-60 -56)">${body}</g>`;
const front = body => `<g transform="translate(60 120) scale(.86) translate(-60 -120)">${body}</g>`;

// For small sizes the scenery and its words go, the person comes closer and what they hold grows, with a white edge.
// Where that thing says too little at 34 points, another stands in for it.
const brain = P('M81 28c-3-6 2-12 7-11 1-5 8-7 12-4 5-2 11 1 11 6 5 2 6 9 2 12 1 5-5 9-10 7-3 4-10 3-12-1-5 1-10-2-10-9z',
  '#ff6f9f', 'stroke="#8f2f57" stroke-width="1.6"') +
  L('M87 22q5 0 4 5t-6 4M97 17q-3 5 2 7t7-1M95 30q5-3 8 1t7 0M92 33q2 3 6 2', '#8f2f57', 2);
const card = R(38, 88, 44, 30, '#fff', 4, 'stroke="#d51a65" stroke-width="3"') + C(50, 99, 5.5, SKIN) +
  P('M43 112q7-11 14 0z', '#539392') + L('M63 98h13M63 106h10', '#522567', 3.5);
const stand = {
  psychology: () => held('#c9748f', `<g transform="translate(60 106) scale(1.3) translate(-97 -29)">${brain}</g>`,
    [37, 108, 1], [83, 108, -1]),
  staff: () => L('M48 83L54 90M72 83L66 90', '#d51a65', 3.5) + held('#539392', card, [36, 104, 1], [84, 104, -1]),
};
const closer = body => `<g transform="translate(60 120) scale(.98) translate(-60 -120)">${body}</g>`;
// The mug is tall: any larger and it hides the smile.
const bigger = (body, by = 1.22) => `<g transform="translate(60 120) scale(${by}) translate(-60 -120)" ` +
  `style="filter:drop-shadow(0 0 1.6px #fff) drop-shadow(0 0 1px #fff)">${body}</g>`;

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
    const thing = stand[keys[i]]?.() ?? object;
    await write(`avatar-${keys[i]}-small`, fill + closer(clothes + head() + extras + (thing && bigger(thing, keys[i] === 'software' ? 1.06 : undefined))));
  }
  await browser.close();
})();
