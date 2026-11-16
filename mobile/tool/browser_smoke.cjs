// Optional local browser QA. Requires Playwright and an existing Chromium browser.
const { chromium } = require('playwright');
const fs = require('node:fs/promises');
const path = require('node:path');
let activeBrowser;
let activePage;
(async () => {
  const out = path.resolve(__dirname, '../../design/stitch/browser');
  await fs.mkdir(out, { recursive: true });
  const browser = await chromium.launch({ headless: true, executablePath: process.env.BRAG_BROWSER || '/Applications/Brave Browser.app/Contents/MacOS/Brave Browser' });
  activeBrowser = browser;
  const page = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2 });
  activePage = page;
  const errors = [];
  const tiles = [];
  page.on('pageerror', e => errors.push(e.message));
  page.on('response', r => { if (r.url().startsWith('https://tiles.goong.io/')) tiles.push({status:r.status()}); });
  page.on('requestfailed', r => { if (r.url().startsWith('https://tiles.goong.io/')) tiles.push({failure:r.failure()?.errorText}); });
  await page.goto('http://127.0.0.1:5173');
  await page.waitForTimeout(3000);
  const placeholder = page.locator('flt-semantics-placeholder');
  if (await placeholder.count()) await placeholder.evaluate(el => el.click());
  await page.getByRole('textbox', { name: 'Email', exact: true }).waitFor({ timeout: 20000 });
  await page.screenshot({ path: path.join(out, 'login-mobile.png') });
  async function enter(name, value) {
    const field = page.getByRole('textbox', { name: new RegExp('^' + name) });
    await field.click();
    await page.waitForTimeout(250);
    await field.press('ControlOrMeta+A');
    await field.pressSequentially(value, { delay: 45 });
    await page.waitForTimeout(150);
    if (await field.inputValue() !== value) {
      await field.press('ControlOrMeta+A');
      await field.pressSequentially(value, { delay: 45 });
      await page.waitForTimeout(150);
    }
    if (await field.inputValue() !== value) throw new Error(`Input ${name} did not receive complete keyboard input`);
  }
  await enter('Email', 'ha@brag.demo');
  await enter('Mật khẩu', 'Brag@123');
  await page.getByRole('button', { name: 'Đăng nhập', exact: true }).click();
  await page.getByRole('heading', { name: 'Bạn muốn đi đâu?', exact: true }).waitFor();
  await page.waitForTimeout(6000);
  await page.screenshot({ path: path.join(out, 'passenger-map-mobile.png') });
  await page.mouse.move(195, 660); await page.mouse.wheel(0, 700); await page.waitForTimeout(300);
  await page.getByRole('button', { name: 'Xem cước ước tính', exact: true }).click();
  await page.getByRole('heading', { name: 'Xác nhận chuyến đi', exact: true }).waitFor();
  await page.screenshot({ path: path.join(out, 'fare-mobile.png') });
  await page.getByRole('button', { name: 'Đăng xuất', exact: true }).click();
  await page.getByRole('button', { name: 'Xác nhận', exact: true }).click();
  await enter('Email', 'admin@brag.demo');
  await enter('Mật khẩu', 'Brag@123');
  await page.getByRole('button', { name: 'Đăng nhập', exact: true }).click();
  await page.getByRole('heading', { name: 'Quản lý tài khoản', exact: true }).waitFor();
  await page.screenshot({ path: path.join(out, 'admin-mobile.png') });
  await page.setViewportSize({ width: 1280, height: 900 }); await page.waitForTimeout(300);
  await page.screenshot({ path: path.join(out, 'admin-desktop.png') });
  await fs.writeFile(path.join(out, 'result.json'), JSON.stringify({ errors, tiles, checked: ['login', 'map markers', 'fare confirmation', 'logout', 'admin', 'desktop'] }, null, 2));
  await browser.close();
  if (errors.length) throw new Error(errors.join('\n'));
  console.log('Browser smoke passed');
})().catch(async e => { console.error(e); if (activePage) { await activePage.screenshot({path:'/private/tmp/brag-browser-failure.png'}); console.error(await activePage.locator('body').ariaSnapshot()); } if (activeBrowser) await activeBrowser.close(); process.exitCode = 1; });
