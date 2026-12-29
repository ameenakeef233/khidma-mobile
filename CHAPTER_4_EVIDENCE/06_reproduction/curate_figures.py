from pathlib import Path
import json,hashlib,textwrap
from PIL import Image,ImageDraw,ImageFont
R=Path(__file__).resolve().parents[1];OUT=R/'03_figures/numbered';OUT.mkdir(exist_ok=True)
requirements=json.loads((R/'00_scope/figure_requirements.json').read_text());raw='03_figures/raw/'
# Explicit selection avoids failed/letterboxed attempts and wrong-device captures from a secondary launch.
plans={
1:('Substitute / optional', ['Figure_4_1.png'],'Actual version record; optional requested VS Code desktop composite was not captured.'),
2:('Captured UI', ['C4_02a_login_attempt2.png','C4_02b_register_attempt2.png','C4_02c_login_validation.png'],'Native interfaces and validation. Hosted email/password success and registration remain blocked.'),
3:('Partial', ['C4_02a_login_attempt2.png','C4_03_account_attempt2.png'],'Google button and unlinked settings only. No linked Google identity or OAuth transaction was created.'),
4:('Partial', ['C4_04a_home_attempt2.png','C4_04b_active_home_attempt2.png'],'Actual Normal Home states. The first capture includes a booking-stream error, not a verified clean empty state.'),
5:('Captured UI', ['C4_05a_profile_light_attempt2.png','C4_05b_profile_dark_attempt2.png','C4_05c_activity_attempt2.png'],'Same synthetic passenger in light/dark and My Activity; theme toggle separately verified.'),
6:('Partial', ['C4_06_transport_attempt2.png'],'Transport hub and populated QA carpool board; destination suggestion selection not captured.'),
7:('Blocked workflow', ['C4_07_request_attempt2.png'],'Actual current-trip recovery screen. Native stream dependency prevented the full route form and private-ride review capture.'),
8:('Partial', ['C4_08a_passenger_attempt2.png','C4_08b_driver_attempt2.png'],'Same seeded booking C410…0001, same route and driver. Completion passed separately on new integration bookings; no completed UI panel claimed.'),
9:('Partial', ['C4_09a_publish_attempt3.png','C4_09b_joined_attempt2.png'],'Carpool form is real; joined-booking state shows the Realtime transport limitation. Failed black wrong-device attempts are excluded.'),
10:('Partial', ['C4_10_passengers_attempt2.png'],'Driver carpool detail and capacity shown. Complete passenger list/journey UI propagation not demonstrated.'),
11:('Partial', ['C4_11_gps_3_driver.png','C4_11_gps_3_passenger.png'],'Two real simulators on the same QA booking. OS GPS reached the database; live receiver stream updates are blocked.'),
12:('Partial', ['C4_12_delivery_form_attempt3.png'],'Actual DeliveryPage wrapper and campus scope form. This is an empty form preview, not a fully submitted route/fee panel.'),
13:('Partial', ['C4_13a_customer_attempt2.png','C4_13b_runner_attempt2.png'],'Customer and runner for parcel C430…0001. New parcel completion is evidenced in native service logs, not this initial-state capture.'),
14:('Partial', ['C4_14_approval_attempt2.png'],'Synthetic above-budget fixture: RM10 budget, RM12 item cost, RM5 fee. Full approval lifecycle passed native services; actual receipt upload blocked.'),
15:('Partial', ['C4_15a_catalogue_attempt2.png','C4_15b_product_attempt2.png','C4_15c_search_empty.png'],'Catalogue and no-match/clear UX verified; detail screen shows recoverable Realtime error. Fixture photo transport was not a real Storage upload.'),
16:('Partial', ['C4_16a_listing_form_attempt2.png','C4_16b_my_items_attempt2.png'],'Actual empty Add Listing and populated My Items. Media upload and full mobile listing submission remain blocked.'),
17:('Captured UI', ['C4_17_meetup_chat.png'],'Actual unpaid meetup enquiry with contextual chat. No selling/paid status or direct payment receipt is claimed.'),
18:('Partial', ['C4_18_checkout_attempt3.png','C4_41_payment_review.png'],'Stored unpaid checkout with RM60 item + RM3 delivery = RM63. Real payment and linked post-payment fulfilment were not executed.'),
19:('Captured UI', ['C4_19_radar_attempt2.png'],'Actual Radar uses destination-public carpool and available listing sources. No route is expected on Live Radar.'),
20:('Partial', ['C4_20a_discovery.png','C4_20b_public_profile.png'],'Actual empty search prompt and public driver profile. A populated discovery search was not captured.'),
21:('Partial', ['C4_21a_community.png','C4_21b_conversation.png','C4_17_meetup_chat.png'],'Unified person/group list and saved chat/context. Real photo upload/receipt and live recipient delivery remain blocked.'),
22:('Partial', ['C4_22d_group_created_ui.png','C4_22b_group_info.png','C4_22e_group_sent_ui.png'],'Native creation with checked mutual friend, immediate membership, info and composer send verified. Group-photo provider upload was not executed.'),
23:('Partial', ['C4_23_private_share.png'],'Existing share chooser rendered without sending. Resource preview, receipt sharing/revocation and expiration remain SQL-level coverage or unexecuted.'),
24:('Partial', ['C4_24_driver_application.png','C4_32b_application_approved.png'],'Native form preview plus real isolated admin approval; native application submission/mode switch after approval not claimed.'),
25:('Captured UI', ['C4_25a_driver_dashboard.png','C4_25b_jobs.png'],'Actual Job-mode dashboard and available-jobs hub; seeded active jobs remain synthetic.'),
26:('Captured action', ['C4_26b_pending_handover.png','C4_26c_accepted_handover.png'],'New isolated booking 7B698E6B accepted inside chat; customer REST confirms reassignment to QA Driver B.'),
27:('Partial', ['C4_27_earnings.png','C4_36a_withdrawal_approved.png'],'Synthetic ledger and withdrawal workflow. No real sale proceeds, cash exchange or bank transfer.'),
28:('Partial', ['C4_28a_notifications.png','C4_28b_preferences.png'],'Native notification/settings views; SQL preferences/demo-email guards passed. No actual Gmail delivery was triggered.'),
29:('Captured safe action', ['C4_29a_support.png','C4_29b_sos_confirmation_attempt2.png'],'SOS confirmation was cancelled. No emergency call or new SOS record from this button; Malay text is reported separately.'),
30:('Captured', ['C4_30a_admin_login.png','C4_30b_dashboard.png'],'Actual isolated Laravel login/session and dashboard, not production admin records.'),
31:('Partial', ['C4_4_31_users.png'],'Actual synthetic profile list; user detail editing/role controls covered by feature tests, not this list-only panel.'),
32:('Captured action', ['C4_32a_application_detail.png','C4_32b_application_approved.png'],'Actual admin approval of QA application; approved role/status read back through mobile REST.'),
33:('Partial', ['C4_4_33_private_rides.png','C4_4_33_carpools.png'],'Actual shared QA records in both lists. Selected detail/status transitions are represented by feature/service tests.'),
34:('Partial', ['C4_4_34_deliveries.png'],'Actual isolated delivery list; no real customer delivery data.'),
35:('Captured action', ['C4_4_35_listings.png','C4_4_35_orders.png','C4_35_created_listing.png'],'Actual admin marketplace views and CRUD fixture; created test listing was edited, verified via mobile REST, then deleted.'),
36:('Captured safe action', ['C4_36a_withdrawal_approved.png','C4_36b_driver_earnings.png'],'Synthetic withdrawal approved then rejected to release reservation. No payout or bank transfer occurred.'),
37:('Partial', ['C4_37a_mock_sos_resolved.png','C4_4_37_reports.png'],'Actual mock SOS resolved; mock community reports listed. No real emergency or complaint.'),
38:('Source-derived diagram', ['@04_diagrams/Figure_4_38_Architecture.png'],'Architecture derived from actual current mobile/admin/server boundaries. It does not prove external providers ran.'),
39:('Catalog-derived diagram', ['@04_diagrams/Figure_4_39_ERD.png','Figure_4_39.png'],'Declared schema foreign keys and selected isolated QA records; full 56-table ERD supplied separately.'),
40:('Captured metadata view', ['Figure_4_40.png'],'Read-only actual catalog view, explicitly not a hosted Table Editor. Critical missing profile protection is visible.'),
41:('Partial / provider blocked', ['C4_41_payment_review.png'],'Actual quote/review only. Confirm & pay was not pressed; gateway success/failure/return/callback screenshots are blocked.'),
42:('Source-derived diagram', ['@04_diagrams/Figure_4_42_Payment_Sequence.png'],'Actual source sequence and its assurance limits; no claim of successful bill or settlement.'),
43:('Captured result view', ['Figure_4_43.png'],'Read-only view derived from fresh execution logs. Unlike layers are not combined into an overall pass percentage.'),
44:('Human UAT blocked', ['Figure_4_44.png'],'Technical traceability only. Separate 145-case baseline and human sign-off unavailable; no participant results fabricated.'),
45:('Physical accuracy blocked', ['Figure_4_45.png'],'No independent reference measurements. Two simulated coordinate-change delivery observations are shown separately.'),
46:('Captured negative evidence', ['Figure_4_46.png','C4_46_admin_forbidden.png'],'Critical profile failure, concurrency results and real ordinary-user admin denial. Security must not be reported as passed.'),
}
font='/System/Library/Fonts/Supplemental/Arial.ttf';bold='/System/Library/Fonts/Supplemental/Arial Bold.ttf';F=ImageFont.truetype(font,28);B=ImageFont.truetype(bold,34);S=ImageFont.truetype(font,24)
manifest=[]
for n,req in enumerate(requirements,1):
 status,names,note=plans[n];sources=[]
 for name in names:
  path=name[1:] if name.startswith('@') else raw+name
  if not (R/path).exists():raise RuntimeError('Missing curated source '+path)
  sources.append(path)
 # Montage is a labeled document composition only. Entire source image is preserved; no UI content is retouched.
 W=2400;body_h=1450 if n<30 else 1150;H=body_h+380;im=Image.new('RGB',(W,H),'white');d=ImageDraw.Draw(im)
 d.rectangle((0,0,W,16),fill='#2c7068');d.text((44,38),req['figure']+'  |  '+status,font=B,fill='#243c49')
 titlelines=textwrap.wrap(req['caption'],100)
 for i,line in enumerate(titlelines):d.text((44,90+i*38),line,font=F,fill='#243c49')
 cell=(W-80)//len(sources);top=185
 for i,path in enumerate(sources):
  photo=Image.open(R/path).convert('RGB');photo.thumbnail((cell-35,body_h-65),Image.Resampling.LANCZOS);x=40+i*cell+(cell-photo.width)//2;im.paste(photo,(x,top));d.text((45+i*cell,top+body_h-50),Path(path).name[:50],font=S,fill='#506976')
 for i,line in enumerate(textwrap.wrap(note,165)):d.text((44,body_h+215+i*31),line,font=S,fill='#506976')
 filename='03_figures/numbered/Figure_4_'+str(n).zfill(2)+'.png';im.save(R/filename)
 manifest.append({**req,'status':status,'sources':sources,'limitation':note,'numbered_composite':filename,'composition':'Original captures scaled proportionally in labeled panels; no UI content retouched','sha256':hashlib.sha256((R/filename).read_bytes()).hexdigest()})
(R/'03_figures/figure_manifest.json').write_text(json.dumps(manifest,indent=2))
with (R/'05_reports/FIGURE_INDEX.md').open('w')as f:
 f.write('# Chapter 4 figure index\n\nOriginal source document numbering is retained. A captured screen does not establish a completed workflow. All restrictions are part of the figure captions.\n\n| Figure | Evidence status | Caption and limitation | Composite |\n|---|---|---|---|\n')
 for m in manifest:f.write('| '+m['figure']+' | '+m['status']+' | '+m['caption']+' — '+m['limitation']+' | ['+Path(m['numbered_composite']).name+'](../'+m['numbered_composite']+') |\n')
print('Created 46 numbered evidence composites and exact source manifest.')
