from pathlib import Path
import json,re,html
R=Path(__file__).resolve().parents[1];O=R/'04_diagrams';O.mkdir(exist_ok=True);x=json.loads((R/'01_environment/database_catalog.json').read_text())
style='graph [bgcolor="white",pad="0.3",ranksep="0.7",nodesep="0.4",fontname="Helvetica",labeljust="l",labelloc="t"]; node [shape=box,style="rounded,filled",fillcolor="#f3f7f8",color="#607989",fontname="Helvetica",fontsize=11,margin="0.15"]; edge [fontname="Helvetica",fontsize=9,color="#607989",arrowsize=.7];'
core={'profiles','driver_applications','transport_bookings','carpool_rides','carpool_bookings','delivery_requests','marketplace_listings','marketplace_orders','earnings_ledger','withdrawal_requests','job_handoffs','notifications','email_notification_preferences','community_follows','community_reviews','campus_circles','campus_members','campus_messages','users','admin_activity','payment_intents'}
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
edgefn [label="Edge Functions\\nLocation, routes, payment, email\\nVerified-user Maps + SQL budgets\\nStored payment intents + verified callback"];
google [label="Google Places / Routes / Maps SDK"];
pay [label="ToyyibPay\\nBill + external checkout + callback"];
mail [label="Email outbox worker → Gmail SMTP\\nPreferences + demo-address guard"];
mobile -> auth [label="sign in / link"];
mobile -> rest [label="user JWT; own private profile\\npublic identity projection + scoped GPS"];
mobile -> storage [label="media"];
mobile -> realtime [label="subscribe"];
mobile -> edgefn [label="invoke"];
mobile -> google [label="native map tiles"];
admin -> users [label="web session"];
admin -> db [label="server DB connection\\ntransactions + audit trail"];
rest -> db;auth -> db [label="identity references / email-sync trigger"];
db -> realtime [label="change events"];storage -> db [label="metadata + policies"];
edgefn -> google [label="location / route requests"];
edgefn -> pay [label="create bill"];pay -> edgefn [label="signed callback + provider lookup"];
edgefn -> db [label="bounded RPCs; atomic settlement"];
db -> mail [label="private email_outbox"];mail -> db [label="delivery state"];
}
'''.replace('STYLE',style)
(O/'Figure_4_38_Architecture.dot').write_text(arch)
print('Created local post-fix catalog ERDs and architecture.')
