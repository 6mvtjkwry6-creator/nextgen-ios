// Renders the live Next Gen site at Android phone size (1080x1920) for the Play Store listing.
const { chromium } = require('playwright');
const fs = require('fs');
(async () => {
  fs.mkdirSync('screenshots', { recursive: true });
  const browser = await chromium.launch();
  const ctx = await browser.newContext({
    viewport: { width: 360, height: 640 }, deviceScaleFactor: 3, isMobile: true, hasTouch: true,
    userAgent: 'Mozilla/5.0 (Linux; Android 14; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36 NextGenApp/1.0 NextGenAndroid',
    locale: 'en-GB',
  });
  const page = await ctx.newPage();
  const settle = async (ms = 6000) => {
    await page.waitForTimeout(ms);
    const reject = page.getByText('Reject', { exact: true });
    if (await reject.count()) { await reject.first().click().catch(() => {}); await page.waitForTimeout(800); }
  };
  const snap = async (name) => { await page.screenshot({ path: `screenshots/${name}.png` }); console.log('saved', name); };
  await page.goto('https://nextgenlearninguk.com/', { waitUntil: 'networkidle', timeout: 60000 }).catch(() => {});
  await settle();
  await snap('01-home');
  for (const [i, y] of [[2, 560], [3, 1250], [4, 1950], [5, 2700]]) {
    await page.evaluate((v) => window.scrollTo(0, v), y); await page.waitForTimeout(1500);
    await snap(`0${i}-home-scroll`);
  }
  await page.goto('https://nextgenlearninguk.com/free-evaluation', { waitUntil: 'networkidle', timeout: 60000 }).catch(() => {});
  await settle(4000); await snap('06-free-evaluation');
  await page.goto('https://nextgenlearninguk.com/ResourceHub', { waitUntil: 'networkidle', timeout: 60000 }).catch(() => {});
  await settle(4000); await snap('07-resources');
  await browser.close();
})();
