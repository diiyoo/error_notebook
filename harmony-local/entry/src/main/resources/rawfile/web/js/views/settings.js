/* ========== 设置 / 我的 ========== */
(function () {
  const V = window.Views = window.Views || {};

  function tier() {
    const w = window.innerWidth;
    if (w < 768) return { name: '手机布局', note: '单列 + 底部导航', w };
    if (w < 1200) return { name: '平板布局', note: '图标侧栏 + 双栏', w };
    return { name: '桌面布局', note: '完整侧栏 + 多栏', w };
  }

  V.settings = {
    title: '我的',
    render() {
      const S = Store.S;
      const st = Store.stats();
      const t = tier();
      const h = window.__health;

      return '<div class="page">' +
        '<div class="home-grid" style="margin-top:0">' +

          '<div class="home-col">' +
            /* 存储位置 */
            '<section class="card card-pad">' +
              '<div style="display:flex;align-items:center;gap:13px">' +
                '<div class="sb-avatar" style="width:46px;height:46px;font-size:16px">N</div>' +
                '<div style="flex:1;min-width:0">' +
                  '<div style="font-size:15px;font-weight:650">本机</div>' +
                  '<div class="tiny muted" style="margin-top:2px">数据只存在这台手机上，不经过任何服务器</div>' +
                '</div>' +
                '<span class="tag primary">本机</span>' +
              '</div>' +
            '</section>' +

            /* 数据 */
            '<section class="card">' +
              '<div class="set-row" style="border-bottom:1px solid var(--line-soft)">' +
                '<span class="set-ico">' + icon('chart', 16) + '</span>' +
                '<span class="set-main"><span class="set-t">数据概览</span>' +
                '<span class="set-s">' + st.total + ' 道错题 · ' + st.analyzed + ' 道已解析 · ' + S.papers.length + ' 份试卷</span></span>' +
              '</div>' +
              '<button class="set-row" id="ai-config" type="button">' +
                '<span class="set-ico">' + icon('sparkles', 16) + '</span>' +
                '<span class="set-main"><span class="set-t">AI 接口设置</span>' +
                '<span class="set-s">' + (window.Cuoti.llm.ready()
                  ? '已配置 · ' + UI.esc(window.Cuoti.llm.getConfig().chatModel || '')
                  : '未配置（AI 解析 / 识题不可用）') + '</span></span>' +
                '<span class="set-go">' + icon('right', 15) + '</span>' +
              '</button>' +
              '<button class="set-row" id="nas-info" type="button">' +
                '<span class="set-ico">' + icon('home', 16) + '</span>' +
                '<span class="set-main"><span class="set-t">本机存储</span>' +
                '<span class="set-s">本机 IndexedDB 数据库</span></span>' +
                '<span class="set-go">' + icon('right', 15) + '</span>' +
              '</button>' +
              '<button class="set-row" id="export" type="button">' +
                '<span class="set-ico">' + icon('download', 16) + '</span>' +
                '<span class="set-main"><span class="set-t">导出数据</span>' +
                '<span class="set-s">下载 JSON 备份（含题目与解析，不含照片原图）</span></span>' +
                '<span class="set-go">' + icon('right', 15) + '</span>' +
              '</button>' +
              '<button class="set-row" id="wipe" type="button">' +
                '<span class="set-ico" style="background:var(--danger-soft);color:var(--danger)">' + icon('trash', 16) + '</span>' +
                '<span class="set-main"><span class="set-t" style="color:var(--danger)">清空全部数据</span>' +
                '<span class="set-s">删掉本机所有错题、试卷和照片，不能恢复</span></span>' +
                '<span class="set-go">' + icon('right', 15) + '</span>' +
              '</button>' +
            '</section>' +

            /* 存储 */
            '<section class="card card-pad">' +
              '<div class="sec-head"><div class="sec-title">数据存在哪</div>' +
                '<span class="tag ' + (DB.degraded ? 'warn' : 'primary') + '">' + (DB.degraded ? '内存态' : '本机缓存') + '</span></div>' +
              '<div class="small" style="color:var(--text-2);line-height:1.9">' +
                (DB.degraded
                  ? '当前环境不允许本地数据库，界面能看但不能保存数据。请检查应用存储权限后重试。'
                  : '题目、解析、试卷、照片全部存在这台手机的本机数据库（IndexedDB）里，' +
                    '不经过任何服务器，断网也能翻。<br>' +
                    '<span class="tiny muted">换设备不会自动同步；可以用上面的「导出数据」备份。</span>') +
              '</div>' +
            '</section>' +
          '</div>' +

          '<div class="home-col">' +
            /* 当前布局 */
            '<section class="card card-pad">' +
              '<div class="sec-head"><div class="sec-title">当前布局</div><span class="tag primary" id="tier-tag">' + t.name + '</span></div>' +
              '<div class="small" style="color:var(--text-2);line-height:1.9">' +
                '窗口宽度 <b id="tier-w">' + t.w + '</b> px · ' + t.note + '<br>' +
                '<span class="tiny muted">拖动浏览器窗口改变宽度，界面会实时切换，不是靠按钮切的。</span>' +
              '</div>' +
              '<div style="display:grid;grid-template-columns:repeat(3,1fr);gap:6px;margin-top:12px">' +
                tierBox('手机', '<768px', t.w < 768) +
                tierBox('平板', '768–1199', t.w >= 768 && t.w < 1200) +
                tierBox('桌面', '≥1200', t.w >= 1200) +
              '</div>' +
            '</section>' +

            /* 程序自检：
               升级 NAS 时最常见的事故是"只覆盖了部分文件"，界面看着是新的、
               点下去没反应。这里把服务端的文件体检结果摆出来，一眼能看出该补哪份。 */
            '<section class="card card-pad">' +
              '<div class="sec-head"><div class="sec-title">程序自检</div>' + auditTag(h) + '</div>' +
              '<div id="audit-body">' + auditBody(h) + '</div>' +
              '<button class="btn btn-soft btn-sm" id="recheck" type="button" style="margin-top:11px">' +
                icon('refresh', 14) + ' 重新检测</button>' +
            '</section>' +

            /* 打印 */
            '<section class="card card-pad">' +
              '<div class="sec-head"><div class="sec-title">打印小贴士</div></div>' +
              '<div class="small" style="color:var(--text-2);line-height:1.9">' +
                '· 打印时只输出试卷，导航和按钮会自动隐藏<br>' +
                '· 纸张选 A4，页边距用「默认」<br>' +
                '· 想存电子版，在打印对话框里把目标改成「另存为 PDF」' +
              '</div>' +
            '</section>' +

            /* 关于 */
            '<section class="card about-card">' +
              '<div class="about-mark">' +
                '<svg width="26" height="26" viewBox="0 0 18 18" fill="none"><path d="M9 1L10.8 7.2L17 9L10.8 10.8L9 17L7.2 10.8L1 9L7.2 7.2L9 1Z" fill="#fff"/></svg>' +
              '</div>' +
              '<div class="about-name">错题训练</div>' +
              '<div class="about-desc">拍题收集 · AI 分步解析 · 自动归类<br>一键组卷 · A4 打印</div>' +
              '<div class="tiny muted" style="margin-top:10px">v2.1 · 本机版 · 构建 ' +
                UI.esc((h && h.build) || '—') + ' · 三端自适应</div>' +
            '</section>' +
          '</div>' +

        '</div>' +
      '</div>';
    },

    mount(root) {
      const info = root.querySelector('#nas-info');
      if (info) info.onclick = () => window.App.openNasInfo();
      const aiCfg = root.querySelector('#ai-config');
      if (aiCfg) aiCfg.onclick = () => window.App.openAiConfig();

      const re = root.querySelector('#recheck');
      if (re) re.onclick = async () => {
        re.disabled = true;
        re.textContent = '检测中…';
        const h = await window.App.checkFiles();
        window.App.refreshCurrent();
        UI.toast(h && h.web_ok === false ? '查出 ' + (h.web_problems || []).length + ' 处文件不是新版' : '检测通过');
      };

      const sync = root.querySelector('#do-sync');
      if (sync) sync.onclick = () => Store.sync();

      const exp = root.querySelector('#export');
      if (exp) exp.onclick = () => {
        const data = {
          exportedAt: new Date().toISOString(),
          mistakes: Store.S.mistakes.map((m) => ({
            id: m.id, subject: m.subject, title: m.title, content: m.content,
            source: m.source, status: m.status, notes: m.notes,
            analysis: m.analysis, createdAt: m.createdAt, updatedAt: m.updatedAt,
            hasPhoto: !!m.photoId
          })),
          papers: Store.S.papers
        };
        const blob = new Blob([JSON.stringify(data, null, 2)], { type: 'application/json' });
        const a = document.createElement('a');
        a.href = URL.createObjectURL(blob);
        a.download = '错题训练-备份-' + new Date().toISOString().slice(0, 10) + '.json';
        a.click();
        setTimeout(() => URL.revokeObjectURL(a.href), 3000);
        UI.toast('备份已下载');
      };

      const wipe = root.querySelector('#wipe');
      if (wipe) wipe.onclick = async () => {
        const ok = await UI.confirmDlg({
          title: '清空本机缓存？',
          desc: '这台手机上的 ' + Store.S.mistakes.length + ' 道错题和 ' + Store.S.papers.length +
            ' 份试卷会被清掉，照片也一起删，不能恢复。',
          okText: '清空缓存', danger: true
        });
        if (!ok) return;
        await DB.clearAll();
        Store.S.mistakes = [];
        Store.S.papers = [];
        Store.S.currentId = null;
        Store.S.selection.clear();
        Store.emit();
        UI.toast('本机缓存已清空');
      };
    },

    onData() { window.App.refreshCurrent(); }
  };

  function auditTag(h) {
    if (!h) return '<span class="tag" id="audit-tag">未检测</span>';
    if (h.web_ok === false) return '<span class="tag danger" id="audit-tag">' + (h.web_problems || []).length + ' 处待修</span>';
    return '<span class="tag ok" id="audit-tag">通过</span>';
  }

  function auditBody(h) {
    if (!h) {
      return '<div class="small" style="color:var(--text-2);line-height:1.9">' +
        '还没连上后端，点下面「重新检测」。</div>';
    }
    const list = h.web_problems || [];
    const bad = h.web_ok === false;
    return '<div class="small" style="color:var(--text-2);line-height:1.9">' +
      '<div>构建 <b>' + UI.esc(h.build || '—') + '</b></div>' +
      '<div style="margin-top:2px">数据目录 <span class="tiny muted">' + UI.esc(h.data_dir || '—') + '</span></div>' +
      '<div style="margin-top:6px">前端文件：' +
        (bad ? '<b style="color:var(--danger)">' + list.length + ' 处不是新版</b>' : (h.local ? '本机 · 已加载' : '与后端同一批')) + '</div>' +
      (bad
        ? '<div style="margin-top:7px;color:var(--danger);line-height:1.85">' +
            list.map((x) => '· ' + UI.esc(x)).join('<br>') +
            '<div class="tiny" style="margin-top:7px;color:var(--text-3)">修法：把整个 web 目录覆盖到 NAS 上，刷新页面。' +
            '只覆盖一两个文件会出现「按钮点了没反应」。</div></div>'
        : '') +
      '</div>';
  }

  function tierBox(name, range, on) {
    return '<div style="text-align:center;padding:8px 4px;border-radius:9px;border:1px solid ' +
      (on ? 'var(--primary-border)' : 'var(--line)') + ';background:' + (on ? 'var(--primary-soft)' : 'var(--card-sub)') + '">' +
      '<div style="font-size:11.5px;font-weight:' + (on ? '700' : '500') + ';color:' + (on ? 'var(--primary)' : 'var(--text-3)') + '">' + name + '</div>' +
      '<div style="font-size:10px;color:var(--text-4);margin-top:1px">' + range + '</div></div>';
  }
})();
