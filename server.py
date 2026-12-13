#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
错题训练 · NAS 版后端（零第三方依赖，仅标准库）

职责：
  1. 提供静态页面（web/）
  2. 数据落地本机 SQLite（data/cuoti.db），照片落地文件（data/photos/）
  3. 代理 AI 解析 / 图片识题到平台通道
     —— 浏览器直连平台会被 CORS 拦（平台只认发布域名），
        服务端请求不受 CORS 限制，只需带 x-wb-webapp-access-key。

启动：python server.py            # 默认 8099
     PORT=8099 DATA_DIR=/data python server.py
"""
import base64
import json
import os
import sqlite3
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

# ---------- 配置 ----------
# AI 通道：留空就是"不接 AI"。此时页面能正常录入、组卷、打印，只有「AI 解析 / 识题」不可用。
# 要接自己的通道，在环境变量里给出：
#   PLATFORM_BASE  你的 AI 网关地址，例如 https://ai.example.com
#   WB_APP_KEY     该网关签发的应用 key
PLATFORM = os.environ.get("PLATFORM_BASE", "").rstrip("/")
APP_KEY = os.environ.get("WB_APP_KEY", "")

AI_OFF = ("未配置 AI 通道：请设置环境变量 PLATFORM_BASE 与 WB_APP_KEY 后重启服务。"
          "（不配也能用：录入、错题本、组卷、打印都正常，只有 AI 解析与识题不可用。）")
PORT = int(os.environ.get("PORT", "8099"))
ROOT = os.path.dirname(os.path.abspath(__file__))
DATA_DIR = os.environ.get("DATA_DIR", os.path.join(ROOT, "data"))
WEB_DIR = os.environ.get("WEB_DIR", os.path.join(ROOT, "web"))
DB_PATH = os.path.join(DATA_DIR, "cuoti.db")
PHOTO_DIR = os.path.join(DATA_DIR, "photos")

CHAT_MODELS = ["deepseek-v4.1-flash", "hy3"]
OCR_MODELS = ["hy3", "glm-5.3-flash"]

# 版本号：前端与后端必须同一批文件。改了任意一个 web/ 文件都往上加一位。
BUILD = "2026-12-13.1"

# 前端文件体检：文件名 → [(特征串, 说明)]
# 用途：升级时只覆盖了一部分文件（典型：只换了 books.js 没换 store.js），
# 界面上的功能会"看着有、点了没反应"，且不报错。这里在启动后立刻查出来。
WEB_AUDIT = {
    "index.html": [('id="ver-banner"', "缺少版本告警条")],
    "js/store.js": [("const items = (opts.items", "createPaper 还不认试卷条目（旧版）")],
    "js/views/books.js": [("pick-chip", "卡片上没有变式选择（旧版）"),
                          ("Store.createPaper({ title: t, items", "组卷仍走旧接口（旧版）")],
    "js/views/papers.js": [("kind: 'similar'", "试卷渲染还不认变式（旧版）")],
    "css/app.css": [(".pick-chip", "缺少变式选择样式（旧版）")],
    "js/cloud.js": [("/api/state", "数据通道不是 NAS 版")],
}


def web_audit():
    """逐个检查 web/ 里的关键文件是否为新版，返回 (是否通过, 问题列表)。"""
    problems = []
    for rel, marks in WEB_AUDIT.items():
        fp = os.path.join(WEB_DIR, rel)
        if not os.path.isfile(fp):
            problems.append(rel + " 不存在")
            continue
        try:
            with open(fp, "r", encoding="utf-8", errors="ignore") as f:
                txt = f.read()
        except OSError:
            problems.append(rel + " 读不出来")
            continue
        for mark, why in marks:
            if mark not in txt:
                problems.append(rel + "：" + why)
                break
    return (not problems, problems)

MIME = {
    ".html": "text/html; charset=utf-8",
    ".js": "application/javascript; charset=utf-8",
    ".css": "text/css; charset=utf-8",
    ".json": "application/json; charset=utf-8",
    ".png": "image/png",
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".webp": "image/webp",
    ".svg": "image/svg+xml",
    ".ico": "image/x-icon",
}


# ---------- 数据库 ----------
def db():
    con = sqlite3.connect(DB_PATH, timeout=15)
    con.row_factory = sqlite3.Row
    con.execute("PRAGMA journal_mode=WAL")
    return con


def init_db():
    os.makedirs(PHOTO_DIR, exist_ok=True)
    con = db()
    con.executescript("""
    CREATE TABLE IF NOT EXISTS mistakes(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      subject TEXT DEFAULT '其他',
      title TEXT DEFAULT '',
      content TEXT DEFAULT '',
      status TEXT DEFAULT '待复习',
      source TEXT DEFAULT '网页',
      note TEXT DEFAULT '',
      analysis TEXT,
      tags TEXT DEFAULT '[]',
      photo_file TEXT,
      created_at INTEGER,
      updated_at INTEGER
    );
    CREATE TABLE IF NOT EXISTS papers(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      title TEXT DEFAULT '',
      mistake_ids TEXT DEFAULT '[]',
      items TEXT DEFAULT '[]',
      config TEXT DEFAULT '{}',
      created_at INTEGER,
      updated_at INTEGER
    );
    CREATE INDEX IF NOT EXISTS idx_mistakes_upd ON mistakes(updated_at);
    CREATE INDEX IF NOT EXISTS idx_papers_upd ON papers(updated_at);
    """)
    # 轻量迁移：老库补 items 列（2026-10-23 加入，组卷可掺相似题）
    cols = {r["name"] for r in con.execute("PRAGMA table_info(papers)")}
    if "items" not in cols:
        con.execute("ALTER TABLE papers ADD COLUMN items TEXT DEFAULT '[]'")
    con.commit()
    con.close()


def iso(ms):
    if not ms:
        return None
    return time.strftime("%Y-%m-%dT%H:%M:%S", time.gmtime(ms / 1000)) + ".000Z"


def to_ms(v, dflt=None):
    if v is None or v == "":
        return dflt
    if isinstance(v, (int, float)):
        return int(v)
    try:
        s = str(v).replace("Z", "+00:00")
        from datetime import datetime
        return int(datetime.fromisoformat(s).timestamp() * 1000)
    except Exception:
        return dflt


def save_photo(mid, data_url):
    """data:image/jpeg;base64,xxx → data/photos/<mid>.jpg；返回文件名"""
    try:
        head, body = data_url.split(",", 1)
        ext = "png" if "png" in head else "jpg"
        raw = base64.b64decode(body)
        name = "%d.%s" % (mid, ext)
        with open(os.path.join(PHOTO_DIR, name), "wb") as f:
            f.write(raw)
        return name
    except Exception:
        return None


def drop_photo(name):
    if not name:
        return
    try:
        os.remove(os.path.join(PHOTO_DIR, name))
    except Exception:
        pass


def row_out(r):
    """列表里不回 base64 原图。一张压缩照 200–400KB，一百道题就几十 MB，
       每次同步都全量传一遍会把局域网拖死。改成独立 URL + 版本号（文件 mtime），
       客户端只在版本变了时才下载。"""
    try:
        tags = json.loads(r["tags"] or "[]")
    except Exception:
        tags = []
    purl = None
    pver = None
    if r["photo_file"]:
        fp = os.path.join(PHOTO_DIR, r["photo_file"])
        if os.path.isfile(fp):
            pver = int(os.path.getmtime(fp) * 1000)
            purl = "/api/photo/" + urllib.parse.quote(r["photo_file"])
    return {
        "id": r["id"],
        "subject": r["subject"],
        "title": r["title"],
        "content": r["content"],
        "status": r["status"],
        "source": r["source"],
        "note": r["note"],
        "analysis": r["analysis"],
        "tags": tags,
        "photo_url": purl,
        "photo_ver": pver,
        "created_at": iso(r["created_at"]),
        "updated_at": iso(r["updated_at"]),
    }


def paper_out(r):
    try:
        ids = json.loads(r["mistake_ids"] or "[]")
    except Exception:
        ids = []
    try:
        items = json.loads(r["items"] or "[]")
    except Exception:
        items = []
    try:
        cfg = json.loads(r["config"] or "{}")
    except Exception:
        cfg = {}
    return {
        "id": r["id"],
        "title": r["title"],
        "mistake_ids": ids,
        "items": items,
        "config": cfg,
        "created_at": iso(r["created_at"]),
        "updated_at": iso(r["updated_at"]),
    }


def upsert_mistake(row, mid=None):
    now = int(time.time() * 1000)
    upd = to_ms(row.get("updated_at"), now)
    con = db()
    try:
        if mid:
            cur = con.execute("SELECT * FROM mistakes WHERE id=?", (mid,))
            old = cur.fetchone()
            if not old:
                mid = None
        if mid:
            photo_file = old["photo_file"]
            if "photo" in row:
                if row.get("photo"):
                    photo_file = save_photo(mid, row["photo"]) or photo_file
                else:
                    drop_photo(photo_file)
                    photo_file = None
            con.execute(
                """UPDATE mistakes SET subject=?, title=?, content=?, status=?, source=?,
                   note=?, analysis=?, tags=?, photo_file=?, updated_at=? WHERE id=?""",
                (row.get("subject", old["subject"]), row.get("title", old["title"]),
                 row.get("content", old["content"]), row.get("status", old["status"]),
                 row.get("source", old["source"]), row.get("note", old["note"]),
                 row.get("analysis", old["analysis"]),
                 json.dumps(row.get("tags") or []), photo_file, upd, mid))
        else:
            cur = con.execute(
                """INSERT INTO mistakes(subject,title,content,status,source,note,analysis,tags,created_at,updated_at)
                   VALUES(?,?,?,?,?,?,?,?,?,?)""",
                (row.get("subject") or "其他", row.get("title") or "", row.get("content") or "",
                 row.get("status") or "待复习", row.get("source") or "网页", row.get("note") or "",
                 row.get("analysis"), json.dumps(row.get("tags") or []), now, upd))
            mid = cur.lastrowid
            if row.get("photo"):
                name = save_photo(mid, row["photo"])
                if name:
                    con.execute("UPDATE mistakes SET photo_file=? WHERE id=?", (name, mid))
        con.commit()
        r = con.execute("SELECT * FROM mistakes WHERE id=?", (mid,)).fetchone()
        return row_out(r)
    finally:
        con.close()


def upsert_paper(row, pid=None):
    now = int(time.time() * 1000)
    upd = to_ms(row.get("updated_at"), now)
    con = db()
    try:
        if pid:
            old = con.execute("SELECT * FROM papers WHERE id=?", (pid,)).fetchone()
            if not old:
                pid = None
        if pid:
            # items 未随请求带上时保留原值（切换答案页等局部更新不该把题目列表冲掉）
            items_json = json.dumps(row["items"]) if "items" in row else (old["items"] or "[]")
            con.execute(
                "UPDATE papers SET title=?, mistake_ids=?, items=?, config=?, updated_at=? WHERE id=?",
                (row.get("title", old["title"]),
                 json.dumps(row.get("mistake_ids") or []),
                 items_json,
                 json.dumps(row.get("config") or {}), upd, pid))
        else:
            cur = con.execute(
                "INSERT INTO papers(title,mistake_ids,items,config,created_at,updated_at)"
                " VALUES(?,?,?,?,?,?)",
                (row.get("title") or "未命名试卷",
                 json.dumps(row.get("mistake_ids") or []),
                 json.dumps(row.get("items") or []),
                 json.dumps(row.get("config") or {}), now, upd))
            pid = cur.lastrowid
        con.commit()
        r = con.execute("SELECT * FROM papers WHERE id=?", (pid,)).fetchone()
        return paper_out(r)
    finally:
        con.close()


# ---------- AI 代理 ----------
def platform_request(path, body, timeout=180):
    if not PLATFORM or not APP_KEY:
        raise RuntimeError(AI_OFF)
    req = urllib.request.Request(PLATFORM + path, data=json.dumps(body).encode(), method="POST")
    req.add_header("Content-Type", "application/json")
    req.add_header("x-wb-webapp-access-key", APP_KEY)
    return urllib.request.urlopen(req, timeout=timeout)


def iter_content(resp):
    """从平台 SSE 流里逐块抽正文"""
    for raw in resp:
        line = raw.decode("utf-8", "ignore").strip()
        if not line.startswith("data:"):
            continue
        payload = line[5:].strip()
        if payload == "[DONE]":
            return
        try:
            obj = json.loads(payload)
            d = (obj.get("choices") or [{}])[0].get("delta") or {}
            txt = d.get("content")
            if txt:
                yield txt
        except Exception:
            continue


def collect(messages, model, timeout=180):
    resp = platform_request("/.cloud/llm/chat/completions",
                            {"model": model, "messages": messages, "stream": True}, timeout)
    try:
        return "".join(iter_content(resp))
    finally:
        resp.close()


def collect_with_fallback(messages, models, timeout=180):
    last = ""
    for m in models:
        try:
            out = collect(messages, m, timeout)
            if out and out.strip():
                return out
            last = "模型 %s 返回空内容" % m
        except urllib.error.HTTPError as e:
            last = "模型 %s HTTP %s：%s" % (m, e.code, e.read()[:200].decode("utf-8", "ignore"))
        except Exception as e:
            last = "模型 %s 异常：%s" % (m, e)
    raise RuntimeError(last or "没有可用模型")


# ---------- HTTP ----------
class H(BaseHTTPRequestHandler):
    server_version = "CuotiNAS/1.0"

    def log_message(self, fmt, *args):
        sys.stdout.write("%s %s\n" % (self.address_string(), fmt % args))
        sys.stdout.flush()

    # --- 工具 ---
    def j(self, code, obj):
        data = json.dumps(obj, ensure_ascii=False).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(data)

    def body(self):
        n = int(self.headers.get("Content-Length") or 0)
        if not n:
            return {}
        return json.loads(self.rfile.read(n).decode("utf-8"))

    def sse_start(self):
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream; charset=utf-8")
        self.send_header("Cache-Control", "no-cache")
        self.send_header("X-Accel-Buffering", "no")
        self.end_headers()

    def sse_send(self, text):
        try:
            self.wfile.write(("data: " + json.dumps({"delta": text}, ensure_ascii=False) + "\n\n").encode())
            self.wfile.flush()
        except Exception:
            pass

    # --- 路由 ---
    def do_GET(self):
        parsed = urllib.parse.urlparse(self.path)
        path = parsed.path
        qs = urllib.parse.parse_qs(parsed.query)

        if path == "/api/health":
            web_ok, problems = web_audit()
            return self.j(200, {
                "ok": True,
                "db": os.path.exists(DB_PATH),
                "data_dir": DATA_DIR,
                "photos": len(os.listdir(PHOTO_DIR)) if os.path.isdir(PHOTO_DIR) else 0,
                "version": "1.0",
                "build": BUILD,
                "ai": bool(PLATFORM and APP_KEY),
                "web_ok": web_ok,
                "web_problems": problems,
            })

        if path == "/api/state":
            only = (qs.get("only") or [""])[0]
            out = {}
            con = db()
            try:
                if only != "papers":
                    out["mistakes"] = [row_out(r) for r in
                                       con.execute("SELECT * FROM mistakes ORDER BY updated_at DESC")]
                if only != "mistakes":
                    out["papers"] = [paper_out(r) for r in
                                     con.execute("SELECT * FROM papers ORDER BY updated_at DESC")]
            finally:
                con.close()
            return self.j(200, out)

        if path.startswith("/api/photo/"):
            return self.photo(path[len("/api/photo/"):])

        return self.static(path)

    def photo(self, raw_name):
        name = os.path.basename(urllib.parse.unquote(raw_name))
        fp = os.path.normpath(os.path.join(PHOTO_DIR, name))
        if not fp.startswith(os.path.normpath(PHOTO_DIR)) or not os.path.isfile(fp):
            return self.j(404, {"error": "not found"})
        ext = os.path.splitext(fp)[1].lower()
        with open(fp, "rb") as f:
            data = f.read()
        self.send_response(200)
        self.send_header("Content-Type", MIME.get(ext, "image/jpeg"))
        self.send_header("Content-Length", str(len(data)))
        # 版本号在 URL 上（?v=），文件按月不变，可以放心长缓存
        self.send_header("Cache-Control", "public, max-age=604800")
        self.end_headers()
        self.wfile.write(data)

    def do_POST(self):
        path = self.path.split("?")[0]
        try:
            if path == "/api/mistakes":
                b = self.body()
                out = upsert_mistake(b.get("row") or {}, b.get("id"))
                return self.j(200, {"data": [out], "error": None})
            if path == "/api/mistakes/delete":
                b = self.body()
                mid = b.get("id")
                con = db()
                try:
                    old = con.execute("SELECT photo_file FROM mistakes WHERE id=?", (mid,)).fetchone()
                    con.execute("DELETE FROM mistakes WHERE id=?", (mid,))
                    con.commit()
                finally:
                    con.close()
                if old:
                    drop_photo(old["photo_file"])
                return self.j(200, {"data": [], "error": None})
            if path == "/api/papers":
                b = self.body()
                return self.j(200, {"data": [upsert_paper(b.get("row") or {}, b.get("id"))], "error": None})
            if path == "/api/papers/delete":
                b = self.body()
                con = db()
                try:
                    con.execute("DELETE FROM papers WHERE id=?", (b.get("id"),))
                    con.commit()
                finally:
                    con.close()
                return self.j(200, {"data": [], "error": None})
            if path == "/api/ai":
                return self.ai_stream()
            if path == "/api/ocr":
                return self.ocr()
            return self.j(404, {"error": "not found"})
        except Exception as e:
            return self.j(500, {"error": str(e)})

    def ai_stream(self):
        b = self.body()
        messages = b.get("messages") or []
        models = [b["model"]] if b.get("model") else CHAT_MODELS
        if not (PLATFORM and APP_KEY):
            return self.j(400, {"error": AI_OFF})
        self.sse_start()
        try:
            for model in models:
                try:
                    resp = platform_request(
                        "/.cloud/llm/chat/completions",
                        {"model": model, "messages": messages, "stream": True,
                         "temperature": b.get("temperature", 0.4)}, 240)
                except Exception as e:
                    self.sse_send("\n[模型 %s 不可用：%s]" % (model, e))
                    continue
                got = False
                try:
                    for txt in iter_content(resp):
                        got = True
                        self.sse_send(txt)
                finally:
                    resp.close()
                if got:
                    break
        finally:
            try:
                self.wfile.write(b"data: [DONE]\n\n")
                self.wfile.flush()
            except Exception:
                pass

    def ocr(self):
        b = self.body()
        image = b.get("image") or ""
        prompt = b.get("prompt") or ""
        if not (PLATFORM and APP_KEY):
            return self.j(400, {"error": AI_OFF})
        text = collect_with_fallback([{
            "role": "user",
            "content": [
                {"type": "text", "text": prompt},
                {"type": "image_url", "image_url": {"url": image}},
            ],
        }], [b["model"]] if b.get("model") else OCR_MODELS, 120)
        return self.j(200, {"text": text})

    def static(self, path):
        rel = path.lstrip("/") or "index.html"
        fp = os.path.normpath(os.path.join(WEB_DIR, rel))
        if not fp.startswith(os.path.normpath(WEB_DIR)):
            return self.j(403, {"error": "forbidden"})
        if os.path.isdir(fp):
            fp = os.path.join(fp, "index.html")
        if not os.path.isfile(fp):
            return self.j(404, {"error": "not found"})
        ext = os.path.splitext(fp)[1].lower()
        with open(fp, "rb") as f:
            data = f.read()
        self.send_response(200)
        self.send_header("Content-Type", MIME.get(ext, "application/octet-stream"))
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-cache")
        self.end_headers()
        self.wfile.write(data)


if __name__ == "__main__":
    init_db()

    # Windows 下 SO_REUSEADDR 会让第二个实例也能绑同一端口，然后两个进程抢请求，
    # 表现成"明明改了代码却没生效、看到的是旧进程"。宁可起不来也不要静默串台。
    if sys.platform == "win32":
        ThreadingHTTPServer.allow_reuse_address = False

    print("错题训练 NAS 版 %s → http://0.0.0.0:%d  |  数据目录 %s"
          % (BUILD, PORT, DATA_DIR), flush=True)
    web_ok, problems = web_audit()
    if web_ok:
        print("前端文件体检：通过", flush=True)
    else:
        print("前端文件体检：未通过（升级时可能有文件没覆盖）", flush=True)
        for p in problems:
            print("  · " + p, flush=True)

    try:
        ThreadingHTTPServer(("0.0.0.0", PORT), H).serve_forever()
    except OSError as e:
        print("启动失败：端口 %d 无法监听（%s）。可能已经有一个实例在跑，"
              "先关掉它，或换 PORT=xxxx 再启动。" % (PORT, e), flush=True)
        sys.exit(1)
