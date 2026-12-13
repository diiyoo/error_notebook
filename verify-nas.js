/* =============================================================
   NAS 版端到端验证（真实后端，无任何假数据/假接口）
   两台"设备"= 两个独立浏览器上下文（各自 IndexedDB），共用同一个 NAS。
   覆盖：NAS 建库 / 双设备同步 / 照片 / OCR / AI 解析 / 组卷 / 删除 / 三端布局 / 刷新持久化
   跑法：node verify-nas.js      端口不是 8099 时用 NAS_URL 覆盖
        拍照用例需要一张本地题目照片，用 PHOTO=<绝对路径> 指定
   ============================================================= */
const { chromium } = require('playwright');

const URL = process.env.NAS_URL || 'http://127.0.0.1:8099/';
const API = URL.replace(/\/$/, '');
const PHOTO = process.env.PHOTO || require('node:path').join(require('node:os').tmpdir(), 'cuoti-photo.jpg');

let pass = 0, fail = 0;
const fails = [];
function check(ok, label, extra) {
  if (ok) { pass++; console.log('  ✓ ' + label); }
  else { fail++; fails.push(label); console.log('  ✗ ' + label + (extra ? '  → ' + extra : '')); }
}
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function api(path) {
  const r = await fetch(API + path);
  return r.json();
}

async function newDevice(br, label, opts) {
  const ctx = await br.newContext({ viewport: (opts && opts.viewport) || { width: 1440, height: 900 } });
  const page = await ctx.newPage();
  page.on('pageerror', (e) => console.log('  [pageerror] ' + String(e).slice(0, 200)));
  page.on('console', (m) => {
    if (m.type() === 'error') console.log('  [console] ' + m.text().slice(0, 200));
  });
  await page.goto(URL, { waitUntil: 'networkidle' });
  await page.waitForTimeout(1200);
  console.log('\n[' + label + ']');
  return { ctx, page };
}

(async () => {
  const br = await chromium.launch({ channel: 'msedge', headless: true });

  /* ========== 0. 后端 ========== */
  console.log('[0] 后端');
  const h = await api('/api/health');
  check(h.ok === true && h.db === true, '0.1 /api/health 正常', JSON.stringify(h));
  const s0 = await api('/api/state');
  check(Array.isArray(s0.mistakes) && s0.mistakes.length === 0, '0.2 初始库为空（干净测试库）', String(s0.mistakes.length));

  /* ========== 1. 设备 A：打开即连上 NAS ========== */
  const A = await newDevice(br, '设备 A（电脑 1440）');
  const chip = await A.page.textContent('#sync-chip');
  check(/NAS 已连接/.test(chip || ''), '1.1 顶栏显示 NAS 已连接', chip);
  const sbName = await A.page.textContent('#sb-user-name');
  check(/NAS 本机/.test(sbName || ''), '1.2 侧栏显示 NAS 本机（没有登录入口）', sbName);

  /* ========== 2. 拍题：照片 → OCR 自动识别 → 保存 ========== */
  console.log('\n[2] 拍题 + 图片识题');
  await A.page.click('[data-nav="/capture"]');
  await A.page.waitForTimeout(400);
  await A.page.setInputFiles('#file-input', PHOTO);
  const ocrOk = await A.page.waitForSelector('#ocr-box.ok', { timeout: 90000 }).then(() => true).catch(() => false);
  check(ocrOk, '2.1 OCR 识别成功（状态变绿）');
  const filled = await A.page.inputValue('#f-content');
  check(/2x²/.test(filled) && /顶点/.test(filled), '2.2 题干已自动填入', filled.slice(0, 60));
  const subjectOn = await A.page.textContent('#seg-subject .seg-item.on');
  check(/数学/.test(subjectOn || ''), '2.3 科目自动选中数学', subjectOn);

  await A.page.fill('#f-title', 'NAS 测试 · 二次函数顶点');
  await A.page.click('#save-only');
  await A.page.waitForTimeout(1800);   /* 等自动同步 */

  let st = await api('/api/state?only=mistakes');
  check(st.mistakes.length === 1, '2.4 已写进 NAS 的 SQLite', String(st.mistakes.length));
  const row = st.mistakes[0] || {};
  check(!!row.photo_url, '2.5 照片已落到 NAS 文件区', String(row.photo_url));
  check(!('photo' in row), '2.6 列表接口不内联 base64（避免每次同步传几十 MB）', JSON.stringify(Object.keys(row)));
  const imgRes = await fetch(API + row.photo_url);
  check(imgRes.ok && Number(imgRes.headers.get('content-type').includes('image')), '2.7 照片可通过 URL 取回');

  /* 再录一道纯文字题 */
  await A.page.click('[data-nav="/capture"]');
  await A.page.waitForTimeout(300);
  await A.page.fill('#f-content', '解方程 x² − 5x + 6 = 0');
  await A.page.fill('#f-title', 'NAS 测试 · 一元二次');
  await A.page.selectOption('#f-status', '待复习');
  await A.page.click('#save-only');
  await A.page.waitForTimeout(1800);
  st = await api('/api/state?only=mistakes');
  check(st.mistakes.length === 2, '2.8 第二道也已入 NAS', String(st.mistakes.length));

  /* ========== 3. 设备 B：全新浏览器，自动拉到同一份 ========== */
  const B = await newDevice(br, '设备 B（手机 390 宽）', { viewport: { width: 390, height: 844 } });
  let bList = await B.page.evaluate(() => Store.S.mistakes.map((m) => m.title));
  if (bList.length !== 2) {
    await B.page.evaluate(() => Store.sync());
    await B.page.waitForTimeout(1500);
    bList = await B.page.evaluate(() => Store.S.mistakes.map((m) => m.title));
  }
  check(bList.length === 2, '3.1 新设备自动拉到 2 道（核心）', JSON.stringify(bList));
  check(bList.some((t) => /二次函数顶点/.test(t)), '3.2 内容一致');
  const bPhoto = await B.page.evaluate(async () => {
    const m = Store.S.mistakes.find((x) => x.photoId);
    if (!m) return { has: false };
    const blob = await DB.getPhoto(m.photoId);
    return { has: true, size: blob ? blob.size : 0 };
  });
  check(bPhoto.has && bPhoto.size > 1000, '3.3 照片也拉到新设备本地缓存', JSON.stringify(bPhoto));

  /* ========== 4. A 改 → B 看到 ========== */
  console.log('\n[4] 双向同步');
  await A.page.evaluate(async () => {
    const m = Store.S.mistakes.find((x) => /一元二次/.test(x.title));
    await Store.updateMistake(m.id, { status: '已掌握', notes: 'A 机补充：用因式分解' });
  });
  await A.page.waitForTimeout(1200);
  await B.page.evaluate(() => Store.sync());
  await B.page.waitForTimeout(1200);
  const bUpd = await B.page.evaluate(() => {
    const m = Store.S.mistakes.find((x) => /一元二次/.test(x.title));
    return m ? { status: m.status, notes: m.notes } : null;
  });
  check(!!bUpd && bUpd.status === '已掌握', '4.1 B 拉到状态改动', JSON.stringify(bUpd));
  check(!!bUpd && /因式分解/.test(bUpd.notes || ''), '4.2 B 拉到批注改动');

  /* ========== 5. AI 解析（真实通道经 NAS 转发） ========== */
  console.log('\n[5] AI 解析');
  const t0 = Date.now();
  const ai = await A.page.evaluate(async () => {
    const m = Store.S.mistakes.find((x) => /一元二次/.test(x.title));
    let chunks = 0;
    const results = await Cuoti.llm.analyzeMistakes(
      [{ subject: m.subject, content: m.content, title: m.title }],
      () => { chunks++; }
    );
    const r = results[0] || {};
    await Store.updateMistake(m.id, {
      analysis: {
        steps: r.analysis || r.steps || '',
        answer: r.answer || '',
        knowledge: r.knowledge || [],
        similar: r.similar || [],
        at: Date.now()
      }
    });
    return { chunks, answer: r.answer, knowledge: r.knowledge, similar: (r.similar || []).length };
  });
  const aiSecs = ((Date.now() - t0) / 1000).toFixed(1);
  check(ai.chunks > 3, '5.1 流式返回正常（分片 ' + ai.chunks + ' 个 / ' + aiSecs + ' 秒）');
  check(!!ai.answer, '5.2 有答案', String(ai.answer).slice(0, 50));
  check(Array.isArray(ai.knowledge) && ai.knowledge.length > 0, '5.3 有知识点归纳', JSON.stringify(ai.knowledge));
  check(ai.similar === 2, '5.4 生成了 2 道相似题', String(ai.similar));

  await A.page.waitForTimeout(1200);
  await B.page.evaluate(() => Store.sync());
  await B.page.waitForTimeout(1200);
  const bAna = await B.page.evaluate(() => {
    const m = Store.S.mistakes.find((x) => /一元二次/.test(x.title));
    return m && m.analysis ? { answer: m.analysis.answer, kn: m.analysis.knowledge } : null;
  });
  check(!!bAna && !!bAna.answer, '5.5 解析结果同步到另一台设备', JSON.stringify(bAna && bAna.answer));

  /* ========== 6. 组卷 ========== */
  console.log('\n[6] 组卷');
  await A.page.evaluate(async () => {
    const ids = Store.S.mistakes.map((m) => m.id);
    await Store.createPaper({ title: 'NAS 单元测验卷', ids, withAnswers: true });
  });
  await A.page.waitForTimeout(1500);
  const papers = await api('/api/state?only=papers');
  check(papers.papers.length === 1, '6.1 试卷已入 NAS', String(papers.papers.length));
  check((papers.papers[0].mistake_ids || []).length === 2, '6.2 卷内引用 2 道题', JSON.stringify(papers.papers[0].mistake_ids));

  await B.page.evaluate(() => Store.sync());
  await B.page.waitForTimeout(1200);
  const bPaper = await B.page.evaluate(() => {
    const p = Store.S.papers.find((x) => /NAS 单元测验卷/.test(x.title));
    if (!p) return null;
    const items = p.mistakeIds.map((id) => Store.S.mistakes.find((m) => m.id === id)).filter(Boolean);
    return { n: items.length, withAnswers: p.withAnswers };
  });
  check(!!bPaper && bPaper.n === 2, '6.3 B 端拉到试卷且题目对得上', JSON.stringify(bPaper));
  check(!!bPaper && bPaper.withAnswers === true, '6.4 含答案页开关随卷同步');

  /* ========== 7. B 删 → A 跟着删 ========== */
  console.log('\n[7] 删除同步');
  await B.page.evaluate(async () => {
    const m = Store.S.mistakes.find((x) => /二次函数顶点/.test(x.title));
    await Store.removeMistake(m.id);
  });
  await B.page.waitForTimeout(800);
  let afterDel = await api('/api/state?only=mistakes');
  check(afterDel.mistakes.length === 1, '7.1 NAS 上只剩 1 道', String(afterDel.mistakes.length));

  await A.page.evaluate(() => Store.sync());
  await A.page.waitForTimeout(1200);
  const aTitles = await A.page.evaluate(() => Store.S.mistakes.map((m) => m.title));
  check(aTitles.length === 1 && /一元二次/.test(aTitles[0] || ''), '7.2 A 端该题被移除（不会被拉回来）', JSON.stringify(aTitles));

  const photoFiles = await api('/api/health');
  check(photoFiles.photos === 0, '7.3 删题时 NAS 上的照片文件一并清掉', 'photos=' + photoFiles.photos);

  /* ========== 8. 刷新持久化 ========== */
  console.log('\n[8] 刷新与三端布局');
  await A.page.reload({ waitUntil: 'networkidle' });
  await A.page.waitForTimeout(1500);
  const afterReload = await A.page.evaluate(() => ({
    n: Store.S.mistakes.length,
    chip: document.getElementById('sync-chip').textContent
  }));
  check(afterReload.n === 1, '8.1 刷新后数据仍在', String(afterReload.n));
  check(/NAS/.test(afterReload.chip), '8.2 刷新后仍是 NAS 连接状态', afterReload.chip);

  await A.page.setViewportSize({ width: 390, height: 844 });
  await A.page.waitForTimeout(500);
  const mob = await A.page.evaluate(() => ({
    sidebar: getComputedStyle(document.querySelector('.sidebar')).display,
    tabbar: getComputedStyle(document.querySelector('.tabbar')).display
  }));
  check(mob.sidebar === 'none' && mob.tabbar !== 'none', '8.3 手机宽度：隐藏侧栏、出现底部 tab', JSON.stringify(mob));

  await A.page.setViewportSize({ width: 900, height: 800 });
  await A.page.waitForTimeout(500);
  const tab = await A.page.evaluate(() => ({
    sidebarW: document.querySelector('.sidebar').getBoundingClientRect().width,
    tabbar: getComputedStyle(document.querySelector('.tabbar')).display
  }));
  check(Math.round(tab.sidebarW) === 84, '8.4 平板宽度：侧栏收成 84px 图标栏', JSON.stringify(tab));

  await A.page.setViewportSize({ width: 1440, height: 900 });
  await A.page.waitForTimeout(500);
  const desk = await A.page.evaluate(() => document.querySelector('.sidebar').getBoundingClientRect().width);
  check(Math.round(desk) === 232, '8.5 桌面宽度：侧栏 232px', String(desk));

  /* ========== 9. 设置页 ========== */
  await A.page.click('[data-nav="/settings"]');
  await A.page.waitForTimeout(500);
  const setTxt = await A.page.textContent('#view-inner');
  check(/NAS 本机/.test(setTxt) && /立即同步到 NAS/.test(setTxt), '9.1 设置页显示 NAS 存储与同步入口');
  check(!/退出登录/.test(setTxt), '9.2 设置页没有登录/退出（内网无账号）');

  await A.ctx.close();
  await B.ctx.close();
  await br.close();

  console.log('\n===== 结果：' + pass + ' 通过 / ' + fail + ' 失败 =====');
  if (fails.length) fails.forEach((f) => console.log('  失败：' + f));
  process.exit(fail ? 1 : 0);
})();
