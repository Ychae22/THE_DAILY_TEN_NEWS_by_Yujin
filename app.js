/* ==========================================================================
   THE DAILY TEN — Editorial Web Magazine Client
   - Mutually exclusive General vs Economy tabs
   - Tab-embedded Keyword TOP 3 Infographics (All + Economy-only)
   - Lightweight outlet chips on General tab
   - Monochrome SVG icons & dynamic theme-color meta
   ========================================================================== */

(function () {
  'use strict';

  const GENERAL_OUTLETS = [
    { id: 'all', label: '전체' },
    { id: 'google', label: 'Google 뉴스' },
    { id: 'joongang', label: '중앙일보' },
    { id: 'chosun', label: '조선일보' },
    { id: 'donga', label: '동아일보' },
    { id: 'yna', label: '연합뉴스' },
    { id: 'other', label: '경제지 일반' }
  ];

  const ECONOMY_OUTLETS = [
    { id: 'all', label: '전체' },
    { id: 'mk', label: '매일경제' },
    { id: 'hankyung', label: '한국경제' },
    { id: 'mt', label: '머니투데이' },
    { id: 'edaily', label: '이데일리' },
    { id: 'sedaily', label: '서울경제' },
    { id: 'chosunbiz', label: '조선비즈' },
    { id: 'herald', label: '헤럴드경제' },
    { id: 'asiae', label: '아시아경제' },
    { id: 'fnnews', label: '파이낸셜뉴스' },
    { id: 'other', label: '기타' }
  ];

  const ECO_PAPER_IDS = ['mk', 'hankyung', 'mt', 'edaily', 'sedaily', 'chosunbiz', 'herald', 'asiae', 'fnnews'];
  const GEN_PAPER_IDS = ['google', 'joongang', 'chosun', 'donga', 'yna'];

  const ICONS = {
    moon: `<svg class="svg-icon" viewBox="0 0 24 24"><path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/></svg>`,
    sun: `<svg class="svg-icon" viewBox="0 0 24 24"><circle cx="12" cy="12" r="4"/><line x1="12" y1="2" x2="12" y2="4"/><line x1="12" y1="20" x2="12" y2="22"/><line x1="4.93" y1="4.93" x2="6.34" y2="6.34"/><line x1="17.66" y1="17.66" x2="19.07" y2="19.07"/><line x1="2" y1="12" x2="4" y2="12"/><line x1="20" y1="12" x2="22" y2="12"/><line x1="4.93" y1="19.07" x2="6.34" y2="17.66"/><line x1="17.66" y1="6.34" x2="19.07" y2="4.93"/></svg>`,
    bookmark: `<svg class="svg-icon svg-icon--sm" viewBox="0 0 24 24"><path d="M19 21l-7-5-7 5V5a2 2 0 0 1 2-2h10a2 2 0 0 1 2 2z"/></svg>`,
    bookmarkSaved: `<svg class="svg-icon svg-icon--sm svg-icon--filled" viewBox="0 0 24 24"><path d="M19 21l-7-5-7 5V5a2 2 0 0 1 2-2h10a2 2 0 0 1 2 2z"/></svg>`,
    external: `<svg class="svg-icon svg-icon--sm" viewBox="0 0 24 24"><path d="M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6"/><polyline points="15 3 21 3 21 9"/><line x1="10" y1="14" x2="21" y2="3"/></svg>`,
    chevronDown: `<svg class="svg-icon" viewBox="0 0 24 24"><polyline points="6 9 12 15 18 9"/></svg>`
  };

  const STORAGE_BOOKMARKS = 'daily_ten_bookmarks_v1';
  const STORAGE_THEME = 'daily_ten_theme_v1';

  const state = {
    data: null,
    activeTab: 'top10',       // top10 | general | economy | saved
    generalSource: 'all',     // outlet chip filter inside general tab
    economySource: 'all',     // outlet chip filter inside economy tab
    openRows: new Set(),      // preserves open accordion rows across bookmark toggles
    bookmarks: loadBookmarks(),
    deferredInstallPrompt: null,
    lastFetchedAt: 0
  };

  const el = {
    editionVol: document.getElementById('editionVol'),
    editionDate: document.getElementById('editionDate'),
    editionUpdated: document.getElementById('editionUpdated'),
    archiveSelect: document.getElementById('archiveSelect'),
    refreshBtn: document.getElementById('refreshBtn'),
    installGuideBtn: document.getElementById('installGuideBtn'),
    themeToggle: document.getElementById('themeToggle'),
    themeIcon: document.getElementById('themeIcon'),
    issueTickerSection: document.getElementById('issueTickerSection'),
    issueTickerTrack: document.getElementById('issueTickerTrack'),
    magazineStage: document.getElementById('magazineStage'),
    badgeTop10: document.getElementById('badgeTop10'),
    badgeGeneral: document.getElementById('badgeGeneral'),
    badgeEconomy: document.getElementById('badgeEconomy'),
    badgeSaved: document.getElementById('badgeSaved'),
    footerStats: document.getElementById('footerStats'),
    scrollTopBtn: document.getElementById('scrollTopBtn'),
    toast: document.getElementById('toast'),
    installModal: document.getElementById('installModal'),
    closeInstallModal: document.getElementById('closeInstallModal'),
    nativeInstallBox: document.getElementById('nativeInstallBox'),
    triggerPwaInstall: document.getElementById('triggerPwaInstall'),
    lanUrlDisplay: document.getElementById('lanUrlDisplay'),
    copyLanUrlBtn: document.getElementById('copyLanUrlBtn')
  };

  // ---------- Helpers ----------
  function esc(str) {
    return String(str || '')
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#39;');
  }

  function loadBookmarks() {
    try {
      const raw = localStorage.getItem(STORAGE_BOOKMARKS);
      return raw ? JSON.parse(raw) : [];
    } catch {
      return [];
    }
  }

  function saveBookmarks() {
    try {
      localStorage.setItem(STORAGE_BOOKMARKS, JSON.stringify(state.bookmarks));
    } catch {}
    el.badgeSaved.textContent = String(state.bookmarks.length);
  }

  function isBookmarked(article) {
    return state.bookmarks.some((b) => b.url === article.url || b.title === article.title);
  }

  function toggleBookmark(article) {
    const idx = state.bookmarks.findIndex((b) => b.url === article.url || b.title === article.title);
    if (idx >= 0) {
      state.bookmarks.splice(idx, 1);
      showToast('스크랩에서 제거했습니다.');
    } else {
      state.bookmarks.unshift({
        id: article.id,
        sourceId: article.sourceId,
        sourceName: article.sourceName,
        subSource: article.subSource,
        category: article.category,
        categoryLabel: article.categoryLabel,
        title: article.title,
        summary: article.summary,
        url: article.url,
        image: article.image || '',
        publishedAt: article.publishedAt,
        relativeTime: article.relativeTime,
        keywords: article.keywords || []
      });
      showToast('스크랩함에 저장했습니다.');
    }
    saveBookmarks();
    renderMagazine();
  }

  let toastTimer = null;
  function showToast(msg) {
    el.toast.textContent = msg;
    el.toast.hidden = false;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => {
      el.toast.hidden = true;
    }, 2800);
  }

  // ---------- Theme & Dynamic theme-color Meta ----------
  function initTheme() {
    const saved = localStorage.getItem(STORAGE_THEME) || 'light';
    applyTheme(saved);
  }

  function applyTheme(theme) {
    const isDark = theme === 'dark';
    document.documentElement.setAttribute('data-theme', theme);
    el.themeIcon.innerHTML = isDark ? ICONS.sun : ICONS.moon;

    // Match light/dark background color seamlessly on mobile browser chrome
    const themeColor = isDark ? '#121210' : '#F6F3EC';
    let metaTheme = document.querySelector('meta[name="theme-color"]');
    if (!metaTheme) {
      metaTheme = document.createElement('meta');
      metaTheme.name = 'theme-color';
      document.head.appendChild(metaTheme);
    }
    metaTheme.setAttribute('content', themeColor);

    const appleBar = document.querySelector('meta[name="apple-mobile-web-app-status-bar-style"]');
    if (appleBar) {
      appleBar.setAttribute('content', isDark ? 'black-translucent' : 'default');
    }

    try { localStorage.setItem(STORAGE_THEME, theme); } catch {}
  }

  // ---------- Data Loading ----------
  async function loadNewsData(fileUrl = 'data/latest.json') {
    try {
      const bust = `?t=${Date.now()}`;
      const res = await fetch(fileUrl + bust, { cache: 'no-store' });
      if (!res.ok) throw new Error('HTTP ' + res.status);
      const data = await res.json();
      state.data = data;
      state.lastFetchedAt = Date.now();
      renderAll();
      return true;
    } catch {
      if (window.__DAILY_BRIEF_DATA__) {
        state.data = window.__DAILY_BRIEF_DATA__;
        renderAll();
        return true;
      }
      el.magazineStage.innerHTML = `
        <div class="empty-state">
          <h3>아직 수집된 뉴스 데이터가 없습니다</h3>
          <p>폴더 안의 <strong>실행하기.bat</strong> 또는 <strong>뉴스_수집만_실행.bat</strong>을 실행해 최신 뉴스를 수집해 주세요.</p>
        </div>`;
      return false;
    }
  }

  async function loadArchiveList() {
    try {
      const res = await fetch(`data/archive_index.json?t=${Date.now()}`, { cache: 'no-store' });
      if (!res.ok) return;
      const list = await res.json();
      if (!Array.isArray(list) || list.length === 0) return;

      el.archiveSelect.innerHTML = `<option value="data/latest.json">최신 호 (${esc(list[0].date)})</option>`;
      list.forEach((item, idx) => {
        if (idx === 0) return;
        const opt = document.createElement('option');
        opt.value = item.file;
        opt.textContent = `${item.date} 호`;
        el.archiveSelect.appendChild(opt);
      });
    } catch {}
  }

  function isLocalServerHost() {
    const h = window.location.hostname;
    return h === 'localhost' || h === '127.0.0.1' || /^192\.168\.|^10\.|^172\.(1[6-9]|2\d|3[0-1])\./.test(h);
  }

  async function fetchServerInfo() {
    if (!isLocalServerHost()) {
      el.lanUrlDisplay.textContent = window.location.origin + window.location.pathname;
      return;
    }
    try {
      const res = await fetch('/api/info', { cache: 'no-store' });
      if (!res.ok) return;
      const info = await res.json();
      if (info && info.lanUrl) {
        el.lanUrlDisplay.textContent = info.lanUrl;
      }
    } catch {
      el.lanUrlDisplay.textContent = window.location.href;
    }
  }

  // ---------- Rendering ----------
  function renderAll() {
    if (!state.data) return;
    const { meta, integratedIssues, zumHotIssues, top10, articles } = state.data;

    el.editionVol.textContent = meta.edition || 'Vol. Daily';
    el.editionDate.textContent = meta.displayDate || meta.date;
    el.editionUpdated.textContent = `업데이트 ${meta.updatedAt}`;

    // Mutually exclusive counts: General (정치·사회·생활·문화) vs Economy (금융·증시·산업·부동산·글로벌 통상)
    const generalCount = articles.filter((a) => a.category === 'general').length;
    const economyCount = articles.filter((a) => a.category === 'economy').length;

    el.badgeTop10.textContent = String((top10 || []).length);
    el.badgeGeneral.textContent = String(generalCount);
    el.badgeEconomy.textContent = String(economyCount);
    el.badgeSaved.textContent = String(state.bookmarks.length);

    if (meta.sourceStats) {
      const s = meta.sourceStats;
      el.footerStats.innerHTML =
        `종합: Google 뉴스 ${s.google || 0} · 중앙일보 ${s.joongang || 0} · 조선일보 ${s.chosun || 0} · 동아일보 ${s.donga || 0} · 연합뉴스 ${s.yna || 0}<br>` +
        `경제: 매일경제 ${s.mk || 0} · 한국경제 ${s.hankyung || 0} · 머니투데이 ${s.mt || 0} · 이데일리 ${s.edaily || 0} · 서울경제 ${s.sedaily || 0} · 조선비즈 ${s.chosunbiz || 0} · 헤럴드경제 ${s.herald || 0} · 아시아경제 ${s.asiae || 0} · 파이낸셜뉴스 ${s.fnnews || 0}`;
    }

    renderIntegratedIssues(integratedIssues || zumHotIssues || []);
    renderMagazine();
  }

  function renderIntegratedIssues(issues) {
    if (!issues || !issues.length) {
      el.issueTickerSection.hidden = true;
      return;
    }
    el.issueTickerSection.hidden = false;
    el.issueTickerTrack.innerHTML = issues
      .map((it) => {
        const metaTxt = it.sourceCount ? `<span class="issue-chip__meta">${it.sourceCount}매체</span>` : '';
        return `
          <a class="zum-chip" href="${esc(it.url)}" target="_blank" rel="noopener noreferrer" title="${esc((it.sources || []).join(', '))}">
            <span class="zum-chip__num">${it.rank}</span>
            <span>#${esc(it.keyword)}</span>
            ${metaTxt}
          </a>`;
      })
      .join('');
  }

  // Shared Editorial Infographic Builder (All-news vs Economy-only)
  function buildInfographicHtml(opts) {
    const { keywords, variant, kicker, title, metaText, badgeText, insightText } = opts;
    const top3 = (keywords || []).slice(0, 3);
    if (!top3.length) return '';

    const isEco = variant === 'economy';
    const c1 = isEco ? 'var(--eco-rank-1)' : 'var(--rank-1)';
    const c2 = isEco ? 'var(--eco-rank-2)' : 'var(--rank-2)';
    const c3 = isEco ? 'var(--eco-rank-3)' : 'var(--rank-3)';

    const totalMentions = top3.reduce((acc, k) => acc + (k.count || 1), 0);
    const maxScore = Math.max(...top3.map((k) => k.score || k.count || 1), 1);

    const k1 = top3[0];
    const k2 = top3[1] || { keyword: '-', count: 0, sourceCount: 0, sources: [], score: 0 };
    const k3 = top3[2] || { keyword: '-', count: 0, sourceCount: 0, sources: [], score: 0 };

    const pct1 = Math.round(((k1.count || 0) / totalMentions) * 100);
    const pct2 = Math.round(((k2.count || 0) / totalMentions) * 100);
    const pct3 = Math.max(0, 100 - pct1 - pct2);

    const fontForLen = (w, base) => {
      const len = String(w || '').length;
      if (len >= 6) return Math.round(base * 0.7);
      if (len >= 5) return Math.round(base * 0.8);
      if (len >= 4) return Math.round(base * 0.88);
      return base;
    };

    const bubbleSvg = `
      <svg class="kw-bubble-svg" viewBox="0 0 420 256" role="img" aria-label="${esc(title)} 버블 인포그래픽">
        <circle cx="152" cy="130" r="106" class="kw-bubble-ring" />
        <circle cx="296" cy="94" r="70" class="kw-bubble-ring" />

        <g>
          <circle cx="152" cy="130" r="86" fill="${c1}" />
          <circle cx="152" cy="130" r="78" fill="none" stroke="rgba(255,255,255,0.24)" stroke-width="1.2" />
          <text x="152" y="94" text-anchor="middle" fill="rgba(255,255,255,0.85)" font-family="Playfair Display, Georgia, serif" font-size="13" font-weight="700" font-style="italic">NO. 01</text>
          <text x="152" y="136" text-anchor="middle" fill="#FFFFFF" font-family="Noto Serif KR, serif" font-size="${fontForLen(k1.keyword, 27)}" font-weight="900">#${esc(k1.keyword)}</text>
          <text x="152" y="166" text-anchor="middle" fill="rgba(255,255,255,0.9)" font-family="Pretendard, sans-serif" font-size="12.5" font-weight="700">${k1.count}건 · 비중 ${pct1}%</text>
        </g>

        <g>
          <circle cx="296" cy="92" r="61" fill="${c2}" />
          <circle cx="296" cy="92" r="54" fill="none" stroke="rgba(255,255,255,0.22)" stroke-width="1.2" />
          <text x="296" y="68" text-anchor="middle" fill="rgba(255,255,255,0.82)" font-family="Playfair Display, Georgia, serif" font-size="11.5" font-weight="700" font-style="italic">NO. 02</text>
          <text x="296" y="98" text-anchor="middle" fill="#FFFFFF" font-family="Noto Serif KR, serif" font-size="${fontForLen(k2.keyword, 20)}" font-weight="900">#${esc(k2.keyword)}</text>
          <text x="296" y="121" text-anchor="middle" fill="rgba(255,255,255,0.88)" font-family="Pretendard, sans-serif" font-size="11.5" font-weight="700">${k2.count}건 · ${pct2}%</text>
        </g>

        <g>
          <circle cx="294" cy="194" r="51" fill="${c3}" />
          <circle cx="294" cy="194" r="45" fill="none" stroke="rgba(255,255,255,0.22)" stroke-width="1.2" />
          <text x="294" y="174" text-anchor="middle" fill="rgba(255,255,255,0.82)" font-family="Playfair Display, Georgia, serif" font-size="11" font-weight="700" font-style="italic">NO. 03</text>
          <text x="294" y="200" text-anchor="middle" fill="#FFFFFF" font-family="Noto Serif KR, serif" font-size="${fontForLen(k3.keyword, 17)}" font-weight="900">#${esc(k3.keyword)}</text>
          <text x="294" y="220" text-anchor="middle" fill="rgba(255,255,255,0.88)" font-family="Pretendard, sans-serif" font-size="11" font-weight="700">${k3.count}건 · ${pct3}%</text>
        </g>
      </svg>`;

    const barsHtml = top3
      .map((kw, idx) => {
        const rank = idx + 1;
        const barWidth = Math.max(24, Math.round(((kw.score || kw.count || 1) / maxScore) * 100));
        const outlets = (kw.sources || [])
          .map((s) => `<span class="kw-outlet-pill">${esc(s)}</span>`)
          .join('');
        return `
          <div class="kw-bar-item">
            <div class="kw-bar-head">
              <div class="kw-bar-left">
                <span class="kw-bar-rank kw-bar-rank--${rank}">0${rank}</span>
                <span class="kw-bar-word">#${esc(kw.keyword)}</span>
              </div>
              <span class="kw-bar-metric">${kw.count}건 등장 · ${kw.sourceCount}개 매체</span>
            </div>
            <div class="kw-bar-track" aria-hidden="true">
              <div class="kw-bar-fill kw-bar-fill--${rank}" style="width: ${barWidth}%"></div>
            </div>
            <div class="kw-outlet-row">${outlets}</div>
          </div>`;
      })
      .join('');

    return `
      <div class="tab-infographic-wrap">
        <div class="section-header">
          <div>
            <span class="section-kicker ${isEco ? 'section-kicker--economy' : ''}">${esc(kicker)}</span>
            <h2 class="section-title">${esc(title)}</h2>
          </div>
          <div class="section-meta">${esc(metaText)}</div>
        </div>

        <div class="kw-infographic ${isEco ? 'kw-infographic--economy' : ''}">
          <div class="kw-infographic__grid">
            <div class="kw-infographic__visual">${bubbleSvg}</div>
            <div class="kw-infographic__bars">${barsHtml}</div>
          </div>
          <div class="kw-infographic__footer">
            <span class="kw-insight-badge ${isEco ? 'kw-insight-badge--economy' : ''}">${esc(badgeText)}</span>
            <span>${esc(insightText)}</span>
          </div>
        </div>
      </div>`;
  }

  function buildMediaBlock(article, rankLabel) {
    if (article.image) {
      return `<img src="${esc(article.image)}" alt="${esc(article.title)}" loading="lazy" onerror="this.parentElement.innerHTML=window.__renderTypoCover('${esc(article.sourceId)}','${esc(article.sourceName)}','${esc(article.categoryLabel || '')}','${esc(rankLabel)}')" />`;
    }
    return renderTypoCoverHtml(article.sourceId, article.sourceName, article.categoryLabel || '', rankLabel);
  }

  function renderTypoCoverHtml(sourceId, sourceName, topicLabel, rankLabel) {
    const cls = `typo-cover typo-cover--${sourceId || 'google'}`;
    return `
      <div class="${cls}">
        <span class="typo-cover__kicker">${esc(sourceName)} · ${esc(topicLabel || 'DAILY BRIEF')}</span>
        <div class="typo-cover__quote">${esc(sourceName)} 오늘의 에디토리얼 브리핑</div>
        <span class="typo-cover__big">${esc(rankLabel || '10')}</span>
      </div>`;
  }
  window.__renderTypoCover = renderTypoCoverHtml;

  function renderCategoryBadge(article) {
    const isEco = article.category === 'economy';
    const label = article.categoryLabel || (isEco ? '경제' : '사회');
    return `<span class="cat-badge ${isEco ? 'cat-badge--economy' : 'cat-badge--general'}">${esc(label)}</span>`;
  }

  function renderCoverStory(article) {
    const saved = isBookmarked(article);
    const kwHtml = (article.keywords || [])
      .map((k) => `<span class="kw-tag">#${esc(k)}</span>`)
      .join('');

    return `
      <article class="cover-story">
        <div class="cover-story__body">
          <div>
            <div class="cover-story__top">
              <div class="cover-rank">
                <span class="rank-num">01</span>
                <span class="cover-label">COVER STORY · TOP PICK</span>
              </div>
              <span class="time-label">${esc(article.relativeTime || article.publishedAt)}</span>
            </div>

            <div class="meta-left" style="margin: 12px 0 10px;">
              ${renderCategoryBadge(article)}
              <span class="source-pill source-pill--${esc(article.sourceId)}">${esc(article.sourceName)}</span>
              ${article.subSource && article.subSource !== article.sourceName ? `<span class="sub-source">${esc(article.subSource)}</span>` : ''}
            </div>

            <h2 class="cover-story__title">
              <a href="${esc(article.url)}" target="_blank" rel="noopener noreferrer">${esc(article.title)}</a>
            </h2>
          </div>

          <div class="article-card__summary">
            <span class="article-card__summary-label">핵심 요약</span>
            ${esc(article.summary)}
          </div>

          <div>
            <div class="kw-tags" style="margin-bottom: 14px;">${kwHtml}</div>
            <div style="display:flex; align-items:center; justify-content:space-between; gap:10px; flex-wrap:wrap;">
              <a class="read-link read-link--primary" href="${esc(article.url)}" target="_blank" rel="noopener noreferrer">
                <span>원문 기사 읽기</span>
                ${ICONS.external}
              </a>
              <button type="button" class="bookmark-btn ${saved ? 'is-saved' : ''}" data-bookmark-id="${esc(article.id)}">
                ${saved ? ICONS.bookmarkSaved : ICONS.bookmark}
                <span>${saved ? '스크랩됨' : '스크랩'}</span>
              </button>
            </div>
          </div>
        </div>

        <a class="cover-story__media" href="${esc(article.url)}" target="_blank" rel="noopener noreferrer" aria-label="커버 기사 원문 보기">
          ${buildMediaBlock(article, '01')}
        </a>
      </article>`;
  }

  function renderArticleCard(article, displayRank, showMedia = true) {
    const saved = isBookmarked(article);
    const rankStr = displayRank ? String(displayRank).padStart(2, '0') : '';
    const kwHtml = (article.keywords || [])
      .map((k) => `<span class="kw-tag">#${esc(k)}</span>`)
      .join('');

    return `
      <article class="article-card">
        <div>
          ${
            showMedia
              ? `<a class="article-card__media" href="${esc(article.url)}" target="_blank" rel="noopener noreferrer" style="display:block;">
                   ${buildMediaBlock(article, rankStr || 'NEWS')}
                 </a>`
              : ''
          }
          <div class="article-card__body">
            <div class="card-meta-row">
              <div class="meta-left">
                ${rankStr ? `<span class="rank-num rank-num--sm">${rankStr}</span>` : ''}
                ${renderCategoryBadge(article)}
                <span class="source-pill source-pill--${esc(article.sourceId)}">${esc(article.sourceName)}</span>
              </div>
              <span class="time-label">${esc(article.relativeTime || '')}</span>
            </div>

            <h3 class="article-card__title">
              <a href="${esc(article.url)}" target="_blank" rel="noopener noreferrer">${esc(article.title)}</a>
            </h3>

            <div class="article-card__summary">
              <span class="article-card__summary-label">요약 브리핑</span>
              ${esc(article.summary)}
            </div>

            <div class="kw-tags">${kwHtml}</div>
          </div>
        </div>

        <div class="card-actions">
          <a class="read-link" href="${esc(article.url)}" target="_blank" rel="noopener noreferrer">
            <span>원문 기사</span>
            ${ICONS.external}
          </a>
          <button type="button" class="bookmark-btn ${saved ? 'is-saved' : ''}" data-bookmark-id="${esc(article.id)}">
            ${saved ? ICONS.bookmarkSaved : ICONS.bookmark}
            <span>${saved ? '저장됨' : '스크랩'}</span>
          </button>
        </div>
      </article>`;
  }

  function renderHeadlineList(articles) {
    const rows = articles
      .map((article, idx) => {
        const saved = isBookmarked(article);
        const isOpen = state.openRows.has(article.id);
        const rankStr = String(idx + 1).padStart(2, '0');
        const kwHtml = (article.keywords || [])
          .map((k) => `<span class="kw-tag">#${esc(k)}</span>`)
          .join('');
        return `
          <article class="headline-row ${isOpen ? 'is-open' : ''}" data-row-id="${esc(article.id)}">
            <div class="headline-trigger" role="button" tabindex="0" aria-expanded="${isOpen ? 'true' : 'false'}" data-accordion-toggle="${esc(article.id)}">
              <div class="headline-main">
                <div class="headline-meta">
                  <span class="headline-num">${rankStr}</span>
                  ${renderCategoryBadge(article)}
                  <span class="source-pill source-pill--${esc(article.sourceId)}">${esc(article.sourceName)}</span>
                  <span class="time-label">${esc(article.relativeTime || '')}</span>
                </div>
                <h3 class="headline-title">${esc(article.title)}</h3>
              </div>
              <div class="headline-controls">
                <button type="button" class="row-icon-btn ${saved ? 'is-saved' : ''}" data-bookmark-id="${esc(article.id)}" aria-label="${saved ? '스크랩 해제' : '스크랩 저장'}" title="${saved ? '스크랩 해제' : '스크랩'}">
                  ${saved ? ICONS.bookmarkSaved : ICONS.bookmark}
                </button>
                <span class="headline-chevron" aria-hidden="true">${ICONS.chevronDown}</span>
              </div>
            </div>
            <div class="headline-panel">
              <div class="headline-panel__inner">
                <div class="headline-panel__content">
                  <p class="headline-summary">
                    <span class="article-card__summary-label">핵심 요약</span>
                    ${esc(article.summary)}
                  </p>
                  <div class="headline-panel__foot">
                    <div class="kw-tags" style="margin:0; padding:0;">${kwHtml}</div>
                    <a class="read-link read-link--primary" href="${esc(article.url)}" target="_blank" rel="noopener noreferrer">
                      <span>원문 보기</span>
                      ${ICONS.external}
                    </a>
                  </div>
                </div>
              </div>
            </div>
          </article>`;
      })
      .join('');
    return `<div class="headline-list">${rows}</div>`;
  }

  function renderOutletBar(outlets, articles, activeId, attrName, primaryIds, ariaLabel) {
    const chips = outlets
      .map((o) => {
        let cnt = 0;
        if (o.id === 'all') {
          cnt = articles.length;
        } else if (o.id === 'other') {
          cnt = articles.filter((a) => !primaryIds.includes(a.sourceId)).length;
        } else {
          cnt = articles.filter((a) => a.sourceId === o.id).length;
        }
        // Hide 'other' chip if count is 0 to keep bar tidy
        if (o.id === 'other' && cnt === 0) return '';
        const activeCls = activeId === o.id ? 'is-active' : '';
        return `
          <button type="button" class="outlet-chip ${activeCls}" ${attrName}="${o.id}">
            ${esc(o.label)}<span class="outlet-chip__cnt">${cnt}</span>
          </button>`;
      })
      .join('');
    return `<div class="general-source-bar" role="group" aria-label="${esc(ariaLabel)}">${chips}</div>`;
  }

  function renderMagazine() {
    if (!state.data) return;
    const { meta, topKeywords, economyTopKeywords, top10, articles } = state.data;

    // 1. 오늘의 Top 10 탭 (9대 매체 통합 키워드 TOP 3 인포그래픽 + Top 10 조판)
    if (state.activeTab === 'top10') {
      const list = top10 || [];
      const top3Names = (topKeywords || []).slice(0, 3).map((k) => k.keyword).join(' · ');
      const infoHtml = buildInfographicHtml({
        keywords: topKeywords || [],
        variant: 'all',
        kicker: "TODAY'S KEYWORD INFOGRAPHIC",
        title: '오늘 가장 많이 등장한 키워드 TOP 3',
        metaText: `중복 제거 전체 ${meta.totalCollected || articles.length}건 분석`,
        badgeText: 'DAILY PULSE',
        insightText: `오늘 수집된 전체 ${meta.totalCollected || articles.length}건 중 '${top3Names}' 키워드가 핵심 뉴스 흐름을 주도하고 있습니다.`
      });

      if (!list.length) {
        el.magazineStage.innerHTML = infoHtml + `<div class="empty-state"><h3>표시할 Top 10 기사가 없습니다</h3></div>`;
        return;
      }

      const cover = list[0];
      const leadPair = list.slice(1, 3);
      const rest = list.slice(3, 10);

      let html = infoHtml + renderCoverStory(cover);
      if (leadPair.length) {
        html += `<div class="spread-divider">LEAD BRIEFING · 02 — 03</div>`;
        html += `<div class="mag-grid-2-lead">${leadPair.map((art, i) => renderArticleCard(art, i + 2, true)).join('')}</div>`;
      }
      if (rest.length) {
        html += `<div class="spread-divider">TODAY'S ESSENTIAL · 04 — 10</div>`;
        html += `<div class="mag-grid-2">${rest.map((art, i) => renderArticleCard(art, i + 4, false)).join('')}</div>`;
      }
      el.magazineStage.innerHTML = html;
      return;
    }

    // 2. 경제 탭 (경제 전용 키워드 TOP 3 인포그래픽 + 매체 칩 + 썸네일 없는 고밀도 아코디언 리스트)
    if (state.activeTab === 'economy') {
      const ecoAll = (articles || [])
        .filter((a) => a.category === 'economy')
        .sort((a, b) => (b.editorialScore || 0) - (a.editorialScore || 0));

      const ecoKws = economyTopKeywords && economyTopKeywords.length ? economyTopKeywords : topKeywords || [];
      const ecoBrief =
        meta.economyBrief ||
        `오늘 선별된 경제 ${ecoAll.length}건의 핵심 시황 및 산업 키워드 요약입니다.`;

      const infoHtml = buildInfographicHtml({
        keywords: ecoKws,
        variant: 'economy',
        kicker: 'ECONOMY & MARKET PULSE',
        title: '경제 핵심 키워드 TOP 3',
        metaText: `금융·증시·산업·테크·부동산·통상 ${ecoAll.length}건 분석`,
        badgeText: '한 줄 시황',
        insightText: ecoBrief
      });

      const visibleEco =
        state.economySource === 'all'
          ? ecoAll
          : state.economySource === 'other'
          ? ecoAll.filter((a) => !ECO_PAPER_IDS.includes(a.sourceId))
          : ecoAll.filter((a) => a.sourceId === state.economySource);

      let html = infoHtml;
      html += renderOutletBar(
        ECONOMY_OUTLETS,
        ecoAll,
        state.economySource,
        'data-economy-source',
        ECO_PAPER_IDS,
        '경제 매체별 보기'
      );

      if (!visibleEco.length) {
        html += `<div class="empty-state"><h3>선택한 매체의 경제 기사가 없습니다</h3><p>다른 매체 칩이나 '전체'를 선택해 보세요.</p></div>`;
      } else {
        html += `<div class="spread-divider">ECONOMY & MARKET HEADLINES · ${visibleEco.length}건 · 제목을 누르면 요약이 펼쳐집니다</div>`;
        html += renderHeadlineList(visibleEco);
      }
      el.magazineStage.innerHTML = html;
      return;
    }

    // 3. 종합 뉴스 탭 (정치·사회·생활·문화·국제·스포츠 등 비경제 기사만 + 매체 칩 + 썸네일 없는 고밀도 아코디언 리스트)
    if (state.activeTab === 'general') {
      const generalAll = (articles || [])
        .filter((a) => a.category === 'general')
        .sort((a, b) => (b.editorialScore || 0) - (a.editorialScore || 0));

      const visible =
        state.generalSource === 'all'
          ? generalAll
          : state.generalSource === 'other'
          ? generalAll.filter((a) => !GEN_PAPER_IDS.includes(a.sourceId))
          : generalAll.filter((a) => a.sourceId === state.generalSource);

      let html = `
        <div class="section-header">
          <div>
            <span class="section-kicker">GENERAL NEWS DESK</span>
            <h2 class="section-title">종합 뉴스 — 정치·사회 · 생활·문화</h2>
          </div>
          <div class="section-meta">경제와 중복 없는 ${generalAll.length}건</div>
        </div>`;
      html += renderOutletBar(
        GENERAL_OUTLETS,
        generalAll,
        state.generalSource,
        'data-general-source',
        GEN_PAPER_IDS,
        '종합 뉴스 매체별 보기'
      );

      if (!visible.length) {
        html += `<div class="empty-state"><h3>선택한 매체의 종합 뉴스 기사가 없습니다</h3><p>다른 매체 칩이나 '전체'를 선택해 보세요.</p></div>`;
      } else {
        html += `<div class="spread-divider">GENERAL HEADLINES · ${visible.length}건 · 제목을 누르면 요약이 펼쳐집니다</div>`;
        html += renderHeadlineList(visible);
      }
      el.magazineStage.innerHTML = html;
      return;
    }

    // 4. 스크랩 탭 (깔끔한 고밀도 아코디언 리스트)
    const savedList = [...state.bookmarks];
    if (!savedList.length) {
      el.magazineStage.innerHTML = `
        <div class="empty-state">
          <h3>아직 스크랩한 기사가 없습니다</h3>
          <p>마음에 드는 기사 항목의 스크랩 아이콘을 눌러 나만의 아카이브에 저장해 보세요.</p>
        </div>`;
      return;
    }
    el.magazineStage.innerHTML =
      `<div class="spread-divider">SCRAPBOOK · 저장된 기사 ${savedList.length}건</div>` +
      renderHeadlineList(savedList);
  }

  // ---------- Event Binding ----------
  function setActiveTab(tab) {
    state.activeTab = tab;
    if (tab !== 'general') state.generalSource = 'all';
    if (tab !== 'economy') state.economySource = 'all';
    document.querySelectorAll('.mag-tab, .mb-nav-btn').forEach((btn) => {
      const active = btn.dataset.tab === tab;
      btn.classList.toggle('is-active', active);
      if (btn.hasAttribute('aria-selected')) btn.setAttribute('aria-selected', String(active));
    });
    renderMagazine();
    window.scrollTo({ top: 0, behavior: 'smooth' });
  }

  function findArticleById(id) {
    if (state.data) {
      const found =
        (state.data.articles || []).find((a) => a.id === id) ||
        (state.data.top10 || []).find((a) => a.id === id);
      if (found) return found;
    }
    return state.bookmarks.find((b) => b.id === id) || null;
  }

  function bindEvents() {
    document.querySelectorAll('.mag-tab, .mb-nav-btn').forEach((btn) => {
      btn.addEventListener('click', () => setActiveTab(btn.dataset.tab));
    });

    // Delegated clicks inside magazineStage: bookmark, accordion toggle & tab outlet chips
    el.magazineStage.addEventListener('click', (e) => {
      const genBtn = e.target.closest('[data-general-source]');
      if (genBtn) {
        state.generalSource = genBtn.dataset.generalSource;
        renderMagazine();
        return;
      }
      const ecoBtn = e.target.closest('[data-economy-source]');
      if (ecoBtn) {
        state.economySource = ecoBtn.dataset.economySource;
        renderMagazine();
        return;
      }
      const bm = e.target.closest('[data-bookmark-id]');
      if (bm) {
        e.stopPropagation();
        const art = findArticleById(bm.dataset.bookmarkId);
        if (art) toggleBookmark(art);
        return;
      }
      const acc = e.target.closest('[data-accordion-toggle]');
      if (acc) {
        const row = acc.closest('.headline-row');
        if (row) {
          const rowId = acc.dataset.accordionToggle;
          const opening = !row.classList.contains('is-open');
          row.classList.toggle('is-open', opening);
          acc.setAttribute('aria-expanded', String(opening));
          if (opening) state.openRows.add(rowId);
          else state.openRows.delete(rowId);
        }
      }
    });

    // Keyboard accessibility (Enter / Space) for accordion triggers
    el.magazineStage.addEventListener('keydown', (e) => {
      if (e.key !== 'Enter' && e.key !== ' ') return;
      const acc = e.target.closest('[data-accordion-toggle]');
      if (!acc) return;
      if (e.target.closest('[data-bookmark-id]')) return;
      e.preventDefault();
      acc.click();
    });

    // Scroll to Top floating button visibility & smooth scroll
    if (el.scrollTopBtn) {
      const updateScrollTopBtn = () => {
        el.scrollTopBtn.classList.toggle('is-visible', window.scrollY >= 300);
      };
      window.addEventListener('scroll', updateScrollTopBtn, { passive: true });
      updateScrollTopBtn();
      el.scrollTopBtn.addEventListener('click', () => {
        window.scrollTo({ top: 0, behavior: 'smooth' });
      });
    }

    // Archive selector
    el.archiveSelect.addEventListener('change', (e) => {
      loadNewsData(e.target.value);
    });

    // Theme toggle
    el.themeToggle.addEventListener('click', () => {
      const cur = document.documentElement.getAttribute('data-theme') || 'light';
      applyTheme(cur === 'dark' ? 'light' : 'dark');
    });

    // Live Refresh
    el.refreshBtn.addEventListener('click', async () => {
      if (el.refreshBtn.classList.contains('is-loading')) return;
      el.refreshBtn.classList.add('is-loading');
      if (!isLocalServerHost()) {
        showToast('최신 뉴스 데이터를 확인하고 있습니다...');
        try {
          await loadNewsData('data/latest.json');
          await loadArchiveList();
          showToast('최신 배포 데이터를 불러왔습니다. (매일 자동 업데이트)');
        } finally {
          el.refreshBtn.classList.remove('is-loading');
        }
        return;
      }
      showToast('최신 뉴스를 수집하고 중복 기사를 정리하고 있습니다 (약 25초 소요)...');
      try {
        const res = await fetch('/api/refresh', { method: 'POST' });
        if (!res.ok) throw new Error('서버 응답 오류');
        await loadNewsData('data/latest.json');
        await loadArchiveList();
        showToast('오늘의 뉴스 Top 10 & 탭별 키워드 업데이트 완료!');
      } catch {
        await loadNewsData('data/latest.json');
        showToast('로컬 서버(실행하기.bat)로 실행하면 버튼으로 실시간 수집이 가능합니다.');
      } finally {
        el.refreshBtn.classList.remove('is-loading');
      }
    });

    // Install Guide Modal
    el.installGuideBtn.addEventListener('click', () => {
      el.installModal.hidden = false;
      fetchServerInfo();
    });
    el.closeInstallModal.addEventListener('click', () => {
      el.installModal.hidden = true;
    });
    el.installModal.addEventListener('click', (e) => {
      if (e.target === el.installModal) el.installModal.hidden = true;
    });

    el.copyLanUrlBtn.addEventListener('click', async () => {
      try {
        await navigator.clipboard.writeText(el.lanUrlDisplay.textContent);
        showToast('주소를 복사했습니다.');
      } catch {
        showToast('주소를 직접 선택해 복사해 주세요.');
      }
    });

    // Native PWA install prompt
    window.addEventListener('beforeinstallprompt', (e) => {
      e.preventDefault();
      state.deferredInstallPrompt = e;
      el.nativeInstallBox.hidden = false;
    });

    el.triggerPwaInstall.addEventListener('click', async () => {
      if (!state.deferredInstallPrompt) return;
      state.deferredInstallPrompt.prompt();
      const { outcome } = await state.deferredInstallPrompt.userChoice;
      if (outcome === 'accepted') {
        showToast('앱 설치가 완료되었습니다.');
        el.installModal.hidden = true;
      }
      state.deferredInstallPrompt = null;
      el.nativeInstallBox.hidden = true;
    });
  }

  function registerServiceWorker() {
    if ('serviceWorker' in navigator && window.location.protocol.startsWith('http')) {
      navigator.serviceWorker.register('./sw.js').then((reg) => {
        reg.update().catch(() => {});
      }).catch(() => {});
    }
  }

  // Auto-refresh when returning to the PWA/tab (e.g. next morning from background)
  function bindAutoResumeRefresh() {
    const MIN_REFRESH_GAP_MS = 5 * 60 * 1000;
    const maybeRefreshLatest = () => {
      const val = el.archiveSelect ? el.archiveSelect.value : 'latest';
      const viewingLatest = val === 'latest' || val === 'data/latest.json';
      if (!viewingLatest) return;
      if (Date.now() - state.lastFetchedAt < MIN_REFRESH_GAP_MS) return;
      loadNewsData('data/latest.json').then(() => loadArchiveList());
    };

    document.addEventListener('visibilitychange', () => {
      if (document.visibilityState === 'visible') {
        maybeRefreshLatest();
      }
    });
    window.addEventListener('pageshow', (e) => {
      if (e.persisted) maybeRefreshLatest();
    });
  }

  // ---------- Init ----------
  initTheme();
  bindEvents();
  bindAutoResumeRefresh();
  registerServiceWorker();
  loadNewsData('data/latest.json').then(() => {
    loadArchiveList();
  });
})();
