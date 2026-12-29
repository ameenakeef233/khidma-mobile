from pathlib import Path
import re,html,json,collections
from reportlab.pdfgen import canvas
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.lib import colors
from reportlab.lib.pagesizes import A4,landscape
from reportlab.lib.styles import getSampleStyleSheet,ParagraphStyle
from reportlab.platypus import SimpleDocTemplate,Paragraph,Spacer,Table,TableStyle,KeepTogether,PageBreak
from reportlab.lib.utils import ImageReader
from PIL import Image
R=Path(__file__).resolve().parents[1];O=R/'05_reports'
pdfmetrics.registerFont(TTFont('Arial','/System/Library/Fonts/Supplemental/Arial.ttf'));pdfmetrics.registerFont(TTFont('ArialBold','/System/Library/Fonts/Supplemental/Arial Bold.ttf'))
pdfmetrics.registerFontFamily('Arial',normal='Arial',bold='ArialBold',italic='Arial',boldItalic='ArialBold')
styles=getSampleStyleSheet();styles.add(ParagraphStyle(name='BodyQA',fontName='Arial',fontSize=9.5,leading=14,spaceAfter=8,textColor=colors.HexColor('#243c49')));styles.add(ParagraphStyle(name='HeadingQA',fontName='ArialBold',fontSize=14,leading=19,spaceBefore=16,spaceAfter=9,keepWithNext=True,textColor=colors.HexColor('#205e57')));styles.add(ParagraphStyle(name='TitleQA',fontName='ArialBold',fontSize=25,leading=30,spaceAfter=18,textColor=colors.HexColor('#243c49')));styles.add(ParagraphStyle(name='TableQA',fontName='Arial',fontSize=8.1,leading=11,spaceAfter=0,textColor=colors.HexColor('#243c49')));styles.add(ParagraphStyle(name='SmallQA',fontName='Arial',fontSize=8,leading=11,spaceAfter=5,textColor=colors.HexColor('#506976')))
def inline(t):
 t=html.escape(t)
 t=re.sub(r'\*\*(.+?)\*\*',r'<b>\1</b>',t);t=re.sub(r'`([^`]+)`',r'<font size="8.5">\1</font>',t)
 return t

def footer(c,d):
 c.setStrokeColor(colors.HexColor('#cddadf'));c.line(42,37,A4[0]-42,37);c.setFont('Arial',8);c.setFillColor(colors.HexColor('#506976'));c.drawString(42,24,'KHIDMA · Actual technical evidence · Isolated QA');c.drawRightString(A4[0]-42,24,str(d.page))

lines=(O/'TESTING_REPORT.md').read_text().splitlines();story=[];i=0
while i<len(lines):
 line=lines[i].strip()
 if not line:i+=1;continue
 if line.startswith('|'):
  rows=[]
  while i<len(lines)and lines[i].strip().startswith('|'):
   row=[v.strip() for v in lines[i].strip().strip('|').split('|')]
   if not all(re.fullmatch(r'[-: ]+',v or '-') for v in row):rows.append([Paragraph(inline(v),styles['TableQA']) for v in row])
   i+=1
  count=len(rows[0]);width=A4[0]-84
  widths=[width/count]*count
  if count==3:widths=[width*.27,width*.35,width*.38]
  if count==4:widths=[width*.16,width*.29,width*.29,width*.26]
  t=Table(rows,colWidths=widths,repeatRows=1,hAlign='LEFT');t.setStyle(TableStyle([('BACKGROUND',(0,0),(-1,0),colors.HexColor('#e9f2f0')),('VALIGN',(0,0),(-1,-1),'TOP'),('LINEBELOW',(0,0),(-1,-1),.4,colors.HexColor('#d5e0e5')),('LEFTPADDING',(0,0),(-1,-1),6),('RIGHTPADDING',(0,0),(-1,-1),6),('TOPPADDING',(0,0),(-1,-1),7),('BOTTOMPADDING',(0,0),(-1,-1),7)]));story+=[t,Spacer(1,10)];continue
 if line.startswith('# '):story.append(Paragraph(inline(line[2:]),styles['TitleQA']));i+=1;continue
 if line.startswith('## '):story.append(Paragraph(inline(line[3:]),styles['HeadingQA']));i+=1;continue
 if re.match(r'^\d+\. ',line):
  story.append(Paragraph(inline(line),styles['BodyQA']));i+=1;continue
 if line.startswith('- '):story.append(Paragraph('• '+inline(line[2:]),styles['BodyQA']));i+=1;continue
 para=[line];i+=1
 while i<len(lines)and lines[i].strip() and not lines[i].startswith(('#','|','- ')) and not re.match(r'^\d+\. ',lines[i]):
  para.append(lines[i].strip());i+=1
 story.append(Paragraph(inline(' '.join(para)),styles['BodyQA']))
SimpleDocTemplate(str(O/'TESTING_REPORT.pdf'),pagesize=A4,rightMargin=42,leftMargin=42,topMargin=42,bottomMargin=50,title='KHIDMA Chapter 4 — Technical Testing Report',author='KHIDMA technical evidence assessment').build(story,onFirstPage=footer,onLaterPages=footer)

manifest=json.loads((R/'03_figures/figure_manifest.json').read_text());c=canvas.Canvas(str(O/'FIGURE_ATLAS.pdf'),pagesize=landscape(A4));W,H=landscape(A4)
for n,m in enumerate(manifest,1):
 c.setFillColor(colors.HexColor('#205e57'));c.rect(0,H-13,W,13,fill=1,stroke=0);c.setFillColor(colors.HexColor('#243c49'));c.setFont('ArialBold',14);c.drawString(30,H-39,m['figure']+' · '+m['status']);p=Paragraph(html.escape(m['caption']),styles['BodyQA']);_,ph=p.wrap(W-60,50);p.drawOn(c,30,H-48-ph)
 path=R/m['numbered_composite'];iw,ih=Image.open(path).size;top=H-76;avail=H-132;scale=min((W-60)/iw,avail/ih);dw,dh=iw*scale,ih*scale;c.drawImage(ImageReader(str(path)),(W-dw)/2,top-dh,width=dw,height=dh)
 c.setFont('Arial',7.5);c.setFillColor(colors.HexColor('#506976'));c.drawString(30,28,'Original captures and explicit limits: 03_figures/figure_manifest.json · source paths retained');c.drawRightString(W-30,28,str(n)+' / 46');c.showPage()
c.save()
# Standalone high-resolution diagram PDFs; SVG and DOT remain editable/vector source.
for path in (R/'04_diagrams').glob('*.png'):
 iw,ih=Image.open(path).size;scale=min(1,1600/max(iw,ih));pw,ph=iw*scale+40,ih*scale+40
 c=canvas.Canvas(str(path.with_suffix('.pdf')),pagesize=(pw,ph));c.drawImage(ImageReader(str(path)),20,20,width=pw-40,height=ph-40);c.save()
# Portable clickable gallery.
s=json.loads((O/'test_statistics.json').read_text());body=[]
for m in manifest:
 body.append('<article><h2>'+html.escape(m['figure'])+' · '+html.escape(m['caption'])+'</h2><p class="status">'+html.escape(m['status'])+'</p><a href="'+m['numbered_composite']+'"><img loading="lazy" src="'+m['numbered_composite']+'" alt="'+html.escape(m['caption'])+'"></a><p>'+html.escape(m['limitation'])+'</p><details><summary>Original sources</summary>'+''.join('<p><a href="'+p+'">'+html.escape(Path(p).name)+'</a></p>' for p in m['sources'])+'</details></article>')
(R/'index.html').write_text('''<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>KHIDMA Chapter 4 evidence</title><style>body{font:17px/1.5 system-ui,sans-serif;max-width:1280px;margin:auto;padding:35px;background:#f2f5f6;color:#243c49}a{color:#216b61}h1{font-size:37px;line-height:1.15}.alert{padding:20px;border-left:5px solid #b34a3c;background:#fff0eb}.links{display:flex;gap:20px;flex-wrap:wrap;margin:25px 0}section{display:grid;grid-template-columns:repeat(auto-fit,minmax(390px,1fr));gap:22px}article{background:white;padding:22px;border-radius:12px}article h2{font-size:19px}img{width:100%;height:auto}.status{font-weight:700;color:#855230}small{color:#506976}</style><h1>KHIDMA · Chapter 4 evidence</h1><p class="alert"><b>Acceptance withheld.</b> Critical anonymous profile read/role-write permission failure; provider, human UAT and physical accuracy limits remain explicit. No production business writes, real payments, emergency calls or source commits.</p><nav class="links"><a href="05_reports/TESTING_REPORT.pdf">Testing report PDF</a><a href="05_reports/FIGURE_ATLAS.pdf">46-figure atlas PDF</a><a href="05_reports/DISCOVERED_ISSUES.md">Discovered issues</a><a href="05_reports/CHAPTER_4_CASE_MATRIX.csv">106-case technical mapping</a><a href="04_diagrams/Figure_4_39_ERD.svg">Core ERD</a><a href="04_diagrams/ERD_complete.svg">Full ERD</a><a href="04_diagrams/Figure_4_38_Architecture.svg">Architecture</a><a href="04_diagrams/Figure_4_42_Payment_Sequence.svg">Payment sequence</a></nav><p>Fresh results:590 Flutter tests passed (+1 skipped);86 PHPUnit tests passed;27 server and17 handler tests passed. SQL23/32 suites and concurrency8/10 suites passed after scoped retests. Unlike layers are not combined into an acceptance percentage.</p><section>'''+''.join(body)+'</section><p><small>Use every caption and limitation with the figure. Source document retained unchanged. File hashes and final checks are included separately.</small></p>')
print('Created testing report PDF, 46-page figure atlas, standalone diagram PDFs and portable gallery.')
