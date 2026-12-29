from pathlib import Path
import json,re
R=Path(__file__).resolve().parents[1];O=R/'04_diagrams';x=json.loads((R/'01_environment/database_catalog.json').read_text())
# This compact figure shows actual declared links; detailed core/full exports remain separate.
p=O/'Figure_4_39_ERD.dot'
if not (O/'ERD_core_detailed.dot').exists():
 for ext in ['dot','svg','png','pdf']:
  src=p.with_suffix('.'+ext)
  if src.exists():(O/('ERD_core_detailed.'+ext)).write_bytes(src.read_bytes())
names={'profiles','transport_bookings','carpool_rides','carpool_bookings','delivery_requests','marketplace_listings','marketplace_orders','earnings_ledger','withdrawal_requests','payment_intents'}
lines=['digraph Core {','graph [rankdir=LR,bgcolor="white",pad=.3,ranksep=.7,nodesep=.4,fontname="Helvetica",fontsize=17,label="Figure 4.39 | Current core relationship overview\\nDeclared foreign keys only. Expanded column-level and full ERDs supplied separately.",labelloc=t];','node [shape=box,style="rounded,filled",fillcolor="#eaf4f1",fontname="Helvetica",fontsize=15,margin=.15,color="#607989"];','edge [fontname="Helvetica",fontsize=11,color="#607989"];']
keys={t['schema_name']+'.'+t['table_name'] for t in x['tables'] if t['table_name'] in names}
def dq(value):return json.dumps(value).replace(r'\\n',r'\n')
for key in sorted(keys):
 cols=[c['column_name'] for c in x['columns'] if c['table_schema']+'.'+c['table_name']==key and (c['column_name']=='id' or c['column_name'].endswith('_id'))]
 label=key+'\\n'+'\\n'.join(', '.join(cols[i:i+2]) for i in range(0,len(cols),2))
 lines.append(dq(key)+' [label='+dq(label)+'];')
ext=set()
for f in x['foreign_keys']:
 child=f['schema_name']+'.'+f['table_name'];m=re.search(r'FOREIGN KEY \(([^)]+)\) REFERENCES (?:(\w+)\.)?(\w+)\(([^)]+)\)',f['definition'])
 if child not in keys or not m:continue
 parent=(m[2] or 'public')+'.'+m[3]
 if parent not in keys:
  if parent!='auth.users':continue
  if parent not in ext:lines.append(json.dumps(parent)+' [label="auth.users\\nExternal identity boundary",fillcolor="#eeeeee"];');ext.add(parent)
 lines.append(json.dumps(child)+' -> '+json.dumps(parent)+' [label='+json.dumps(m[1])+'];')
lines.append('}');p.write_text('\n'.join(lines))
