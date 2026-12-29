from pathlib import Path
import json,re,textwrap,hashlib
from PIL import Image,ImageDraw,ImageFont
R=Path(__file__).resolve().parents[1];B=R.parent;O=R/'03_figures/numbered';O.mkdir(exist_ok=True)
base=json.loads((B/'03_figures/figure_manifest.json').read_text());caps=[json.loads(l) for l in (R/'03_figures/captures.jsonl').read_text().splitlines()]
font='/System/Library/Fonts/Supplemental/Arial.ttf';bold='/System/Library/Fonts/Supplemental/Arial Bold.ttf';F=lambda n,b=False:ImageFont.truetype(bold if b else font,n)
manifest=[]
for prior in base:
 n=int(prior['figure'].split('.')[-1]);same=[c for c in caps if c.get('figure','').replace('Figure ','')=='4.'+str(n) and c.get('exit_code',0)==0];sources=[]
 if n in [1,40,43,44,45,46]:sources=['03_figures/raw/Figure_4_'+str(n)+'.png']
 elif n in [38,39,42]:
  sources=[{38:'04_diagrams/Figure_4_38_Architecture.png',39:'04_diagrams/Figure_4_39_ERD.png',42:'04_diagrams/Figure_4_42_Payment_Sequence.png'}[n]]
 else:
  for old in prior['sources']:
   stem=re.sub(r'_attempt\d+','',Path(old).stem);matches=[c['file'] for c in same if Path(c['file']).stem.startswith(stem)]
   if matches:sources.append(matches[-1])
  if not sources:sources=[c['file'] for c in same[:3]]
  if not sources:sources=['../'+x for x in prior['sources']]
 sources=list(dict.fromkeys(sources))[:3]
 reused=any(p.startswith('../') for p in sources)
 status='Captured UI; scoped actions tested separately' if n<30 else 'Captured local admin / evidence'
 limit=prior['limitation']
 if reused:status='Baseline capture reused; no fresh equivalent';limit='Original pre-fix capture retained explicitly for this unchanged interface. It is not a post-fix workflow result. '+limit
 if n==1:status='Substitute / optional';limit='Actual execution/source record. Optional VS Code desktop composite was not captured.'
 if n==3:status='Partial / provider blocked';limit='Google sign-in button and unlinked settings only. Hosted Google linking was not executed.'
 if n in [4,6,8,9,10,15,16]:status='Partial UI / no local Realtime';limit='Actual local native UI. Some stream-dependent content and listing details show a recovery state. Header rendering does not prove a complete workflow; provider routes are fixtures.'
 if n==11:status='GPS delivery verified; physical accuracy blocked';limit='OS simulator broadcast and native scoped-RPC receiver were measured separately. These screenshots do not prove physical accuracy, hosted Realtime or visual marker animation; route responses are fixtures.'
 if n==38:status='Updated source-derived architecture';limit='Actual local implementation boundaries. Hosted deployment and external providers were not executed.'
 if n==39:status='Updated catalog-derived ERD';limit='Declared relationships from the clean local migration chain. Full and focused ERDs are provided separately; no production data rows were exported.'
 if n==40:status='Local security checks passed';limit='Clean-chain SQL and actual local REST permission checks passed. Hosted schema and functions are unchanged.'
 if n==41:status='Partial / real gateway blocked';limit='Actual native payment review only; provider transactions are fixtures in separate integration tests. No real gateway checkout or charge.'
 if n==42:status='Updated payment sequence';limit='Stored quote/bill binding, provider reconciliation and atomic settlement. Diagram documents implementation, not real gateway execution.'
 if n==43:status='Actual final test statistics';limit='Unlike layers are not combined into a pass rate. Analyzer retains 192 information findings; native listing detail remains a partial state.'
 if n==44:status='Human UAT blocked';limit='106-case technical mapping only. Separate 145-case UAT document, human sign-off and UEQ responses are unavailable.'
 if n==45:status='Physical accuracy blocked; delivery measured';limit='Three OS-injected coordinates reached SQL; a new point reached the assigned native receiver by polling. No independent reference, physical error metric or hosted Realtime claim.'
 if n==46:status='Local integrity passed; provider acceptance blocked';limit='20 REST checks, clean migration security, 10 concurrency suites and four-service callback races passed locally. No production deployment or real payment.'
 im=Image.new('RGB',(1800,1400),'#f3f6f7');d=ImageDraw.Draw(im);d.rectangle((0,0,1800,12),fill='#237267');d.text((35,30),prior['figure']+' | '+status,font=F(27,True),fill='#24434f')
 y=76
 for l in textwrap.wrap(prior['caption'],105):d.text((35,y),l,font=F(25),fill='#24434f');y+=31
 top=max(y+20,150);bottom=1200;panelw=(1730-20*(len(sources)-1))//len(sources)
 for i,p in enumerate(sources):
  src=Image.open(R/p).convert('RGB');src.thumbnail((panelw-18,bottom-top-42),Image.Resampling.LANCZOS);x=35+i*(panelw+20)
  d.rectangle((x,top,x+panelw,bottom),fill='white');im.paste(src,(x+(panelw-src.width)//2,top+24));d.text((x+10,bottom-23),'Source '+str(i+1)+' | '+('baseline' if p.startswith('../') else 'post-fix'),font=F(17),fill='#536c78')
 y=1220
 for line in textwrap.wrap(limit,135):d.text((35,y),line,font=F(21),fill='#425c69');y+=27
 filename=f'03_figures/numbered/Figure_4_{n:02}.png';im.save(R/filename)
 manifest.append({**prior,'status':status,'sources':sources,'limitation':limit,'numbered_composite':filename,'composition':'Original captures scaled proportionally with labels outside UI; no UI content retouched','sha256':hashlib.sha256((R/filename).read_bytes()).hexdigest(),'baseline_capture_reused':reused})
(R/'03_figures/figure_manifest.json').write_text(json.dumps(manifest,indent=2))
(R/'05_reports/FIGURE_INDEX.md').write_text('# Chapter 4 figure index\n\n'+ '\n\n'.join('## '+m['figure']+' - '+m['caption']+'\n\n'+m['status']+'. '+m['limitation']+'\n\nSources: '+', '.join('`'+p+'`' for p in m['sources']) for m in manifest))
print('Created all 46 numbered figures with explicit post-fix/baseline provenance.')
