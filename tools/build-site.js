#!/usr/bin/env node
/**
 * Genera il sito statico dello store dentro docs/.
 * Nessuna dipendenza esterna: basta Node (testato su Node 14+).
 *
 *   node tools/build-site.js
 */
'use strict';

const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');
const APPS_DIR = path.join(ROOT, 'apps');
const OUT_DIR = path.join(ROOT, 'docs');

/* ---------------------------------------------------------------- utilita */

function readJson(file) {
  return JSON.parse(fs.readFileSync(file, 'utf8'));
}

function mkdirp(dir) {
  fs.mkdirSync(dir, { recursive: true });
}

function write(file, content) {
  mkdirp(path.dirname(file));
  fs.writeFileSync(file, content, 'utf8');
}

function esc(value) {
  return String(value == null ? '' : value)
    .split('&').join('&amp;')
    .split('<').join('&lt;')
    .split('>').join('&gt;')
    .split('"').join('&quot;');
}

function formatSize(bytes) {
  if (!bytes || isNaN(bytes)) return '-';
  const mb = bytes / (1024 * 1024);
  if (mb >= 1) return mb.toFixed(1).replace('.', ',') + ' MB';
  return Math.round(bytes / 1024) + ' kB';
}

function formatDate(iso) {
  if (!iso) return '';
  const parts = String(iso).slice(0, 10).split('-');
  if (parts.length !== 3) return iso;
  return parts[2] + '/' + parts[1] + '/' + parts[0];
}

/** Markdown minimo: paragrafi e elenchi puntati. */
function richText(text) {
  if (!text) return '';
  return String(text)
    .split(/\n\s*\n/)
    .map(function (block) {
      const lines = block.split('\n').filter(function (l) { return l.trim() !== ''; });
      if (lines.length && lines.every(function (l) { return /^\s*[-*]\s+/.test(l); })) {
        const items = lines.map(function (l) {
          return '<li>' + esc(l.replace(/^\s*[-*]\s+/, '')) + '</li>';
        }).join('');
        return '<ul>' + items + '</ul>';
      }
      return '<p>' + lines.map(esc).join('<br>') + '</p>';
    })
    .join('\n');
}

function page(opts) {
  return '<!DOCTYPE html>\n' +
    '<html lang="it">\n<head>\n' +
    '<meta charset="utf-8">\n' +
    '<meta name="viewport" content="width=device-width, initial-scale=1">\n' +
    '<title>' + esc(opts.title) + '</title>\n' +
    '<meta name="description" content="' + esc(opts.description || '') + '">\n' +
    '<meta name="color-scheme" content="light dark">\n' +
    '<link rel="icon" href="' + opts.base + 'favicon.svg">\n' +
    '<link rel="stylesheet" href="' + opts.base + 'style.css">\n' +
    '</head>\n<body>\n<div class="wrap">\n' + opts.body + '\n</div>\n</body>\n</html>\n';
}

/* ------------------------------------------------------------ lettura app */

function loadApps() {
  if (!fs.existsSync(APPS_DIR)) return [];
  return fs.readdirSync(APPS_DIR)
    .filter(function (name) {
      return fs.statSync(path.join(APPS_DIR, name)).isDirectory() &&
        fs.existsSync(path.join(APPS_DIR, name, 'app.json'));
    })
    .map(function (name) {
      const dir = path.join(APPS_DIR, name);
      const app = readJson(path.join(dir, 'app.json'));
      app._dir = dir;
      app.packageName = app.packageName || name;
      app.releases = (app.releases || []).slice().sort(function (a, b) {
        return (b.versionCode || 0) - (a.versionCode || 0);
      });
      return app;
    })
    .map(function (app) {
      if (!app.releases.length) {
        console.warn('  . ' + app.packageName + ': nessuna versione pubblicata');
      }
      return app;
    })
    .sort(function (a, b) { return String(a.name).localeCompare(String(b.name), 'it'); });
}

function checkApp(app) {
  const latest = app.releases[0];
  if (!latest) return;
  if (!latest.apk || latest.apk.indexOf('UTENTE') !== -1) {
    console.warn('  ! ' + app.packageName + ': il link dell\'APK sembra un segnaposto');
  }
  if (!latest.sha256 || /^0+$/.test(latest.sha256)) {
    console.warn('  ! ' + app.packageName + ': sha256 mancante o segnaposto');
  }
}

/* ------------------------------------------------------------- rendering  */

function renderIndex(cfg, apps) {
  const items = apps.map(function (app) {
    const latest = app.releases[0];
    const label = latest ? latest.versionName : 'in arrivo';
    return '<li><a href="app/' + esc(app.packageName) + '/">' +
      '<img src="app/' + esc(app.packageName) + '/' + esc(app.icon || 'icon.svg') + '" alt="" width="52" height="52">' +
      '<span><span class="app-name">' + esc(app.name) + '</span><br>' +
      '<span class="app-sum">' + esc(app.summary || '') + '</span></span>' +
      '<span class="app-ver">' + esc(label) + '</span>' +
      '</a></li>';
  }).join('\n');

  const body =
    '<header class="site">\n<h1>' + esc(cfg.storeName) + '</h1>\n<p>' + esc(cfg.tagline || '') + '</p>\n</header>\n' +
    '<ul class="apps">\n' + items + '\n</ul>\n' +
    '<h2>Come restare aggiornati</h2>\n' +
    '<p>Il modo più comodo è installare <a href="https://github.com/ImranR98/Obtainium">Obtainium</a> ' +
    'e aggiungere questo store una volta sola: controllerà da solo se ci sono nuove versioni.</p>\n' +
    '<div class="notice">Istruzioni passo passo nella pagina di ogni app, sotto "Aggiornamenti automatici".</div>\n' +
    footer(cfg);
  return page({ title: cfg.storeName, description: cfg.tagline, base: '', body: body });
}

function renderApp(cfg, app) {
  const latest = app.releases[0] || null;
  const base = '../../';
  const icon = esc(app.icon || 'icon.svg');

  const shots = (app.screenshots || []).length
    ? '<div class="shots">' + app.screenshots.map(function (s) {
        return '<img src="' + esc(path.basename(s)) + '" alt="Schermata di ' + esc(app.name) + '" loading="lazy">';
      }).join('') + '</div>'
    : '';

  const permissions = (app.permissions || []).length
    ? '<dt>Permessi</dt><dd>' + app.permissions.map(function (p) {
        return '<code>' + esc(p) + '</code>';
      }).join(' ') + '</dd>'
    : '';

  const source = app.sourceUrl
    ? '<dt>Codice sorgente</dt><dd><a href="' + esc(app.sourceUrl) + '">' + esc(app.sourceUrl) + '</a></dd>'
    : '';

  const actions = latest
    ? '<div class="actions">\n' +
      '<a class="btn" href="' + esc(latest.apk) + '">Scarica ' + esc(app.name) + ' ' + esc(latest.versionName) + '</a>\n' +
      '<a class="btn secondary" href="#aggiornamenti">Aggiornamenti automatici</a>\n</div>\n'
    : '<div class="notice">Nessuna versione pubblicata per ora. Il link di download comparirà qui dopo il primo rilascio.</div>\n';

  const versionRows = latest
    ? '<dt>Versione</dt><dd>' + esc(latest.versionName) + ' (' + esc(latest.versionCode) + ')</dd>\n' +
      '<dt>Pubblicata il</dt><dd>' + esc(formatDate(latest.date)) + '</dd>\n' +
      '<dt>Dimensione</dt><dd>' + esc(formatSize(latest.size)) + '</dd>\n'
    : '';

  const shaRow = latest
    ? '<dt>SHA-256</dt><dd><code>' + esc(latest.sha256 || '-') + '</code></dd>\n'
    : '';

  const obtainiumUrl = cfg.siteUrl
    ? cfg.siteUrl.replace(/\/$/, '') + '/app/' + app.packageName + '/'
    : '';

  const updates = latest
    ? '<h2 id="aggiornamenti">Aggiornamenti automatici</h2>\n' +
      '<p>Installa <a href="https://github.com/ImranR98/Obtainium">Obtainium</a>, premi <em>Aggiungi app</em> e incolla questo indirizzo:</p>\n' +
      '<p><code>' + esc(obtainiumUrl || 'configura siteUrl in store.config.json') + '</code></p>\n' +
      '<p>Obtainium controllerà questa pagina e avviserà quando esce una nuova versione.</p>\n'
    : '';

  const history = latest
    ? '<h2>Versioni</h2>\n' + app.releases.map(function (r) {
        return '<div class="release">\n<div class="release-head"><strong>' + esc(r.versionName) +
          '</strong><span>' + esc(formatDate(r.date)) + ' &middot; versionCode ' + esc(r.versionCode) + '</span></div>\n' +
          richText(r.changelog) + '\n' +
          '<p><a href="' + esc(r.apk) + '">Scarica questa versione</a> (' + esc(formatSize(r.size)) + ')</p>\n</div>';
      }).join('\n') + '\n'
    : '';

  const body =
    '<a class="back" href="' + base + '">&larr; ' + esc(cfg.storeName) + '</a>\n' +
    '<div class="hero">\n<img src="' + icon + '" alt="" width="76" height="76">\n' +
    '<div><h1>' + esc(app.name) + '</h1><p>' + esc(app.summary || '') + '</p></div>\n</div>\n' +
    actions + shots +
    richText(app.description) + '\n' +
    '<div class="meta"><dl>\n' + versionRows +
    '<dt>Android minimo</dt><dd>API ' + esc(app.minSdk || '-') + '</dd>\n' +
    '<dt>Package</dt><dd><code>' + esc(app.packageName) + '</code></dd>\n' +
    permissions + source + shaRow +
    '</dl></div>\n' + updates + history +
    footer(cfg);

  return page({ title: app.name + ' - ' + cfg.storeName, description: app.summary, base: base, body: body });
}

function footer(cfg) {
  const contact = cfg.contact
    ? ' Scrivimi a <a href="mailto:' + esc(cfg.contact) + '">' + esc(cfg.contact) + '</a>.'
    : '';
  return '<footer class="site"><p>' + esc(cfg.footerNote || '') + contact + '</p></footer>';
}

/* ----------------------------------------------------------------- output */

function copyAssets(app, outDir) {
  const iconName = app.icon || 'icon.svg';
  const iconSrc = path.join(app._dir, iconName);
  if (fs.existsSync(iconSrc)) {
    fs.copyFileSync(iconSrc, path.join(outDir, path.basename(iconName)));
  } else {
    console.warn('  ! ' + app.packageName + ': icona ' + iconName + ' non trovata');
  }
  (app.screenshots || []).forEach(function (shot) {
    const src = path.join(app._dir, shot);
    if (fs.existsSync(src)) {
      fs.copyFileSync(src, path.join(outDir, path.basename(shot)));
    } else {
      console.warn('  ! ' + app.packageName + ': screenshot ' + shot + ' non trovato');
    }
  });
}

function publicApp(cfg, app) {
  const latest = app.releases[0] || {};
  const siteUrl = (cfg.siteUrl || '').replace(/\/$/, '');
  return {
    packageName: app.packageName,
    name: app.name,
    summary: app.summary || '',
    category: app.category || '',
    minSdk: app.minSdk || null,
    page: siteUrl ? siteUrl + '/app/' + app.packageName + '/' : '',
    icon: siteUrl ? siteUrl + '/app/' + app.packageName + '/' + path.basename(app.icon || 'icon.svg') : '',
    versionName: latest.versionName,
    versionCode: latest.versionCode,
    date: latest.date,
    size: latest.size,
    sha256: latest.sha256,
    apk: latest.apk,
    changelog: latest.changelog || ''
  };
}

function main() {
  const cfg = readJson(path.join(ROOT, 'store.config.json'));
  const apps = loadApps();

  if (fs.existsSync(OUT_DIR)) {
    (fs.rmSync || fs.rmdirSync)(OUT_DIR, { recursive: true, force: true });
  }
  mkdirp(OUT_DIR);

  fs.copyFileSync(path.join(ROOT, 'site', 'style.css'), path.join(OUT_DIR, 'style.css'));
  write(path.join(OUT_DIR, '.nojekyll'), '');
  write(path.join(OUT_DIR, 'favicon.svg'),
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32">' +
    '<rect width="32" height="32" rx="7" fill="#2f6f4e"/>' +
    '<path d="M10 20l5-9 5 9z" fill="#eaf6ee"/></svg>\n');

  write(path.join(OUT_DIR, 'index.html'), renderIndex(cfg, apps));

  const index = { store: cfg.storeName, updated: new Date().toISOString().slice(0, 10), apps: [] };

  apps.forEach(function (app) {
    checkApp(app);
    const outDir = path.join(OUT_DIR, 'app', app.packageName);
    mkdirp(outDir);
    copyAssets(app, outDir);
    write(path.join(outDir, 'index.html'), renderApp(cfg, app));
    const info = publicApp(cfg, app);
    write(path.join(outDir, 'latest.json'), JSON.stringify(info, null, 2) + '\n');
    index.apps.push(info);
    console.log('  + ' + app.name + (app.releases[0] ? ' ' + app.releases[0].versionName : ' (nessuna versione)'));
  });

  write(path.join(OUT_DIR, 'apps.json'), JSON.stringify(index, null, 2) + '\n');
  console.log('\nSito generato in docs/ (' + apps.length + ' app).');
}

main();
