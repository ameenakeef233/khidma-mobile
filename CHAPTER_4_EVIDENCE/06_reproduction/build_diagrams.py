from pathlib import Path
import json,re,html
R=Path(__file__).resolve().parents[1];O=R/'04_diagrams';O.mkdir(exist_ok=True);x=json.loads((R/'01_environment/database_catalog.json').read_text())
style='graph [bgcolor="white",pad="0.3",ranksep="0.7",nodesep="0.4",fontname="Helvetica",labeljust="l",labelloc="t"]; node [shape=box,style="rounded,filled",fillcolor="#f3f7f8",color="#607989",fontname="Helvetica",fontsize=11,margin="0.15"]; edge [fontname="Helvetica",fontsize=9,color="#607989",arrowsize=.7];'
core={'profiles','driver_applications','transport_bookings','carpool_rides','carpool_bookings','delivery_requests','marketplace_listings','marketplace_orders','earnings_ledger','withdrawal_requests','job_handoffs','notifications','email_notification_preferences','community_follows','community_reviews','campus_circles','campus_members','campus_messages','users','admin_activity'}
def dq(value):return json.dumps(value,ensure_ascii=False).replace(r'\\n',r'\n')
def erd(full):
 tables=[t for t in x['tables'] if full or t['table_name'] in core];nodes={t['schema_name']+'.'+t['table_name'] for t in tables}; lines=['digraph ERD {',style,'rankdir=LR;','label="KHIDMA — '+('complete schema relationships' if full else 'current core data model')+'\\nArrows: child FK → parent. Green: RLS enabled; peach: disabled; ?: nullable. Declared FKs only.";']
 for t in tables:
  key=t['schema_name']+'.'+t['table_name'];cols=[c for c in x['columns'] if c['table_schema']==t['schema_name'] and c['table_name']==t['table_name']];items=cols if full else [c for c in cols if c['column_name']=='id' or c['column_name'].endswith('_id') or c['column_name'] in ('status','payment_status','amount','shipping_fee','role')][:9]
  label=key+'\\n'+'\\n'.join(c['column_name']+': '+c['data_type']+(' ?' if c['is_nullable']=='YES' else '') for c in items)
  lines.append(dq(key)+' [label='+dq(label)+',fillcolor="'+('#eaf4f1' if t['rls_enabled'] else '#fff0e5')+'"];')
 ext=set()
 for f in x['foreign_keys']:
  child=f['schema_name']+'.'+f['table_name'];m=re.search(r'FOREIGN KEY \(([^)]+)\) REFERENCES (?:(\w+)\.)?(\w+)\(([^)]+)\)',f['definition'])
  if not m or child not in nodes:continue
  parent=(m[2] or 'public')+'.'+m[3]
  if parent not in nodes:
   if not full and parent!='auth.users':continue
   if parent not in ext:lines.append(dq(parent)+' [label='+dq(parent+'\\nexternal schema boundary')+',fillcolor="#eeeeee"];');ext.add(parent)
  lines.append(dq(child)+' -> '+dq(parent)+' [label='+dq(m[1]+' → '+m[4])+'];')
 lines.append('}');return '\n'.join(lines)
(O/'Figure_4_39_ERD.dot').write_text(erd(False));(O/'ERD_complete.dot').write_text(erd(True))
# Focused readable ERDs use the same captured FK catalog, never inferred links.
for label,names in {
 'ERD_transport':{'profiles','driver_applications','transport_bookings','carpool_rides','carpool_bookings','job_handoffs'},
 'ERD_marketplace_delivery':{'profiles','marketplace_listings','marketplace_orders','delivery_requests','marketplace_messages','delivery_messages'},
 'ERD_community':{'profiles','community_follows','community_reviews','campus_circles','campus_members','campus_messages','campus_plans','campus_private_shares'},
}.items():
 saved=core;core=names;(O/(label+'.dot')).write_text(erd(False));core=saved
arch='''digraph Architecture {
STYLE
rankdir=TB;
label="Figure 4.38 · KHIDMA implementation architecture\\nActual source boundaries; external-provider execution is not implied by this diagram.";
subgraph cluster_clients {label="Client applications";color="#bbcbd2"; mobile [label="Flutter / iOS\\nNormal + Job modes\\nWidgets → Dart services"]; admin [label="Laravel 13 admin + Blade / Vite\\nWeb session + CSRF\\nExplicit admin user-ID allowlist"];}
auth [label="Supabase Auth\\nEmail/password + Google OAuth\\nUUID identities + persisted mobile session"];
users [label="public.users\\nSeparate Laravel login identity",fillcolor="#eeeef8"];
rest [label="Supabase Data API / RPC\\nUser JWT identity"];
db [label="PostgreSQL 17\\nService data, transactional RPCs\\nTriggers, earnings, notifications, RLS\\nCritical profiles ACL/RLS gap found",fillcolor="#fff0e5"];
realtime [label="Supabase Realtime\\nTable change subscriptions\\nCampusService adds polling fallback"];
storage [label="Supabase Storage\\nAvatars, chat, listings, receipts\\nObject metadata policies"];
edgefn [label="Edge Functions\\nLocation, routes, payment, email\\nServer secrets stay server-side"];
google [label="Google Places / Routes / Maps SDK"];
pay [label="ToyyibPay\\nBill + external checkout + callback"];
mail [label="Email outbox worker → Gmail SMTP\\nPreferences + demo-address guard"];
mobile -> auth [label="sign in / link"];
mobile -> rest [label="user JWT"];
mobile -> storage [label="media"];
mobile -> realtime [label="subscribe"];
mobile -> edgefn [label="invoke"];
mobile -> google [label="native map tiles"];
admin -> users [label="web session"];
admin -> db [label="server DB connection\\ntransactions + audit trail"];
rest -> db;auth -> db [label="identity references / email-sync trigger"];
db -> realtime [label="change events"];storage -> db [label="metadata + policies"];
edgefn -> google [label="location / route requests"];
edgefn -> pay [label="create bill"];pay -> edgefn [label="callback authenticity check"];
edgefn -> db [label="privileged server updates"];
db -> mail [label="private email_outbox"];mail -> db [label="delivery state"];
}
'''.replace('STYLE',style)
(O/'Figure_4_38_Architecture.dot').write_text(arch)
# Payment sequence is implementation documentation, never payment execution evidence.
actors=['Buyer / Flutter','Data API / SQL','create-payment','ToyyibPay','Callback','Seller / Runner']
steps=[(0,1,'1  create_marketplace_checkout: expected item price + fixed shipping fee'),(1,0,'2  Unpaid snapshot; separate amount / shipping_fee; no runner job'),(0,2,'3  User-authenticated request: market:<order UUID>, reviewed total'),(2,1,'4  expectedFare loads authoritative order and validates amount in cents'),(2,3,'5  createBill → bill code and external checkout URL'),(3,0,'6  External checkout (not executed in this assessment)'),(3,4,'7  POST callback: check required fields and configured authenticity value'),(4,1,'8  Successful unpaid/pending order → paid; guards skip cancelled/replays'),(1,1,'9  SQL triggers mark listing sold and notify seller; ledger attribution'),(5,1,'10 Seller chooses marketplace_choose_shipping: KHIDMA or seller'),(1,5,'11 KHIDMA: one prepaid runner job; seller option: seller keeps shipping fee'),(5,1,'12 Runner completes delivery / buyer confirms seller shipment receipt')]
w=1700;h=1000;xs=[140,425,700,970,1215,1510];body=[f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">','<defs><marker id="a" markerWidth="8" markerHeight="8" refX="7" refY="4" orient="auto"><path d="M0,0 L8,4 L0,8" fill="#355765"/></marker></defs>','<rect width="100%" height="100%" fill="white"/>','<g font-family="Arial" fill="#203b49">','<text x="35" y="38" font-size="25" font-weight="bold">Figure 4.42 · Marketplace delivery payment sequence</text>','<text x="35" y="67" font-size="16">Source-based sequence. Real bill, gateway, callback deployment and bank settlement were not executed.</text>']
for xpos,name in zip(xs,actors):body +=[f'<rect x="{xpos-115}" y="95" width="230" height="48" rx="9" fill="#eaf4f1" stroke="#607989"/>',f'<text x="{xpos}" y="125" text-anchor="middle" font-size="18">{html.escape(name)}</text>',f'<line x1="{xpos}" y1="143" x2="{xpos}" y2="900" stroke="#adc0ca" stroke-dasharray="6 6"/>']
for n,(a,b,label) in enumerate(steps):
 y=195+n*57
 if a==b:body.append(f'<path d="M{xs[a]},{y} h80 v24 h-80" fill="none" stroke="#355765" marker-end="url(#a)"/>')
 else:body.append(f'<line x1="{xs[a]}" y1="{y}" x2="{xs[b]}" y2="{y}" stroke="#355765" stroke-width="2" marker-end="url(#a)"/>')
 left=min(xs[a],xs[b])+10 if a!=b else xs[a]+90
 body.append(f'<text x="{left}" y="{y-8}" font-size="15">{html.escape(label)}</text>')
body+=['<text x="35" y="945" font-size="17">Failure / unpaid branch: no paid update, no fulfilment dispatch. Cash confirmations are separate provider-only flows.</text>','<text x="35" y="974" font-size="15">Implementation limit: callback uses state/replay guards; no bill-to-amount reconciliation is demonstrated by this source.</text>','</g></svg>']
(O/'Figure_4_42_Payment_Sequence.svg').write_text('\n'.join(body))
(O/'diagram_sources.json').write_text(json.dumps({'catalog':'01_environment/database_catalog.json','architecture':['lib/main.dart','lib/services/campus_service.dart','lib/services/auth_service.dart','admin/app/Http/Middleware/EnsureAdministrator.php'],'payment':['lib/services/payment_service.dart','supabase/functions/create-payment/index.ts','supabase/functions/create-payment/quote.ts','supabase/functions/toyyibpay-callback/index.ts','supabase/migrations/20270102000000_seller_delivery_after_checkout.sql'],'method':'ERD edges derive only from declared catalog foreign keys; sequence is source analysis, not successful payment proof.'},indent=2))
print('Created editable Graphviz sources and payment SVG from actual catalog/source.')
