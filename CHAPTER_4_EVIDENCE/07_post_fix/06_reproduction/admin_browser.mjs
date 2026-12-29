import {chromium} from '/Users/macbook/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules/playwright/index.mjs';
import fs from 'node:fs';
const root='/Users/macbook/Developer/fyptest/CHAPTER_4_EVIDENCE/07_post_fix';
const config=JSON.parse(fs.readFileSync('/private/tmp/khidma-chapter4/admin_config.json'));
const browser=await chromium.launch({headless:true});const context=await browser.newContext({viewport:{width:1440,height:1050}});const page=await context.newPage();
const result=[];
const check=(id,ok,detail)=>{result.push({id,status:ok?'P':'F',detail,observed_utc:new Date().toISOString()});fs.writeFileSync(root+'/02_tests/admin_browser_results.json',JSON.stringify(result,null,2));};
async function shot(name,figure){await page.screenshot({path:root+'/03_figures/raw/'+name+'.png',fullPage:true});fs.appendFileSync(root+'/03_figures/captures.jsonl',JSON.stringify({name,figure,file:'03_figures/raw/'+name+'.png',method:'Playwright screenshot of actual Laravel application on loopback',data:'Synthetic isolated PostgreSQL QA records',captured_utc:new Date().toISOString()})+'\n');}
try{
 let response=await page.goto('http://127.0.0.1:55463/login');check('ADMIN-LOGIN-RENDER',response.status()===200,'Actual Laravel login page');await shot('C4_30a_admin_login','4.30');
 await page.locator('#email').fill(config.email);await page.locator('#password').fill(config.password);await page.getByRole('button',{name:'Log in',exact:true}).click();await page.waitForLoadState('networkidle');check('ADMIN-LOGIN-SESSION',page.url().endsWith('/dashboard'),'Browser form login with CSRF and Laravel web session');await shot('C4_30b_dashboard','4.30');
 for(const [path,name,figure] of [['users','users','4.31'],['driver-applications','applications','4.32'],['transport-bookings','private_rides','4.33'],['carpool-rides','carpools','4.33'],['delivery-requests','deliveries','4.34'],['marketplace-listings','listings','4.35'],['marketplace-orders','orders','4.35'],['withdrawal-requests','withdrawals','4.36'],['sos-alerts','sos_mock','4.37'],['community-reports','reports','4.37']]){
  response=await page.goto('http://127.0.0.1:55463/'+path);await page.waitForLoadState('networkidle');check('ADMIN-READ-'+path,response.status()===200,'Authenticated list response '+response.status());await shot('C4_'+figure.replace('.','_')+'_'+name,figure);
 }
 fs.writeFileSync(root+'/02_tests/admin_browser_last_page.txt',await page.locator('body').innerText());
}catch(e){check('ADMIN-HARNESS',false,e.message);}
await browser.close();
