const { test, expect } = require('@playwright/test');
const { pathToFileURL } = require('node:url');
const { resolve } = require('node:path');
test.use({viewport:{width:980,height:620},deviceScaleFactor:2,locale:'ru-RU',colorScheme:'light',
  ...(process.platform==='darwin'?{channel:'chrome'}:{})});
test.beforeEach(async ({page})=>{
  await page.addInitScript(()=>{
    window.calls=[];
    const rows = [[443,'Caddy',2621,'*'],[3000,'node',4082],[4321,'Astro',5383,'[::1]'],[5173,'Vite',6764],
      [5432,'PostgreSQL',8145,'[::1]'],[5432,'PostgreSQL',8145],[6379,'redis-server',10907],
      [8080,'Docker Desktop',12288,'*'],[9000,'php',13669],[9229,'node',14021],[9999,'Python',14320],[11211,'memcached',15001]]
      .map(([port,name,pid,host='127.0.0.1'])=>({port,name,pid,host,start:'715'}));
    window.data=rows;
    window.__TAURI__={core:{invoke:async(cmd,payload)=>{
      window.calls.push(cmd);
      if(cmd==='listeners') {if(window.fail) throw 'scan';return structuredClone(window.data)}
      if(cmd==='details') return {path:'/opt/homebrew/bin/postgres',stats:['1.2','58900','02:14:53','1']};
      if(cmd==='stop') throw 'changed';
    }}};
  });
  await page.goto(pathToFileURL(resolve('ui/index.html')).href);
  await expect(page.locator('#count')).toHaveText('12');
});
test('search, keyboard, safe cancellation and stale ownership',async({page})=>{
  await page.keyboard.press('Control+f');
  await page.keyboard.type('5432');
  await expect(page.locator('#count')).toHaveText('2');
  await page.keyboard.press('Enter');
  await expect(page.locator('#name')).toHaveText('PostgreSQL');
  await page.locator('#stop').click();
  await page.keyboard.press('Enter');
  expect(await page.evaluate(()=>calls.includes('stop'))).toBe(false);
  await page.locator('#stop').click();
  await page.locator('#confirm').click();
  await expect(page.locator('#notice')).toContainText('изменилась');
  await expect(page.locator('aside')).toBeHidden();
});
test('filters, theme, languages, error and recovery',async({page})=>{
  await page.locator('nav button').last().click();
  await expect(page.locator('#count')).toHaveText('2');
  for(const lang of ['DE','ES','FR','EN','RU']) await page.selectOption('#lang',lang);
  await page.evaluate(()=>window.fail=true);
  await page.keyboard.press('Control+r');
  await expect(page.locator('#rows')).toContainText('Ошибка');
  await page.evaluate(()=>window.fail=false);
  await page.click('#refresh');
  await expect(page.locator('#count')).toHaveText('2');
});
test('Iris snapshots',async({page})=>{
  await page.locator('#rows button').nth(4).click();
  await expect(page.locator('#path')).toHaveText('/opt/homebrew/bin/postgres');
  const snap=async name=>{if(process.env.SNAPSHOTS)await page.screenshot({path:'docs/images/'+name+'.png'})};
  await snap('light');
  await page.click('#palette'); await page.locator('#themes button').nth(2).click();
  await expect(page.locator('html')).toHaveClass('dark');
  await snap('dark');
  await page.click('summary'); await snap('details');
  await page.click('summary');
  await page.click('#palette');await page.locator('#themes button').nth(8).click();
  await page.setViewportSize({width:680,height:500});
  await page.locator('#rows button').nth(4).scrollIntoViewIfNeeded();
  await snap('compact');
});

test('reject unavailable and shared targets, clear replaced PID',async({page})=>{
  await page.evaluate(()=>{data[0].start='0'; data.push({...data[1],pid:999})});
  await page.click('#refresh');
  await page.locator('#rows button').first().click();
  await expect(page.locator('#stop')).toBeDisabled();
  await page.locator('#rows button').nth(1).click();
  await expect(page.locator('#stop')).toBeDisabled();
  await page.locator('#rows button').nth(2).click();
  await page.evaluate(()=>data[2].start='999');
  await page.click('#refresh');
  await expect(page.locator('aside')).toBeHidden();
  expect(await page.evaluate(()=>calls.includes('stop'))).toBe(false);
});
test('escape and explicit cancellation never signal',async({page})=>{
  await page.locator('#rows button').first().click();
  await page.click('#stop');
  await page.keyboard.press('Escape');
  await expect(page.locator('dialog')).toBeHidden();
  await page.click('#stop'); await page.click('#cancel');
  expect(await page.evaluate(()=>calls.includes('stop'))).toBe(false);
});
