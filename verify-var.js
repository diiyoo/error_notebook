/* 组卷掺相似题 —— 端到端验证（真实后端 / 真实 AI 解析）
   验证：列表里勾题就能选变式（不用进弹窗）→ 弹窗与卡片共用同一份选择 →
        生成的卷里是变式题和它的答案 → 存进 NAS →
        第二台设备能看到同一份卷 → 删掉原题后变式仍在（快照不依赖原题）→ 老试卷兼容 */
const { chromium } = require('playwright');

const BASE = process.env.NAS_URL || 'http://127.0.0.1:8099/';
let pass = 0, fail = 0;
function ok(name, cond, extra) {
  if (cond) { pass++; console.log('  ✓ ' + name); }
  else { fail++; console.log('  ✗ ' + name + (extra ? '  [' + extra + ']' : '')); }
}
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function api(path, body) {
  const r = await fetch(BASE.replace(/\/$/, '') + path, body
    ? { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) }
    : undefined);
  return r.json();
}

(async () => {
  const br = await chromium.launch({ channel: 'msedge', headless: true });
  const errs = [];

  /* ============ 设备 A ============ */
  const ctxA = await br.newContext({ viewport: { width: 1440, height: 900 } });
  const A = await ctxA.newPage();
  A.on('pageerror', (e) => errs.push('A:' + String(e).slice(0, 160)));
  A.on('console', (m) => { if (m.type() === 'error') errs.push('A-console:' + m.text().slice(0, 160)); });
  await A.goto(BASE, { waitUntil: 'networkidle' });
  await A.waitForTimeout(1200);

  console.log('\n【1】建题并做一次真实 AI 解析，拿到变式');
  const m1 = await A.evaluate(() => Store.addMistake({
    subject: '数学',
    title: '求二次函数顶点',
    content: '已知二次函数 y = x² − 4x + 3，求它的顶点坐标和对称轴。'
  }));
  ok('错题已建', !!m1 && !!m1.id);

  await A.evaluate((id) => Store.selectIds([id]), m1.id);
  await A.click('[data-nav="/review"]');
  await A.waitForTimeout(500);
  await A.click('#run-btn');
  // 等解析写回（最多 90 秒）
  let analysis = null;
  for (let i = 0; i < 90; i++) {
    await sleep(1000);
    analysis = await A.evaluate((id) => {
      const m = Store.S.mistakes.find((x) => x.id === id);
      return m && m.analysis ? m.analysis : null;
    }, m1.id);
    if (analysis) break;
  }
  ok('AI 解析已写回', !!analysis);
  ok('解析含变式（similar）', !!(analysis && analysis.similar && analysis.similar.length),
     analysis && analysis.similar ? analysis.similar.length + ' 道' : '无');
  const varQ = analysis && analysis.similar && analysis.similar[0] ? analysis.similar[0].question : '';
  console.log('   变式1：' + String(varQ).slice(0, 60));

  console.log('\n【2】列表里勾题 → 卡片下方直接选「原题 / 变式」');
  await A.click('[data-nav="/books"]');
  await A.waitForTimeout(400);
  await A.evaluate((id) => Store.selectIds([id]), m1.id);
  await A.waitForTimeout(400);

  const row = await A.evaluate((id) => {
    const r = document.querySelector('[data-pick-row="' + id + '"]');
    if (!r) return { exists: false };
    return {
      exists: true,
      hidden: r.hidden,
      chips: Array.from(r.querySelectorAll('.pick-chip')).map((c) => ({
        label: c.textContent.trim(), on: c.classList.contains('on')
      })),
      bar: (document.querySelector('.action-bar .sel-count') || {}).textContent || '',
      tag: (document.querySelector('.m-var-tag') || {}).textContent || ''
    };
  }, m1.id);
  ok('勾题后卡片下方出现选择行', row.exists && !row.hidden, JSON.stringify(row).slice(0, 80));
  ok('有原题 + 变式选项', row.chips.length >= 2, JSON.stringify(row.chips.map((c) => c.label)));
  ok('默认选中原题', !!(row.chips[0] && row.chips[0].on && row.chips[0].label === '原题'));
  ok('卡片上有「N 道变式」标识', /道变式/.test(row.tag), row.tag);

  /* 直接在列表卡片上点「变式①」 */
  await A.click('[data-pick-row="' + m1.id + '"] .pick-chip[data-pick-k="0"]');
  await A.waitForTimeout(300);
  const inList = await A.evaluate((id) => ({
    on: Array.from(document.querySelectorAll('[data-pick-row="' + id + '"] .pick-chip.on')).map((c) => c.textContent.trim()),
    bar: (document.querySelector('.action-bar .sel-count') || {}).textContent || ''
  }), m1.id);
  ok('列表里能选中变式①', inList.on.indexOf('变式①') >= 0, JSON.stringify(inList.on));
  ok('操作条显示共 2 题', /共\s*2\s*题/.test(inList.bar.replace(/\s+/g, ' ')), inList.bar);

  console.log('\n【3】组卷弹窗与列表是同一份选择');
  await A.click('#sel-paper');
  await A.waitForTimeout(500);
  const dlg = await A.evaluate(() => ({
    rows: document.querySelectorAll('.pick-row').length,
    chips: Array.from(document.querySelectorAll('.pick-chip')).map((c) => ({
      label: c.textContent.trim(), on: c.classList.contains('on')
    })),
    count: (document.querySelector('#pp-count') || {}).textContent || '',
    hasAllVar: !!document.querySelector('#pp-all-var'),
    prev: (document.querySelector('.pick-prev') || {}).textContent || ''
  }));
  ok('弹窗列出 1 行', dlg.rows === 1, String(dlg.rows));
  ok('弹窗沿用列表的选择（变式① 也是选中）',
     dlg.chips.filter((c) => c.on).map((c) => c.label).indexOf('变式①') >= 0,
     JSON.stringify(dlg.chips.filter((c) => c.on).map((c) => c.label)));
  ok('弹窗计数 2 道', /2 道/.test(dlg.count), dlg.count);
  ok('有「全部换变式」', dlg.hasAllVar);
  ok('显示变式题干预览', dlg.prev.trim().length > 4, dlg.prev.slice(0, 40));

  /* 弹窗里「恢复原题」→ 列表也应同步 */
  await A.click('#pp-all-orig');
  await A.waitForTimeout(250);
  const reset = await A.evaluate(() => (document.querySelector('#pp-count') || {}).textContent || '');
  ok('恢复原题后剩 1 道', /1 道/.test(reset), reset);

  await A.click('.pick-chip[data-k="0"]');
  await A.waitForTimeout(250);
  const again = await A.evaluate(() => (document.querySelector('#pp-count') || {}).textContent || '');
  ok('再选变式① 回到 2 道', /2 道/.test(again), again);

  /* 关掉弹窗（取消），列表卡片上的选择要跟着变 */
  await A.click('[data-act="0"]');
  await A.waitForTimeout(400);
  const synced = await A.evaluate((id) => ({
    on: Array.from(document.querySelectorAll('[data-pick-row="' + id + '"] .pick-chip.on')).map((c) => c.textContent.trim())
  }), m1.id);
  ok('弹窗改动同步回列表卡片', synced.on.indexOf('变式①') >= 0, JSON.stringify(synced.on));

  /* 重开弹窗，选择还在 */
  await A.click('#sel-paper');
  await A.waitForTimeout(400);
  const dlg2 = await A.evaluate(() => (document.querySelector('#pp-count') || {}).textContent || '');
  ok('重开弹窗选择保留', /2 道/.test(dlg2), dlg2);

  console.log('\n【4】生成试卷 → 卷内是变式题');
  await A.fill('#pp-title', '变式专项练习');
  await A.click('[data-act="1"]');
  await A.waitForTimeout(1500);

  const preview = await A.evaluate(() => {
    const qs = Array.from(document.querySelectorAll('.ps-q'));
    return {
      n: qs.length,
      vars: document.querySelectorAll('.ps-var').length,
      texts: qs.map((q) => ({
        head: (q.querySelector('.ps-q-head') || {}).textContent || '',
        body: (q.querySelector('.ps-q-text') || {}).textContent || '',
        ans: (q.querySelector('.ps-answer') || {}).textContent || ''
      }))
    };
  });
  ok('卷内 2 道题', preview.n === 2, String(preview.n));
  ok('其中 1 道标为变式', preview.vars === 1, String(preview.vars));
  ok('变式题题干正确', preview.texts[1] && preview.texts[1].body.trim().slice(0, 20) === String(varQ).trim().slice(0, 20),
     preview.texts[1] ? preview.texts[1].body.slice(0, 40) : '空');

  console.log('\n【5】NAS 落库结构');
  const state = await api('/api/state?only=papers');
  const paper = (state.papers || [])[0] || {};
  const items = paper.items || [];
  ok('NAS 存了 items', items.length === 2, JSON.stringify(items.map((x) => x.type)));
  ok('有 1 条 similar 快照', items.filter((x) => x.type === 'similar').length === 1);
  const snap = items.filter((x) => x.type === 'similar')[0] || {};
  ok('快照含题干', !!snap.question && snap.question.length > 6);
  ok('快照含答案', !!snap.answer);
  ok('快照指向原题', !!snap.fromId);
  ok('mistake_ids 只含原题', (paper.mistake_ids || []).length === 1);

  /* 打开答案页 */
  await A.click('#toggle-ans');
  await A.waitForTimeout(900);
  const withAns = await A.evaluate(() => Array.from(document.querySelectorAll('.ps-answer')).map((x) => x.textContent.trim()));
  ok('答案页能显示变式答案', withAns.length === 2 && withAns[1].length > 3, JSON.stringify(withAns).slice(0, 90));

  console.log('\n【6】第二台设备能看到同一份卷，且变式不丢');
  const ctxB = await br.newContext({ viewport: { width: 390, height: 844 }, isMobile: true, hasTouch: true });
  const B = await ctxB.newPage();
  B.on('pageerror', (e) => errs.push('B:' + String(e).slice(0, 160)));
  await B.goto(BASE, { waitUntil: 'networkidle' });
  await B.waitForTimeout(2000);
  await B.evaluate(() => Store.sync());
  await B.waitForTimeout(1500);

  const bState = await B.evaluate(() => ({
    papers: Store.S.papers.length,
    title: Store.S.papers[0] ? Store.S.papers[0].title : '',
    items: Store.S.papers[0] ? Store.normItems(Store.S.papers[0]) : [],
    mistakes: Store.S.mistakes.length
  }));
  ok('B 拉到试卷', bState.papers === 1, String(bState.papers));
  ok('B 看到标题一致', bState.title === '变式专项练习', bState.title);
  ok('B 的 items 含变式快照', JSON.stringify(bState.items).indexOf('"similar"') >= 0);
  const bVar = bState.items.filter((x) => x.type === 'similar')[0] || {};
  ok('B 的变式快照题干一致', bVar.question === snap.question);
  ok('B 上原题已同步', bState.mistakes === 1, String(bState.mistakes));

  await B.click('.tabbar [data-nav="/papers"]');
  await B.waitForTimeout(500);
  await B.click('[data-paper]');
  await B.waitForTimeout(700);
  const bPreview = await B.evaluate(() => ({
    n: document.querySelectorAll('.ps-q').length,
    vars: document.querySelectorAll('.ps-var').length
  }));
  ok('B 上打开试卷仍 2 道、1 道变式', bPreview.n === 2 && bPreview.vars === 1, JSON.stringify(bPreview));

  console.log('\n【7】删掉原题，试卷里的变式仍在（快照特性）');
  await A.evaluate((id) => Store.removeMistake(id), m1.id);
  await A.waitForTimeout(1500);
  await A.evaluate(() => Store.sync());
  await A.waitForTimeout(1200);
  await B.evaluate(() => Store.sync());
  await B.waitForTimeout(1500);

  const afterDel = await B.evaluate(() => {
    const p = Store.S.papers[0];
    return {
      mistakes: Store.S.mistakes.length,
      items: p ? Store.normItems(p) : [],
      dropped: p && p.items ? p.items.length : 0
    };
  });
  ok('B 上原题已删除', afterDel.mistakes === 0, String(afterDel.mistakes));
  ok('试卷条目没被清空', afterDel.dropped === 2, String(afterDel.dropped));

  await B.evaluate(() => window.App.refreshCurrent());
  await B.waitForTimeout(600);
  const stillThere = await B.evaluate(() => ({
    n: document.querySelectorAll('.ps-q').length,
    vars: document.querySelectorAll('.ps-var').length,
    body: (document.querySelectorAll('.ps-q-text')[0] || {}).textContent || ''
  }));
  ok('原题删除后变式仍可打印', stillThere.vars === 1, JSON.stringify(stillThere));
  ok('变式题干还在', stillThere.body.trim().length > 6, stillThere.body.slice(0, 40));

  console.log('\n【8】老试卷（只有 mistake_ids，没有 items）兼容');
  const legacyM = await api('/api/mistakes', {
    row: { subject: '物理', title: '老卷里的题', content: 'F = ma', updated_at: new Date().toISOString() }
  });
  const legacyId = legacyM.data[0].id;
  const legacyP = await api('/api/papers', {
    row: { title: '老格式试卷', mistake_ids: [legacyId], config: { withAnswers: false } }
  });
  ok('老格式试卷已写入', !!legacyP.data);

  await A.evaluate(() => Store.sync());
  await A.waitForTimeout(1800);
  const legacyRead = await A.evaluate(() => {
    const p = Store.S.papers.find((x) => x.title === '老格式试卷');
    return p ? { items: Store.normItems(p), mistakeIds: p.mistakeIds } : null;
  });
  ok('老试卷读出时补出 items', !!legacyRead && legacyRead.items.length === 1,
     JSON.stringify(legacyRead && legacyRead.items));
  ok('老试卷仍按原题渲染', !!legacyRead && legacyRead.items[0].type === 'mistake');

  console.log('\n【9】页面无异常');
  ok('无 JS 报错', errs.length === 0, errs.slice(0, 2).join(' | '));

  await br.close();
  console.log('\n===== 结果：' + pass + ' 通过 / ' + fail + ' 失败 =====');
  process.exit(fail ? 1 : 0);
})();
