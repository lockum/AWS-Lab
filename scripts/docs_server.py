#!/usr/bin/env python3
"""
AWS-Lab Local Documentation & Code Portal (http://127.0.0.1:3000)

Zero-dependency Python 3 server that renders all repository Markdown guides,
Mermaid architecture diagrams, LaTeX math, and Terraform/Kubernetes lab files
in a sleek, searchable browser Web UI.
"""

from __future__ import annotations

import json
import os
import sys
import urllib.parse
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
HOST = "127.0.0.1"
PORT = int(os.environ.get("DOCS_PORT", "3000"))

BLOCKED_DIRS = {".git", ".terraform", ".localstack", "volume", "__pycache__", ".idea", ".vscode"}
ALLOWED_EXTENSIONS = {".md", ".tf", ".yaml", ".yml", ".py", ".hcl", ".example", "Makefile"}


def is_safe_repo_file(rel_path: str) -> Path | None:
    """Resolve relative path safely within REPO_ROOT and block sensitive/state files."""
    clean = rel_path.lstrip("/").split("#")[0].split("?")[0]
    if not clean:
        clean = "docs/README.md"

    candidate = (REPO_ROOT / clean).resolve()
    try:
        candidate.relative_to(REPO_ROOT)
    except ValueError:
        return None

    if candidate.is_dir():
        readme = candidate / "README.md"
        if readme.is_file():
            candidate = readme
        else:
            return None

    if not candidate.is_file():
        return None

    parts = set(candidate.relative_to(REPO_ROOT).parts)
    if parts & BLOCKED_DIRS:
        return None

    name = candidate.name
    if "tfstate" in name or name.startswith(".env") or name.startswith(".terraform"):
        return None

    if candidate.suffix in ALLOWED_EXTENSIONS or name in ALLOWED_EXTENSIONS:
        return candidate
    return None


def title_from_markdown(path: Path) -> str:
    """Extract first H1 heading from a Markdown file or fallback to filename."""
    try:
        for line in path.read_text(encoding="utf-8").splitlines():
            if line.startswith("# "):
                return line[2:].strip()
    except Exception:
        pass
    return path.stem.replace("-", " ").title()


def build_navigation() -> dict:
    """Build categorized sidebar navigation and search corpus across docs/ and labs/."""
    sections = [
        {
            "title": "Overview",
            "items": [
                {"title": "Notebook Home", "path": "docs/README.md"},
                {"title": "Repository Overview", "path": "README.md"},
            ],
        },
        {"title": "Core Foundations", "items": []},
        {"title": "Project Study Guides (What Is What)", "items": []},
        {"title": "Hands-On Labs & Source Code", "items": []},
    ]

    foundations_dir = REPO_ROOT / "docs" / "foundations"
    if foundations_dir.is_dir():
        for md in sorted(foundations_dir.glob("*.md")):
            sections[1]["items"].append(
                {
                    "title": title_from_markdown(md),
                    "path": str(md.relative_to(REPO_ROOT)),
                }
            )

    projects_dir = REPO_ROOT / "docs" / "projects"
    if projects_dir.is_dir():
        for md in sorted(projects_dir.glob("*.md")):
            num = md.name.split("-")[0]
            clean_title = title_from_markdown(md)
            for prefix in (f"Project {num} Notebook:", f"Project {num}:"):
                if clean_title.startswith(prefix):
                    clean_title = f"{num} · " + clean_title[len(prefix) :].strip()
            sections[2]["items"].append(
                {
                    "title": clean_title,
                    "path": str(md.relative_to(REPO_ROOT)),
                }
            )

    labs_dir = REPO_ROOT / "labs"
    if labs_dir.is_dir():
        for lab in sorted(p for p in labs_dir.iterdir() if p.is_dir()):
            readme = lab / "README.md"
            if not readme.is_file():
                continue
            code_files = []
            for f in sorted(lab.rglob("*")):
                if not f.is_file() or f == readme:
                    continue
                rel = f.relative_to(REPO_ROOT)
                if set(rel.parts) & BLOCKED_DIRS:
                    continue
                if is_safe_repo_file(str(rel)):
                    code_files.append(
                        {
                            "title": str(f.relative_to(lab)),
                            "path": str(rel),
                        }
                    )
            sections[3]["items"].append(
                {
                    "title": lab.name,
                    "path": str(readme.relative_to(REPO_ROOT)),
                    "children": code_files,
                }
            )

    # Build lightweight search index over Markdown docs
    search_index = []
    for md in list((REPO_ROOT / "docs").rglob("*.md")) + list((REPO_ROOT / "labs").glob("*/README.md")) + [REPO_ROOT / "README.md"]:
        if md.is_file():
            text = md.read_text(encoding="utf-8", errors="ignore")
            search_index.append(
                {
                    "title": title_from_markdown(md),
                    "path": str(md.relative_to(REPO_ROOT)),
                    "snippet": " ".join(text.split())[:600],
                }
            )

    return {"sections": sections, "search": search_index}


INDEX_HTML = r"""<!DOCTYPE html>
<html lang="en" data-theme="dark">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>AWS-Lab · Engineering Knowledge Base</title>
  <link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/styles/github-dark.min.css" />
  <link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/KaTeX/0.16.9/katex.min.css" />
  <style>
    :root {
      --bg: #0b1120;
      --bg-sidebar: #0f172a;
      --bg-card: #1e293b;
      --bg-code: #0d1526;
      --border: #1e293b;
      --border-strong: #334155;
      --text: #e2e8f0;
      --text-muted: #94a3b8;
      --accent: #38bdf8;
      --accent-soft: rgba(56, 189, 248, 0.12);
      --orange: #f59e0b;
    }
    [data-theme="light"] {
      --bg: #f8fafc;
      --bg-sidebar: #ffffff;
      --bg-card: #f1f5f9;
      --bg-code: #0f172a;
      --border: #e2e8f0;
      --border-strong: #cbd5e1;
      --text: #0f172a;
      --text-muted: #475569;
      --accent: #0284c7;
      --accent-soft: rgba(2, 132, 199, 0.1);
      --orange: #d97706;
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      font-family: -apple-system, BlinkMacSystemFont, "Inter", "Segoe UI", Roboto, sans-serif;
      background: var(--bg);
      color: var(--text);
      display: grid;
      grid-template-columns: 300px 1fr 230px;
      height: 100vh;
      overflow: hidden;
    }
    @media (max-width: 1180px) {
      body { grid-template-columns: 280px 1fr; }
      #toc-pane { display: none; }
    }
    /* Sidebar */
    aside#sidebar {
      background: var(--bg-sidebar);
      border-right: 1px solid var(--border-strong);
      display: flex;
      flex-direction: column;
      height: 100vh;
      overflow: hidden;
    }
    .brand {
      padding: 18px 18px 14px;
      border-bottom: 1px solid var(--border-strong);
      display: flex;
      align-items: center;
      justify-content: space-between;
    }
    .brand-title {
      font-weight: 700;
      font-size: 16px;
      display: flex;
      align-items: center;
      gap: 8px;
      color: var(--text);
      text-decoration: none;
    }
    .brand-badge {
      background: var(--orange);
      color: #0b1120;
      font-size: 11px;
      font-weight: 800;
      padding: 2px 7px;
      border-radius: 5px;
    }
    .theme-btn {
      background: var(--bg-card);
      border: 1px solid var(--border-strong);
      color: var(--text);
      border-radius: 6px;
      padding: 5px 9px;
      cursor: pointer;
      font-size: 12px;
    }
    .search-box {
      padding: 12px 14px;
      border-bottom: 1px solid var(--border-strong);
      position: relative;
    }
    .search-box input {
      width: 100%;
      background: var(--bg);
      border: 1px solid var(--border-strong);
      color: var(--text);
      padding: 8px 11px;
      border-radius: 7px;
      font-size: 13px;
      outline: none;
    }
    .search-box input:focus { border-color: var(--accent); }
    #search-results {
      position: absolute;
      left: 14px;
      right: 14px;
      top: 48px;
      background: var(--bg-sidebar);
      border: 1px solid var(--accent);
      border-radius: 8px;
      max-height: 340px;
      overflow-y: auto;
      z-index: 50;
      display: none;
      box-shadow: 0 12px 30px rgba(0,0,0,0.45);
    }
    .search-item {
      padding: 10px 12px;
      border-bottom: 1px solid var(--border);
      cursor: pointer;
    }
    .search-item:hover { background: var(--accent-soft); }
    .search-item strong { display: block; font-size: 13px; color: var(--accent); }
    .search-item small { color: var(--text-muted); font-size: 11px; }
    nav#nav-tree {
      flex: 1;
      overflow-y: auto;
      padding: 12px 10px 30px;
    }
    .nav-section { margin-bottom: 18px; }
    .nav-section-title {
      font-size: 11px;
      font-weight: 700;
      text-transform: uppercase;
      letter-spacing: 0.07em;
      color: var(--text-muted);
      padding: 4px 10px 6px;
    }
    .nav-link {
      display: flex;
      align-items: center;
      justify-content: space-between;
      padding: 7px 10px;
      border-radius: 6px;
      color: var(--text);
      text-decoration: none;
      font-size: 13.5px;
      line-height: 1.35;
      cursor: pointer;
      margin-bottom: 2px;
    }
    .nav-link:hover { background: var(--accent-soft); }
    .nav-link.active {
      background: var(--accent-soft);
      color: var(--accent);
      font-weight: 600;
    }
    .nav-children {
      margin-left: 14px;
      padding-left: 10px;
      border-left: 1px solid var(--border-strong);
      display: none;
    }
    .nav-children.open { display: block; }
    .nav-child-link {
      display: block;
      padding: 4px 8px;
      font-size: 12px;
      font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
      color: var(--text-muted);
      text-decoration: none;
      border-radius: 5px;
    }
    .nav-child-link:hover, .nav-child-link.active {
      color: var(--accent);
      background: var(--accent-soft);
    }
    /* Main Content */
    main#content-pane {
      height: 100vh;
      overflow-y: auto;
      padding: 36px 52px 80px;
      scroll-behavior: smooth;
    }
    .doc-container { max-width: 880px; margin: 0 auto; }
    .filepath-bar {
      font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
      font-size: 12px;
      color: var(--text-muted);
      background: var(--bg-card);
      border: 1px solid var(--border-strong);
      padding: 6px 12px;
      border-radius: 6px;
      display: inline-block;
      margin-bottom: 18px;
    }
    /* Typography */
    #doc-body { line-height: 1.7; font-size: 15.5px; }
    #doc-body h1 { font-size: 29px; margin: 0 0 16px; padding-bottom: 12px; border-bottom: 1px solid var(--border-strong); }
    #doc-body h2 { font-size: 21px; margin: 34px 0 12px; padding-bottom: 6px; border-bottom: 1px solid var(--border); color: var(--accent); }
    #doc-body h3 { font-size: 17px; margin: 24px 0 8px; }
    #doc-body a { color: var(--accent); text-decoration: none; }
    #doc-body a:hover { text-decoration: underline; }
    #doc-body blockquote {
      margin: 16px 0;
      padding: 12px 16px;
      background: var(--accent-soft);
      border-left: 4px solid var(--accent);
      border-radius: 0 8px 8px 0;
    }
    #doc-body blockquote p { margin: 4px 0; }
    #doc-body code:not(pre code) {
      font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
      font-size: 0.88em;
      background: var(--bg-card);
      border: 1px solid var(--border-strong);
      padding: 2px 6px;
      border-radius: 5px;
    }
    .code-wrap { position: relative; margin: 16px 0; }
    #doc-body pre {
      background: var(--bg-code);
      border: 1px solid var(--border-strong);
      border-radius: 9px;
      padding: 16px;
      overflow-x: auto;
      margin: 0;
    }
    #doc-body pre code {
      font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
      font-size: 13px;
      line-height: 1.55;
      color: #e2e8f0;
    }
    .copy-btn {
      position: absolute;
      top: 8px;
      right: 8px;
      background: #1e293b;
      color: #cbd5e1;
      border: 1px solid #475569;
      border-radius: 5px;
      padding: 3px 8px;
      font-size: 11px;
      cursor: pointer;
    }
    .copy-btn:hover { border-color: var(--accent); color: #fff; }
    #doc-body table {
      width: 100%;
      border-collapse: collapse;
      margin: 18px 0;
      font-size: 14px;
    }
    #doc-body th, #doc-body td {
      border: 1px solid var(--border-strong);
      padding: 9px 12px;
      text-align: left;
    }
    #doc-body th { background: var(--bg-card); font-weight: 600; }
    .mermaid-box {
      background: var(--bg-card);
      border: 1px solid var(--border-strong);
      border-radius: 10px;
      padding: 20px;
      margin: 20px 0;
      overflow-x: auto;
      text-align: center;
    }
    /* Right TOC */
    aside#toc-pane {
      border-left: 1px solid var(--border-strong);
      padding: 28px 16px;
      overflow-y: auto;
      font-size: 12.5px;
    }
    .toc-title {
      font-size: 11px;
      font-weight: 700;
      text-transform: uppercase;
      letter-spacing: 0.07em;
      color: var(--text-muted);
      margin-bottom: 10px;
    }
    .toc-link {
      display: block;
      color: var(--text-muted);
      text-decoration: none;
      padding: 4px 0;
      line-height: 1.35;
    }
    .toc-link:hover { color: var(--accent); }
    .toc-h3 { padding-left: 12px; font-size: 12px; }
  </style>
</head>
<body>
  <aside id="sidebar">
    <div class="brand">
      <a class="brand-title" href="#docs/README.md">
        <span class="brand-badge">AWS</span>
        <span>AWS-Lab Handbook</span>
      </a>
      <button class="theme-btn" id="theme-toggle" title="Switch Theme">Light</button>
    </div>
    <div class="search-box">
      <input type="text" id="search-input" placeholder="Search docs & services ( / )..." autocomplete="off" />
      <div id="search-results"></div>
    </div>
    <nav id="nav-tree"></nav>
  </aside>

  <main id="content-pane">
    <div class="doc-container">
      <div class="filepath-bar" id="current-path">docs/README.md</div>
      <article id="doc-body">Loading handbook...</article>
    </div>
  </main>

  <aside id="toc-pane">
    <div class="toc-title">On This Page</div>
    <div id="toc-list"></div>
  </aside>

  <script src="https://cdnjs.cloudflare.com/ajax/libs/marked/12.0.2/marked.min.js"></script>
  <script src="https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/highlight.min.js"></script>
  <script src="https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/languages/hcl.min.js"></script>
  <script src="https://cdnjs.cloudflare.com/ajax/libs/mermaid/10.9.1/mermaid.min.js"></script>
  <script src="https://cdnjs.cloudflare.com/ajax/libs/KaTeX/0.16.9/katex.min.js"></script>
  <script src="https://cdnjs.cloudflare.com/ajax/libs/KaTeX/0.16.9/contrib/auto-render.min.js"></script>
  <script>
    let NAV_DATA = { sections: [], search: [] };
    let CURRENT_FILE = "docs/README.md";

    function initMermaid() {
      const theme = document.documentElement.getAttribute("data-theme") === "light" ? "default" : "dark";
      mermaid.initialize({ startOnLoad: false, theme, securityLevel: "loose" });
    }
    initMermaid();

    function resolveRepoLink(baseFile, href) {
      if (!href || href.startsWith("http://") || href.startsWith("https://") || href.startsWith("mailto:")) {
        return null;
      }
      if (href.startsWith("#")) return href;
      const cleanHref = href.split("#")[0];
      const baseParts = baseFile.split("/");
      baseParts.pop();
      for (const seg of cleanHref.split("/")) {
        if (!seg || seg === ".") continue;
        if (seg === "..") baseParts.pop();
        else baseParts.push(seg);
      }
      let resolved = baseParts.join("/");
      if (!resolved.includes(".")) {
        resolved = resolved.replace(/\/$/, "") + "/README.md";
      }
      return resolved;
    }

    function buildSidebar() {
      const nav = document.getElementById("nav-tree");
      nav.innerHTML = "";
      for (const sec of NAV_DATA.sections) {
        const secEl = document.createElement("div");
        secEl.className = "nav-section";
        secEl.innerHTML = `<div class="nav-section-title">${sec.title}</div>`;
        for (const item of sec.items) {
          const wrapper = document.createElement("div");
          const a = document.createElement("a");
          a.className = "nav-link";
          a.dataset.path = item.path;
          a.href = `#${item.path}`;
          a.innerHTML = `<span>${item.title}</span>${item.children?.length ? '<span style="font-size:11px;opacity:0.6">▾</span>' : ''}`;
          wrapper.appendChild(a);

          if (item.children?.length) {
            const childBox = document.createElement("div");
            childBox.className = "nav-children";
            childBox.dataset.parent = item.path;
            for (const ch of item.children) {
              const ca = document.createElement("a");
              ca.className = "nav-child-link";
              ca.dataset.path = ch.path;
              ca.href = `#${ch.path}`;
              ca.textContent = ch.title;
              childBox.appendChild(ca);
            }
            wrapper.appendChild(childBox);
          }
          secEl.appendChild(wrapper);
        }
        nav.appendChild(secEl);
      }
      highlightActiveNav();
    }

    function highlightActiveNav() {
      document.querySelectorAll(".nav-link, .nav-child-link").forEach(el => {
        el.classList.toggle("active", el.dataset.path === CURRENT_FILE);
      });
      document.querySelectorAll(".nav-children").forEach(box => {
        const prefix = box.dataset.parent.replace(/\/README\.md$/, "/");
        if (CURRENT_FILE.startsWith(prefix)) box.classList.add("open");
      });
    }

    function extToLang(path) {
      if (path.endsWith(".tf") || path.endsWith(".hcl") || path.endsWith(".tfvars.example")) return "hcl";
      if (path.endsWith(".yaml") || path.endsWith(".yml")) return "yaml";
      if (path.endsWith(".py")) return "python";
      if (path.endsWith("Makefile")) return "makefile";
      return "plaintext";
    }

    async function loadDoc(relPath) {
      CURRENT_FILE = relPath || "docs/README.md";
      document.getElementById("current-path").textContent = CURRENT_FILE;
      highlightActiveNav();

      const res = await fetch(`/api/file?path=${encodeURIComponent(CURRENT_FILE)}`);
      const bodyEl = document.getElementById("doc-body");
      if (!res.ok) {
        bodyEl.innerHTML = `<h1>File Not Found</h1><p>Could not load <code>${CURRENT_FILE}</code>.</p>`;
        return;
      }
      const data = await res.json();
      CURRENT_FILE = data.path;
      document.getElementById("current-path").textContent = CURRENT_FILE;

      if (CURRENT_FILE.endsWith(".md")) {
        bodyEl.innerHTML = marked.parse(data.content);
      } else {
        const lang = extToLang(CURRENT_FILE);
        const escaped = data.content.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
        const parentReadme = CURRENT_FILE.split("/").slice(0, 2).join("/") + "/README.md";
        bodyEl.innerHTML = `<p><a href="#${parentReadme}">← Back to Lab Guide</a></p><h1>${CURRENT_FILE.split("/").pop()}</h1><pre><code class="language-${lang}">${escaped}</code></pre>`;
      }

      // Render Mermaid blocks vs syntax-highlighted code blocks
      const mermaidBlocks = [];
      bodyEl.querySelectorAll("pre code").forEach((codeEl, idx) => {
        if (codeEl.classList.contains("language-mermaid")) {
          const div = document.createElement("div");
          div.className = "mermaid-box";
          const mDiv = document.createElement("div");
          mDiv.className = "mermaid";
          mDiv.id = `mermaid-${idx}`;
          mDiv.textContent = codeEl.textContent;
          div.appendChild(mDiv);
          codeEl.parentElement.replaceWith(div);
          mermaidBlocks.push(mDiv);
        } else {
          hljs.highlightElement(codeEl);
          const pre = codeEl.parentElement;
          const wrap = document.createElement("div");
          wrap.className = "code-wrap";
          pre.parentNode.insertBefore(wrap, pre);
          wrap.appendChild(pre);
          const btn = document.createElement("button");
          btn.className = "copy-btn";
          btn.textContent = "Copy";
          btn.onclick = () => {
            navigator.clipboard.writeText(codeEl.textContent);
            btn.textContent = "Copied!";
            setTimeout(() => (btn.textContent = "Copy"), 1500);
          };
          wrap.appendChild(btn);
        }
      });

      if (mermaidBlocks.length) {
        try { await mermaid.run({ nodes: mermaidBlocks }); } catch (e) { console.error(e); }
      }

      if (window.renderMathInElement) {
        renderMathInElement(bodyEl, {
          delimiters: [
            { left: "$$", right: "$$", display: true },
            { left: "$", right: "$", display: false }
          ],
          throwOnError: false
        });
      }

      // Rewrite relative internal links
      bodyEl.querySelectorAll("a").forEach(a => {
        const rawHref = a.getAttribute("href");
        const resolved = resolveRepoLink(CURRENT_FILE, rawHref);
        if (resolved && !resolved.startsWith("#")) {
          a.setAttribute("href", `#${resolved}`);
        } else if (rawHref && (rawHref.startsWith("http://") || rawHref.startsWith("https://"))) {
          a.setAttribute("target", "_blank");
          a.setAttribute("rel", "noopener");
        }
      });

      // Build Right TOC
      const toc = document.getElementById("toc-list");
      toc.innerHTML = "";
      bodyEl.querySelectorAll("h2, h3").forEach((h, i) => {
        const id = `sec-${i}`;
        h.id = id;
        const link = document.createElement("a");
        link.className = `toc-link ${h.tagName === "H3" ? "toc-h3" : ""}`;
        link.href = "javascript:void(0)";
        link.textContent = h.textContent;
        link.onclick = () => h.scrollIntoView({ behavior: "smooth" });
        toc.appendChild(link);
      });

      document.getElementById("content-pane").scrollTop = 0;
    }

    // Search
    const searchInput = document.getElementById("search-input");
    const searchResults = document.getElementById("search-results");
    searchInput.addEventListener("input", () => {
      const q = searchInput.value.trim().toLowerCase();
      if (!q) { searchResults.style.display = "none"; return; }
      const hits = NAV_DATA.search.filter(item =>
        item.title.toLowerCase().includes(q) ||
        item.path.toLowerCase().includes(q) ||
        item.snippet.toLowerCase().includes(q)
      ).slice(0, 10);
      searchResults.innerHTML = hits.length
        ? hits.map(h => `<div class="search-item" data-path="${h.path}"><strong>${h.title}</strong><small>${h.path}</small></div>`).join("")
        : `<div class="search-item"><small>No matches found</small></div>`;
      searchResults.style.display = "block";
      searchResults.querySelectorAll(".search-item[data-path]").forEach(el => {
        el.onclick = () => {
          window.location.hash = `#${el.dataset.path}`;
          searchResults.style.display = "none";
          searchInput.value = "";
        };
      });
    });

    document.addEventListener("keydown", e => {
      if (e.key === "/" && document.activeElement !== searchInput) {
        e.preventDefault();
        searchInput.focus();
      } else if (e.key === "Escape") {
        searchResults.style.display = "none";
      }
    });

    // Theme toggle
    document.getElementById("theme-toggle").onclick = function() {
      const cur = document.documentElement.getAttribute("data-theme");
      const next = cur === "dark" ? "light" : "dark";
      document.documentElement.setAttribute("data-theme", next);
      this.textContent = next === "dark" ? "Light" : "Dark";
      initMermaid();
      loadDoc(CURRENT_FILE);
    };

    window.addEventListener("hashchange", () => {
      const target = decodeURIComponent(window.location.hash.replace(/^#/, "")) || "docs/README.md";
      loadDoc(target);
    });

    (async () => {
      const navRes = await fetch("/api/nav");
      NAV_DATA = await navRes.json();
      buildSidebar();
      const initial = decodeURIComponent(window.location.hash.replace(/^#/, "")) || "docs/README.md";
      await loadDoc(initial);
    })();
  </script>
</body>
</html>
"""


class DocsHandler(BaseHTTPRequestHandler):
    def log_message(self, fmt: str, *args) -> None:
        pass

    def _send_json(self, status: int, payload: dict) -> None:
        body = json.dumps(payload).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self) -> None:
        parsed = urllib.parse.urlparse(self.path)
        if parsed.path in ("/", "/index.html"):
            body = INDEX_HTML.encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return

        if parsed.path == "/api/nav":
            self._send_json(200, build_navigation())
            return

        if parsed.path == "/api/file":
            qs = urllib.parse.parse_qs(parsed.query)
            req_path = qs.get("path", ["docs/README.md"])[0]
            safe_file = is_safe_repo_file(req_path)
            if not safe_file:
                self._send_json(404, {"error": "File not found or not permitted"})
                return
            content = safe_file.read_text(encoding="utf-8", errors="replace")
            self._send_json(
                200,
                {
                    "path": str(safe_file.relative_to(REPO_ROOT)),
                    "content": content,
                },
            )
            return

        self._send_json(404, {"error": "Not found"})


def main() -> None:
    open_browser = "--open" in sys.argv
    server = ThreadingHTTPServer((HOST, PORT), DocsHandler)
    url = f"http://localhost:{PORT}"
    print(f"==> AWS-Lab Documentation Web UI running at: {url}")
    print("    Press Ctrl+C to stop.")
    if open_browser:
        webbrowser.open(url)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopping docs server.")
        server.server_close()


if __name__ == "__main__":
    main()
