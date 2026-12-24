'use strict';
const $ = selector => document.querySelector(selector);
const invoke = (cmd, data) => window.__TAURI__.core.invoke(cmd, data);
const codes = ['ru','en','es','fr','de'];
const mac = navigator.platform.includes('Mac');
let language = codes.indexOf(localStorage.language || navigator.language.slice(0,2));
if (language < 0) language = 1;
const t = key => translations[key]?.[language] || key;
let theme = Number(localStorage.theme ?? (matchMedia('(prefers-color-scheme: dark)').matches ? 2 : 8));
let rows = [], selected, filter = 0, busy = false, stopping = false, failed = false, pending;
let detailRequest = 0, outcome;
const dialog = $('dialog');
const isSame = (a,b) => a && b && ['pid','host','port','start','name'].every(k => a[k] === b[k]);
function element(tag, text, css) {
  const e = document.createElement(tag);
  e.textContent = text;
  if (css) e.className = css;
  return e;
}
function notice(key = '') {
  $('#notice').hidden = !key;
  $('#notice').textContent = t(key);
}
function applyTheme(index) {
  theme = index;
  const [bg,accent,dark] = themes[index];
  const root = document.documentElement;
  root.classList.toggle('dark',dark);
  root.style.setProperty('--bg', bg);
  root.style.setProperty('--accent',accent);
  root.style.setProperty('--picked',accent + (dark ? '32' : '18'));
  root.style.setProperty('--tint',accent + '15');
  $('#themes').replaceChildren(...themes.map(([background,color],i) => {
    const b = element('button','',theme===i?'active':'');
    b.style.background = 'linear-gradient(135deg,'+background+' 50%,'+color+' 50%)';
    b.title = themeNames[language][i];
    b.onclick = () => {localStorage.theme = i; applyTheme(i); $('#themes').hidden = true};
    return b;
  }));
}
function localize() {
  document.documentElement.lang = codes[language];
  document.querySelectorAll('[data-t]').forEach(e => e.textContent = t(e.dataset.t));
  $('#q').placeholder = t('Порт, процесс, PID или адрес');
  for (const [id,key] of Object.entries({palette:'Тема',refresh:'Обновить',lang:'Язык',close:'Закрыть',auto:'Автообновление списка'})) {
    $('#'+id).title = t(key);
    $('#'+id).setAttribute('aria-label',t(key));
  }
  $('kbd').textContent = mac ? '⌘F' : 'Ctrl F';
  applyTheme(theme);
  draw();
}
function visible() {
  const query = $('#q').value.trim().toLowerCase();
  return rows.filter(r => {
    const local = r.host.startsWith('127.') || r.host === '[::1]' || r.host === '::1';
    return (!filter || (filter===1)===local) &&
      [r.port,r.name,r.pid,r.host].some(value => String(value).toLowerCase().includes(query));
  });
}
function draw() {
  const list = visible();
  $('#count').textContent = list.length;
  document.querySelectorAll('nav button').forEach((b,i) => b.classList.toggle('active',i===filter));
  const container = $('#rows');
  const scroll = container.scrollTop;
  const focused = container.contains(document.activeElement);
  container.replaceChildren(...list.map(r => {
    const b = element('button','','grid');
    b.classList.toggle('active',!!isSame(selected,r));
    b.tabIndex = -1;
    for (const v of [r.port,r.name,r.pid,r.host==='*'?t('Все интерфейсы'):r.host]) {
      const span = element('span',v);
      span.title = v;
      b.append(span);
    }
    b.onclick = () => choose(r);
    return b;
  }));
  if (!list.length) container.append(element('div', t(failed?'Ошибка чтения портов':busy?'Получаем данные…':rows.length?'Нет совпадений':'Нет активных TCP-портов.'),'empty'));
  container.scrollTop = scroll;
  if (focused) container.focus({preventScroll:true});
  card();
}
function choose(r) {
  if (stopping || dialog.open) return;
  selected = r;
  notice();
  draw();
  $('#rows').focus({preventScroll:true});
  $('#rows .active')?.scrollIntoView({block:'nearest'});
}
function copy(value,title,label = value) {
  const button = element('button',label,'copy');
  button.title = t(title);
  button.onclick = async () => {
    try {
      await navigator.clipboard.writeText(value);
    } catch {
      const input = element('textarea',value);
      document.body.append(input);
      input.select();
      const ok = document.execCommand('copy');
      input.remove();
      if (!ok) return;
    }
    button.textContent = '✓ ' + label;
    setTimeout(() => button.textContent = label, 900);
  };
  return button;
}
async function card() {
  const r = selected;
  const serial = ++detailRequest;
  $('aside').hidden = !r;
  if (!r) return;
  $('#name').textContent = $('#name').title = r.name;
  $('#port').textContent = ':' + r.port;
  $('#pid').replaceChildren(copy(String(r.pid),'Копировать PID','PID '+r.pid));
  $('#addresses').replaceChildren(...rows.filter(x => x.pid===r.pid && x.start===r.start)
    .map(x => copy(x.host+':'+x.port,'Копировать адрес')));
  $('#stop').disabled = failed || stopping || busy || r.start==='0' || r.pid<=1 ||
    rows.filter(x => x.port===r.port && x.host===r.host).length!==1;
  const path = $('#path');
  path.disabled = true;
  path.textContent = '…';
  path.title = '';
  $('#stats').replaceChildren();
  try {
    const info = await invoke('details',{row:r});
    if (serial!==detailRequest) return;
    path.textContent = info.path || '—';
    path.title = info.path || '';
    path.disabled = !info.path;
    path.onclick = () => invoke('reveal',{row:r}).catch(() => notice('Данные процесса недоступны'));
    const [cpu,rss,time,parent] = info.stats;
    [cpu+' %',(Number(rss)/1024).toFixed(1)+' MiB',time,parent].forEach((v,i) => {
      const box = element('div','');
      box.append(element('small',t(['Процессор','Память','Время работы','Родительский PID'][i])),element('code',v));
      $('#stats').append(box);
    });
  } catch {
    if (serial===detailRequest) path.textContent = t('Данные процесса недоступны');
  }
}
async function refresh() {
  if (busy || stopping || dialog.open) return;
  busy = true;
  $('#refresh').disabled = $('#stop').disabled = true;
  try {
    rows = await invoke('listeners');
    failed = false;
    if (selected && !rows.some(x=>isSame(x,selected))) {
      selected = null;
      notice('Список устарел. Обновите данные.');
    } else if (outcome) {
      const owners = rows.filter(x=>x.port===outcome.port);
      const result = !owners.length?'Порт свободен в текущем списке.':
        owners.some(x=>x.pid===outcome.pid && x.start===outcome.start)?'Процесс всё ещё слушает порт.':
        owners.some(x=>x.start==='0')?'Результат неизвестен. Обновите список.':'Порт слушает другой процесс.';
      notice(t('SIGTERM отправлен')+' · '+t(result));
      outcome = null;
    }
  } catch {
    rows = []; selected = null; failed = true;
    if (outcome) notice('Результат неизвестен. Обновите список.');
  } finally {
    busy = false;
    $('#refresh').disabled = false;
    draw();
  }
}
$('#stop').onclick = () => {
  if (!selected || busy || stopping || failed) return;
  pending = selected;
  $('#target').textContent = pending.name+' · PID '+pending.pid+' · '+pending.host+':'+pending.port;
  dialog.showModal();
  $('#cancel').focus();
};
function cancel() {pending = null; dialog.close()}
$('#cancel').onclick = cancel;
dialog.oncancel = cancel;
$('#confirm').onclick = async () => {
  if (!pending || stopping || !dialog.open) return;
  const row = pending;
  stopping = true;
  cancel();
  $('#stop').disabled = true;
  notice('Проверка процесса…');
  try {
    await invoke('stop',{row});
    outcome = row;
    notice('Проверяем порт…');
  } catch (err) {
    notice(err==='denied'?'Не удалось отправить SIGTERM. Проверьте права и обновите данные.':
      err==='changed'?'Цель изменилась или неоднозначна. Выберите процесс заново.':
      'Не удалось проверить процесс. Сигнал не отправлен. Обновите данные.');
  } finally {
    selected = null; stopping = false; await refresh();
  }
};
$('#refresh').onclick = refresh;
$('#close').onclick = () => choose(null);
$('#q').oninput = () => {selected = null; $('#rows').scrollTop = 0; draw()};
document.querySelectorAll('nav button').forEach((b,i)=>b.onclick=()=>{filter=i;$('#q').oninput()});
$('#lang').replaceChildren(...codes.map(code => element('option',code.toUpperCase())));
$('#lang').selectedIndex = language;
$('#lang').onchange = e => {language=e.target.selectedIndex;localStorage.language=codes[language];notice();localize()};
$('#palette').onclick = () => $('#themes').hidden = !$('#themes').hidden;
document.addEventListener('click',e=>{if(!e.target.closest('#palette,#themes')) $('#themes').hidden=true});
document.addEventListener('keydown',e => {
  if (dialog.open) {
    if (['Enter','Escape'].includes(e.key)) {e.preventDefault(); cancel()}
    return;
  }
  if (e.metaKey || e.ctrlKey) {
    if (e.code==='KeyF') {e.preventDefault();$('#q').focus();$('#q').select()}
    if (e.code==='KeyR') {e.preventDefault();refresh()}
    return;
  }
  if (e.key==='Escape') {
    e.preventDefault();
    if (!$('#themes').hidden) $('#themes').hidden=true;
    else choose(null);
    return;
  }
  if (!e.target.closest('#rows,#q') && e.target!==document.body) return;
  const list = visible();
  if (!list.length) return;
  const index = list.findIndex(r=>isSame(r,selected));
  if (['ArrowDown','ArrowUp','Enter'].includes(e.key)) {
    e.preventDefault();
    const step = e.key==='ArrowDown'?1:e.key==='ArrowUp'?-1:0;
    choose(list[Math.min(list.length-1,Math.max(0,index+step))]);
  }
});
localize();
refresh();
setInterval(()=>{if ($('#auto').checked) refresh()},4000);
