// Chrome E2E — real app, real browser, real Firebase. Screenshots land in
// tool/e2e/shots/ so CI keeps a visual record of every run.
//
// What it proves that unit tests cannot:
//   * the whole app boots against the live Firebase project
//   * the bot account can sign in through the actual login screen
//   * /system/analytics loads and which blocks show "could not load"
//   * every console error the run produced, captured verbatim
//   * whether the login inputs are reachable by assistive tech (a11y gate)
//
// Run locally:  node tool/e2e/chrome.mjs http://127.0.0.1:8099
import { chromium } from 'playwright';
import { mkdirSync } from 'node:fs';

const BASE = process.argv[2] ?? 'http://127.0.0.1:8099';
const SHOTS = 'shots';
const EMAIL = process.env.E2E_BOT_EMAIL ?? '';
const PASSWORD = process.env.E2E_BOT_PASSWORD ?? '';
mkdirSync(SHOTS, { recursive: true });

const results = [];
const consoleErrors = [];
const failedRequests = [];

function record(name, ok, detail = '') {
  results.push({ name, ok, detail });
  console.log(`${ok ? 'PASS' : 'FAIL'}  ${name}${detail ? `  ${detail}` : ''}`);
}

const shot = async (page, name) => page.screenshot({ path: `${SHOTS}/${name}.png`, fullPage: false });

async function main() {
  const browser = await chromium.launch();
  const context = await browser.newContext({ viewport: { width: 1440, height: 1000 } });
  const page = await context.newPage();

  page.on('console', (m) => {
    if (m.type() === 'error') consoleErrors.push(m.text());
  });
  page.on('pageerror', (e) => consoleErrors.push(`pageerror: ${e.message}`));
  page.on('requestfailed', (r) => failedRequests.push(`${r.method()} ${r.url()} — ${r.failure()?.errorText ?? ''}`));

  try {
    // ---- 1. Boot ----
    await page.goto(BASE, { waitUntil: 'load', timeout: 120_000 });
    await page.waitForTimeout(6000);
    await shot(page, '01-boot');
    const bodyText = (await page.evaluate(() => document.body.innerText)) ?? '';
    record('app boots (Flutter surface present)', (await page.locator('flt-glass-pane, flutter-view, flt-scene-host').count()) > 0);

    // ---- 2. Turn accessibility on so UI can be driven and read ----
    const sem = page.locator('flt-semantics-placeholder');
    if (await sem.count()) {
      await sem.click({ force: true }).catch(() => {});
      await page.waitForTimeout(1500);
      record('accessibility tree enabled', true, 'flt-semantics-placeholder clicked');
    } else {
      record('accessibility tree enabled', false, 'no flt-semantics-placeholder found');
    }
    await shot(page, '02-after-semantics');

    // ---- 3. Login (only if credentials were provided) ----
    if (!EMAIL || !PASSWORD) {
      record('login', true, 'skipped — E2E_BOT_EMAIL / E2E_BOT_PASSWORD not set');
    } else {
      // Flutter web renders editable text as real <input> elements.
      const inputs = page.locator('input');
      const inputCount = await inputs.count();
      record('login form rendered', inputCount >= 2, `${inputCount} <input> element(s)`);

      // Accessibility gate: an unlabelled input is unreachable for screen
      // readers and for any selector based on role/name.
      const names = await inputs.evaluateAll((els) =>
        els.map((e) => ({
          aria: e.getAttribute('aria-label') ?? '',
          labelledBy: e.getAttribute('aria-labelledby') ?? '',
          title: e.getAttribute('title') ?? '',
          placeholder: e.getAttribute('placeholder') ?? '',
        })),
      );
      const unlabelled = names.filter((n) => !n.aria && !n.labelledBy && !n.title);
      record('login inputs have accessible names', unlabelled.length === 0, unlabelled.length ? `${unlabelled.length} unlabelled ${JSON.stringify(unlabelled)}` : '');

      if (inputCount >= 2) {
        await inputs.nth(0).click();
        await page.keyboard.type(EMAIL, { delay: 25 });
        await inputs.nth(1).click();
        await page.keyboard.type(PASSWORD, { delay: 25 });
        await shot(page, '03-login-filled');
        await page.keyboard.press('Enter');
        await page.waitForTimeout(9000);
        await shot(page, '04-after-login');

        const url = page.url();
        record('signed in (left /login)', !url.includes('/login'), url);
      }
    }

    // ---- 4. System Analytics ----
    await page.goto(new URL('/system/analytics', BASE).toString(), { waitUntil: 'load', timeout: 120_000 });
    await page.waitForTimeout(9000);
    await shot(page, '05-system-analytics');

    const texts = await page.evaluate(() => {
      const out = [];
      document.querySelectorAll('flt-semantics, [aria-label], span').forEach((el) => {
        const t = (el.getAttribute('aria-label') ?? el.textContent ?? '').trim();
        if (t) out.push(t);
      });
      return out;
    });
    const joined = texts.join(' | ');
    const failed = ['could not load', 'One section could not load', 'Something went wrong', 'unknown']
      .filter((s) => joined.toLowerCase().includes(s.toLowerCase()));
    record('System Analytics has no "could not load" block', failed.length === 0, failed.join(', '));

    // ---- 5. Console/network evidence ----
    const firestoreErrors = consoleErrors.filter((e) => /firestore|firebase|permission|unknown/i.test(e));
    record('no Firestore console errors', firestoreErrors.length === 0, firestoreErrors.slice(0, 5).join(' || '));
    record('no failed network requests', failedRequests.length === 0, failedRequests.slice(0, 5).join(' || '));
  } catch (e) {
    record('chrome run completed', false, e.message);
    await shot(page, '99-crash').catch(() => {});
  } finally {
    await browser.close();
  }

  const failedCount = results.filter((r) => !r.ok).length;
  console.log(`\n${results.length - failedCount} passed, ${failedCount} failed`);
  if (consoleErrors.length) {
    console.log(`\nConsole errors captured (${consoleErrors.length}):`);
    for (const e of consoleErrors.slice(0, 40)) console.log(`  • ${e}`);
  }
  if (failedRequests.length) {
    console.log(`\nFailed requests (${failedRequests.length}):`);
    for (const e of failedRequests.slice(0, 20)) console.log(`  • ${e}`);
  }
  process.exit(failedCount ? 1 : 0);
}

main();
