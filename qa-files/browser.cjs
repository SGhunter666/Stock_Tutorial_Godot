const { chromium } = require('playwright');
(async () => {
  const browser = await chromium.launch({
    headless: true,
    args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader']
  });
  try {
    const page = await browser.newPage({ viewport: { width: 1440, height: 900 } });
    page.on('console', line => console.log(line.text()));
    page.on('pageerror', error => console.error(error));
    await page.goto('http://127.0.0.1:8000/');
    await page.waitForFunction(() => window.smaAcceptance, {}, { timeout: 100000 });
    const result = await page.evaluate(() => window.smaAcceptance);
    if (result !== 'ACCEPTANCE PASS') throw new Error(result);
    await page.reload();
    await page.waitForFunction(() => window.smaAcceptance, {}, { timeout: 15000 });
    const reopened = await page.evaluate(() => window.smaAcceptance);
    if (reopened !== 'REOPEN PASS') throw new Error(reopened);
  } finally {
    await browser.close();
  }
})().catch(error => { console.error(error); process.exitCode = 1; });
