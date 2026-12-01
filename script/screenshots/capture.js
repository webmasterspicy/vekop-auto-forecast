// Captures the screenshots used in docs/user_guide.md and
// docs/functional_specification.md from a freshly seeded local app.
//
// Run (with `docker compose up` running and the database freshly seeded):
//   script/screenshots/run.sh
//
// Uses the seeded local demo accounts (see db/seeds.rb).
const { chromium } = require('playwright');
const path = require('path');

const BASE = process.env.BASE_URL || 'http://localhost:3000';
const OUT = process.env.OUT || path.join(__dirname, '..', '..', 'docs', 'screenshots');
const PASSWORD = process.env.SEED_PASSWORD || 'password123';
const SAMPLES = process.env.SAMPLES || path.join(__dirname, '..', '..', 'data', 'samples');

async function shot(page, name, options = {}) {
  await page.waitForTimeout(400);
  await page.screenshot({ path: path.join(OUT, `${name}.png`), fullPage: options.fullPage !== false });
  console.log(`  ${name}.png`);
}

async function signIn(page, email) {
  await page.goto(`${BASE}/users/sign_in`);
  await page.fill('#user_email', email);
  await page.fill('#user_password', PASSWORD);
  await Promise.all([page.waitForNavigation(), page.click('input[type=submit]')]);
}

async function signOut(context) {
  await context.clearCookies();
}

async function openPlan(page, name) {
  await page.goto(`${BASE}/plans`);
  await Promise.all([page.waitForNavigation(), page.click(`text="${name}"`)]);
  return page.url();
}

async function openProduct(page, planUrl, code) {
  await page.goto(planUrl);
  await Promise.all([page.waitForNavigation(), page.click(`a:text-is("${code}")`)]);
  await page.waitForSelector('.js-plan-table tbody tr');
}

(async () => {
  const browser = await chromium.launch();
  const context = await browser.newContext({ viewport: { width: 1280, height: 860 } });
  const page = await context.newPage();
  console.log(`Capturing ${BASE} -> ${OUT}`);

  // ---- signed out -------------------------------------------------------
  await page.goto(BASE);
  await shot(page, '01_landing');
  await page.goto(`${BASE}/users/sign_up`);
  await shot(page, '02_register', { fullPage: false });
  await page.goto(`${BASE}/pricing`);
  await shot(page, '29_pricing');

  // ---- full tier ------------------------------------------------------------
  await signIn(page, 'full@example.com');
  await shot(page, '03_dashboard');
  await page.goto(`${BASE}/plans`);
  await shot(page, '04_plans');

  const planUrl = await openPlan(page, 'Sales plan 2027');
  await shot(page, '07_plan_overview');

  await page.goto(`${planUrl}/uploads/new`);
  await shot(page, '05_upload_form');
  await page.setInputFiles('#upload_file', path.join(SAMPLES, 'invalid_example.csv'));
  await page.check('#upload_mode_append');
  await Promise.all([page.waitForNavigation(), page.click('input[type=submit]')]);
  await shot(page, '06_upload_report');

  await page.goto(planUrl);
  const runLink = await page.$('a[href*="/runs/"]');
  if (runLink) { await page.goto(BASE + await runLink.getAttribute('href')); }

  await openProduct(page, planUrl, 'P-120');
  await shot(page, '09_planner_trend_break');
  await page.click('button[data-mode="trend"]');
  await shot(page, '10_planner_trend_line_mode', { fullPage: false });

  await openProduct(page, planUrl, 'P-100');
  await shot(page, '11_planner_seasonal');

  await openProduct(page, planUrl, 'P-320');
  await shot(page, '12_manual_planning', { fullPage: false });

  await openProduct(page, planUrl, 'P-220');
  await Promise.all([page.waitForNavigation(), page.click('a:has-text("Edit actuals")')]);
  await shot(page, '25_edit_actuals', { fullPage: false });

  await page.goto(`${BASE}/reporting/compare`);
  await page.selectOption('select[name="a"]', { label: 'Sales plan 2027' });
  await page.selectOption('select[name="b"]', { label: 'Sales plan 2026 (closed)' });
  await Promise.all([page.waitForNavigation(), page.click('input[type=submit][value="Compare"]')]);
  await shot(page, '26_plan_comparison');

  await page.goto(`${planUrl}/groups`);
  await shot(page, '13_hierarchy');
  await Promise.all([page.waitForNavigation(), page.click('a:text-is("BEV")')]);
  await shot(page, '14_group_forecast');

  await page.goto(`${planUrl}/report`);
  await shot(page, '15_report');

  await page.goto(`${BASE}/api-docs`);
  await shot(page, '16_api_docs');
  await page.goto(`${BASE}/api-docs/explorer`);
  await page.waitForSelector('.opblock', { timeout: 15000 });
  await shot(page, '27_api_explorer', { fullPage: false });
  await page.goto(`${BASE}/project`);
  await shot(page, '28_project_page');

  await page.goto(`${BASE}/plans`);
  await Promise.all([page.waitForNavigation(), page.click('a:text-is("Copy as new plan")')]);
  await shot(page, '17_copy_plan', { fullPage: false });

  // pro-forma invoice of the seeded annual subscription
  await page.goto(`${BASE}/profile`);
  const proForma = await page.$('a[href^="/subscriptions/"]');
  if (proForma) {
    await page.goto(BASE + await proForma.getAttribute('href'));
    await shot(page, '30_pro_forma');
  }

  // ---- demo tier --------------------------------------------------------------
  await signOut(context);
  await signIn(page, 'demo@example.com');
  const demoPlan = await openPlan(page, 'My first forecast');
  await shot(page, '18_demo_plan');
  await openProduct(page, demoPlan, 'W-01');
  await shot(page, '19_demo_product');
  await page.goto(`${BASE}/profile`);
  await shot(page, '20_profile_upgrade');

  // ---- admin ------------------------------------------------------------------
  await signOut(context);
  await signIn(page, 'admin@example.com');
  await page.goto(`${BASE}/admin`);
  await shot(page, '21_admin_overview');
  await page.goto(`${BASE}/admin/users`);
  await shot(page, '22_admin_users');
  await page.goto(`${BASE}/admin/subscriptions`);
  await shot(page, '31_admin_subscriptions');
  await page.goto(`${BASE}/admin/settings`);
  await shot(page, '23_admin_settings');

  // ---- e-mails (development mailbox) ----------------------------------------------
  await page.goto(`${BASE}/letter_opener`);
  await shot(page, '24_emails', { fullPage: false });

  await browser.close();
})().catch((error) => {
  console.error(error);
  process.exit(1);
});
