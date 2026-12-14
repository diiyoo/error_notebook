/* =====================================================================
   应用引导：导航渲染 / 路由分发 / 登录 / 全局事件
   ===================================================================== */
(function () {
  const C = window.Cuoti;
  const $ = (s) => document.querySelector(s);

  const NAV = [
    { path: '/', key: 'home', label: '首页', short: '首页', icon: 'home' },
    { path: '/capture', key: 'capture', label: '拍题', short: '拍题', icon: 'camera' },
    { path: '/books', key: 'books', label: '错题本', short: '错题', icon: 'book' },
    { path: '/review', key: 'review', label: 'AI 解析', short: '解析', icon: 'sparkles' },
    { path: '/papers', key: 'papers', label: '试卷', short: '试卷', icon: 'papers' },
    { path: '/settings', key: 'settings', label: '我的', short: '我的', icon: 'settings' }
  ];
  const TABS = ['home', 'books', 'capture', 'papers', 'settings'];

  let lastTier = tierOf(window.innerWidth);

  function tierOf(w) {
    return w < 768 ? 'mobile' : (w < 1200 ? 'tablet' : 'desktop');
  }

  /* ---------- 手机端拍题：直接进相机 ----------
     浏览器只允许在用户手势的同步栈里调起文件选择，所以点按钮时先 click()
     再切路由。拍到的文件暂存在 CaptureInbox，由拍题页 take() 取走。 */
  const camInput = document.getElementById('cam-input');

  function isHandset() {
    return window.matchMedia('(max-width: 767.98px)').matches;
  }

  function triggerCamera() {
    if (!camInput) return;
    try {
      camInput.value = '';
      camInput.click();
    } catch (e) { /* 浏览器拦截时静默，仍会进入拍题页 */ }
  }

  function goCapture() {
    if (isHandset()) triggerCamera();
    /* 已经在拍题页就不再重绘，否则用户填了一半的内容会被清掉 */
    if (Router.current.name === 'capture') return;
    Router.go('/capture');
  }

  if (camInput) {
    camInput.onchange = (e) => {
      const f = e.target.files && e.target.files[0];
      camInput.value = '';
      if (!f) return;
      const inbox = window.CaptureInbox;
      /* 人已经在拍题页：直接交给当前视图，不重绘、不丢已填内容 */
      if (Router.current.name === 'capture' && inbox && inbox.sink) {
        try { inbox.sink(f); return; } catch (err) { /* 落到下面走路由 */ }
      }
      inbox.file = f;
      Router.go('/capture');
    };
  }

  /* ---------- 导航 ---------- */
  function renderNav() {
    const cur = Router.current.name;
    const activeKey = cur === 'paper' ? 'papers' : cur;

    $('#sb-nav').innerHTML = NAV.map((n) =>
      '<button class="sb-item' + (n.key === activeKey ? ' on' : '') + '" data-short="' + n.short + '" data-nav="' + n.path + '" type="button" title="' + n.label + '">' +
        '<span class="sb-ico">' + icon(n.icon, 19) + '</span>' +
        '<span class="sb-label">' + n.label + '</span>' +
      '</button>').join('');

    const tabs = TABS.map((k) => {
      const n = NAV.find((x) => x.key === k);
      return '<button class="tb-item' + (k === 'capture' ? ' tb-capture' : '') + (k === activeKey ? ' on' : '') + '" data-nav="' + n.path + '" type="button">' +
        '<span class="tb-ico">' + icon(n.icon, k === 'capture' ? 24 : 22) + '</span>' +
        '<span class="tb-txt">' + n.label + '</span>' +
      '</button>';
    }).join('');
    $('#tabbar').innerHTML = tabs;

    document.querySelectorAll('[data-nav]').forEach((b) => {
      b.onclick = () => {
        /* 手机端点「拍题」直接起相机，不再先落在录字表单上 */
        if (b.dataset.nav === '/capture') goCapture();
        else Router.go(b.dataset.nav);
      };
    });
  }

  /* ---------- 路由渲染 ---------- */
  function viewFor(name) {
    if (name === 'home') return Views.home;
    if (name === 'capture') return Views.capture;
    if (name === 'books') return Views.books;
    if (name === 'review') return Views.review;
    if (name === 'papers') return Router.current.id ? Views.paper : Views.papers;
    if (name === 'settings') return Views.settings;
    return Views.home;
  }

  function titleFor(name, id) {
    if (name === 'home') return '首页';
    if (name === 'capture') return '拍题';
    if (name === 'books') return id ? '错题详情' : '错题本';
    if (name === 'review') return 'AI 解析';
    if (name === 'papers') return id ? '试卷预览' : '试卷';
    if (name === 'settings') return '我的';
    return '错题训练';
  }

  function render() {
    const { name, id } = Router.current;

    /* 进入 /books/:id 时同步当前选中；手机上回到 /books 则回到列表 */
    if (name === 'books') {
      if (id) { if (Store.S.currentId !== id) Store.S.currentId = id; }
      else if (Router.isNarrow()) Store.S.currentId = null;
    }

    const V = viewFor(name);
    const viewEl = $('#view');
    const inner = $('#view-inner');

    $('#tb-title').textContent = titleFor(name, id);

    const isSplit = name === 'books';
    viewEl.classList.toggle('view-split', isSplit);

    let html = '';
    try {
      html = V.render(id);
    } catch (e) {
      console.error(e);
      html = '<div class="card"><div class="empty"><div class="empty-title">页面渲染出错</div>' +
        '<div class="empty-desc">' + UI.esc(e.message) + '</div></div></div>';
    }
    inner.innerHTML = html;

    if (V.mount) {
      try { V.mount(inner, id); } catch (e) { console.error('mount', e); }
    }
    renderNav();
    updateChrome();
  }

  function refreshCurrent() {
    const scroller = document.querySelector('.list-pane') || document.querySelector('#view');
    const top = scroller ? scroller.scrollTop : 0;
    render();
    const s2 = document.querySelector('.list-pane') || document.querySelector('#view');
    if (s2 && top) s2.scrollTop = top;
  }

  /* ---------- 顶栏账号状态 ---------- */
  function updateChrome() {
    const connected = !!Store.S.user;
    const chip = $('#sync-chip');
    const btn = $('#auth-btn');

    if (C.localOnly) {
      /* 本机版：界面不动，只把「存哪」的文案从 NAS 换成这台手机 */
      chip.textContent = '本机存储';
      chip.style.color = 'var(--primary)';
      chip.style.background = 'var(--primary-soft)';
      btn.textContent = '本机';
      btn.classList.add('signed');
      btn.onclick = () => Router.go('/settings');
      $('#sb-user-name').textContent = '本机';
      $('#sb-user-sub').textContent = '数据存在这台手机上';
      $('#sb-avatar').textContent = '本';
      $('#sb-user').onclick = () => Router.go('/settings');
      return;
    }

    chip.textContent = Store.S.syncing ? '同步中…' : (connected ? 'NAS 已连接' : 'NAS 未连接');
    chip.style.color = connected ? 'var(--primary)' : 'var(--danger)';
    chip.style.background = connected ? 'var(--primary-soft)' : 'var(--danger-soft)';

    btn.textContent = 'NAS';
    btn.classList.add('signed');
    btn.onclick = () => Router.go('/settings');

    $('#sb-user-name').textContent = 'NAS 本机';
    $('#sb-user-sub').textContent = Store.S.syncing
      ? '正在同步…'
      : (Store.S.lastSync ? '上次同步 ' + UI.fmtRel(Store.S.lastSync) : '数据存在 NAS 上');
    $('#sb-avatar').textContent = 'N';
    $('#sb-user').onclick = () => Router.go('/settings');
  }

  /* ---------- NAS 连接信息 ----------
     内网单机部署没有「登录」这一步：手机和电脑打开同一个地址，看到的就是同一份
     SQLite 里的数据。这里只说清楚数据落在哪、通不通。 */
  async function openNasInfo() {
    if (C.localOnly) { openLocalInfo(); return; }
    let info = null;
    try { info = await C.db.health(); } catch (e) { /* 下面按失败展示 */ }
    const h = (info && info.data) || null;
    const ok = !!(h && h.ok);

    UI.openDlg({
      title: 'NAS 存储',
      sub: ok ? '数据直接存在你家的 NAS 上，不经过任何云端账号。' : '连不上 NAS 后端，请确认容器在运行。',
      body:
        '<div class="card card-pad" style="box-shadow:none;margin-bottom:12px">' +
          '<div class="set-row" style="padding:6px 0;border-bottom:1px solid var(--line-soft)">' +
            '<span class="set-main"><span class="set-t">访问地址</span>' +
            '<span class="set-s">' + UI.esc(location.origin) + '</span></span>' +
          '</div>' +
          '<div class="set-row" style="padding:6px 0;border-bottom:1px solid var(--line-soft)">' +
            '<span class="set-main"><span class="set-t">数据目录</span>' +
            '<span class="set-s">' + UI.esc(ok ? h.data_dir : '未知') + '</span></span>' +
          '</div>' +
          '<div class="set-row" style="padding:6px 0">' +
            '<span class="set-main"><span class="set-t">状态</span>' +
            '<span class="set-s">' + (ok
              ? '数据库正常 · 照片 ' + h.photos + ' 张'
              : '后端无响应') + '</span></span>' +
            '<span class="tag ' + (ok ? 'primary' : 'warn') + '">' + (ok ? '已连接' : '异常') + '</span>' +
          '</div>' +
        '</div>' +
        '<div class="tiny muted" style="line-height:1.8">' +
          '手机和电脑在同一个 Wi-Fi 下打开上面这个地址，就是同一份数据。' +
          'AI 解析和图片识题由 NAS 转发到平台通道，浏览器不直接连外网。' +
        '</div>',
      actions: [
        { label: '立即同步', kind: 'btn-primary', onClick: () => Store.sync() }
      ]
    });
  }

  /* ---------- 本机存储信息（本机版） ---------- */
  function openLocalInfo() {
    const st = Store.stats();
    let photos = 0;
    Store.S.mistakes.forEach((m) => { if (m.photoId) photos++; });
    UI.openDlg({
      title: '本机存储',
      sub: '数据只存在这台手机上：错题、试卷、照片都在本机数据库里，不经过任何服务器。',
      body:
        '<div class="card card-pad" style="box-shadow:none;margin-bottom:12px">' +
          '<div class="set-row" style="padding:6px 0;border-bottom:1px solid var(--line-soft)">' +
            '<span class="set-main"><span class="set-t">存储位置</span>' +
            '<span class="set-s">本机 IndexedDB 数据库</span></span>' +
          '</div>' +
          '<div class="set-row" style="padding:6px 0">' +
            '<span class="set-main"><span class="set-t">数据量</span>' +
            '<span class="set-s">' + st.total + ' 道错题 · ' + Store.S.papers.length + ' 份试卷 · ' + photos + ' 张照片</span></span>' +
            '<span class="tag primary">本机</span>' +
          '</div>' +
        '</div>' +
        '<div class="tiny muted" style="line-height:1.8">' +
          '卸载应用或清空数据会一起删除；想留档可以到上面「导出数据」。' +
        '</div>',
      actions: [{ label: '知道了', kind: 'btn-primary' }]
    });
  }

  /* ---------- AI 接口设置（本机版） ---------- */
  function openAiConfig() {
    const c = (C.llm.getConfig && C.llm.getConfig()) || {};
    function field(label, id, value, placeholder, type) {
      return '<div class="field"><label class="field-label">' + label + '</label>' +
        '<input class="input" id="' + id + '" type="' + (type || 'text') + '" value="' + UI.esc(value || '') +
        '" placeholder="' + placeholder + '"></div>';
    }
    UI.openDlg({
      title: 'AI 接口设置',
      sub: '本机版不经过服务器：填你自己的 OpenAI 兼容接口，请求直接从这个应用发出。',
      body:
        field('接口地址（base，到 /v1 即可）', 'ai-base', c.baseUrl, 'https://api.deepseek.com/v1', 'text') +
        field('API Key', 'ai-key', c.apiKey, 'sk-…', 'password') +
        field('文本模型（AI 解析用）', 'ai-chat', c.chatModel, 'deepseek-chat', 'text') +
        field('视觉模型（识题用，可空）', 'ai-vision', c.visionModel, '例如 qwen-vl-max', 'text') +
        '<div class="tiny muted" style="line-height:1.8">不填也能用：错题本、组卷、打印照旧，只是 AI 解析 / 识题不可用。</div>',
      actions: [
        { label: '取消', kind: 'btn-ghost' },
        {
          label: '保存', kind: 'btn-primary',
          onClick: (ctx) => {
            const el = ctx.el;
            C.llm.setConfig({
              baseUrl: el.querySelector('#ai-base').value.trim(),
              apiKey: el.querySelector('#ai-key').value.trim(),
              chatModel: el.querySelector('#ai-chat').value.trim(),
              visionModel: el.querySelector('#ai-vision').value.trim()
            });
            UI.toast('AI 接口已保存');
            window.App.refreshCurrent();
          }
        }
      ]
    });
  }

  /* ---------- 启动 ---------- */

  /* 文件版本自检
     升级 NAS 时常常只覆盖了部分 web/ 文件（典型：换了 books.js 忘了 store.js），
     界面看着是新版、点下去却毫无反应，还不报错。服务端会核对每个关键文件里的
     特征串，这里把结果直接摆到页面顶上，别让人对着屏幕猜。 */
  const WARN_ICO = '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" ' +
    'stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" style="flex:none;margin-top:1px">' +
    '<path d="M12 3.2 21.5 20H2.5L12 3.2Z"/><path d="M12 9.5v4.7"/><circle cx="12" cy="17.4" r="0.9" fill="currentColor" stroke="none"/></svg>';

  async function checkFiles() {
    let h = null;
    try {
      const r = await C.db.health();
      h = r && r.data;
    } catch (e) { return null; }
    window.__health = h || null;
    const bar = $('#ver-banner');
    if (!h || h.web_ok !== false) { if (bar) bar.hidden = true; return h; }
    const list = h.web_problems || ['前端文件不是最新版'];
    const short = list.slice(0, 2).join('；') + (list.length > 2 ? ' 等 ' + list.length + ' 处' : '');
    if (bar) {
      bar.innerHTML = WARN_ICO +
        '<span style="flex:1;min-width:0">这几处前端文件不是新的，相关按钮会点了没反应：' +
        UI.esc(short) + '</span>' +
        '<button class="btn btn-sm btn-ghost" id="ver-how" type="button">怎么修</button>';
      bar.hidden = false;
      const how = $('#ver-how');
      if (how) how.onclick = () => UI.openDlg({
        title: '前端文件没更新完整',
        sub: '服务端版本 ' + (h.build || '未知') + '，页面还是拼的新旧混装',
        body: '<div class="small" style="line-height:1.9;color:var(--text-2)">' +
          '多半是升级时只覆盖了几个文件。' +
          '<br><br><b>一次修好：</b><br>' +
          '1. 把整个 <code>web/</code> 目录覆盖到 NAS 上的 <code>cuoti-nas/web/</code>（不是挑文件）<br>' +
          '2. 如果 <code>server.py</code> 也换过，Container Manager 里重新构建一次<br>' +
          '3. 浏览器 Ctrl+F5 强刷<br><br>' +
          '<b>服务端查出来的问题：</b><br>' +
          list.map((x) => '· ' + UI.esc(x)).join('<br>') +
          '</div>',
        actions: [{ label: '知道了', kind: 'btn-primary' }]
      });
    }
    return h;
  }

  async function restoreAuth() {
    try {
      const { session } = await C.auth.restoreAuth();
      if (session) {
        Store.setUser(session.user || session);
      }
    } catch (e) { console.warn('auth restore', e); }
  }

  async function boot() {
    renderNav();
    Router.start(() => { render(); });

    Store.sub(() => {
      const cur = viewFor(Router.current.name);
      if (cur && cur.onData) { try { cur.onData(); } catch (e) { console.error(e); } }
      updateChrome();
    });

    await Store.init();
    await restoreAuth();
    refreshCurrent();
    checkFiles();   /* 不阻塞首屏，查出文件版本不一致就在顶部挂红条 */

    if (Store.S.user) Store.sync({ silent: true });

    /* 从后台切回来 / 网络恢复时补一次同步：另一台设备改过的东西能自动出现 */
    window.addEventListener('online', () => { Store.queueSync(200); });
    document.addEventListener('visibilitychange', () => {
      if (document.visibilityState === 'visible') Store.queueSync(300);
    });

    /* 断点变化时重绘（真正的自适应：布局由 CSS 完成，这里只处理视图差异） */
    let rt = null;
    window.addEventListener('resize', () => {
      clearTimeout(rt);
      rt = setTimeout(() => {
        const t = tierOf(window.innerWidth);
        if (t !== lastTier) { lastTier = t; refreshCurrent(); }
        else if (Router.current.name === 'settings') {
          const tag = document.getElementById('tier-tag');
          const w = document.getElementById('tier-w');
          if (tag && w) {
            w.textContent = window.innerWidth;
            tag.textContent = t === 'mobile' ? '手机布局' : (t === 'tablet' ? '平板布局' : '桌面布局');
          }
        }
      }, 120);
    });

    /* 全局事件：data-go / data-open */
    document.addEventListener('click', (e) => {
      const go = e.target.closest('[data-go]');
      if (go) {
        e.preventDefault();
        if (go.dataset.go === '/capture') goCapture();
        else Router.go(go.dataset.go);
        return;
      }
      const open = e.target.closest('[data-open]');
      if (open) { e.preventDefault(); Store.setCurrent(open.dataset.open); Router.go('/books/' + open.dataset.open); }
    });

    /* 后台服务（若配置了 Service Worker 预缓存可在此注册；本期不引入构建） */
  }

  window.App = { refreshCurrent, openNasInfo, openAiConfig, render, boot, checkFiles };

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', boot);
  } else {
    boot();
  }
})();
