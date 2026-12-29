\set ON_ERROR_STOP on
-- Regression for the former pickup-only fixture: current v4 publishes opt-in destinations.
DO $$BEGIN IF current_database() NOT LIKE 'khidma_chapter4_%' OR current_setting('listen_addresses')<>'' THEN RAISE EXCEPTION 'Private QA database required';END IF;END $$;
BEGIN;
CREATE FUNCTION public.qa_radar_assert(ok boolean,label text) RETURNS void LANGUAGE plpgsql AS $$BEGIN IF ok IS DISTINCT FROM true THEN RAISE EXCEPTION 'FAIL: %',label;END IF;RAISE NOTICE 'PASS: %',label;END $$;
CREATE FUNCTION public.qa_radar_deny(q text,label text) RETURNS void LANGUAGE plpgsql AS $$DECLARE denied boolean:=false;BEGIN BEGIN EXECUTE q;EXCEPTION WHEN OTHERS THEN denied:=true;END;PERFORM qa_radar_assert(denied,label);END $$;
GRANT EXECUTE ON FUNCTION qa_radar_assert(boolean,text),qa_radar_deny(text,text) TO authenticated,anon;
INSERT INTO auth.users(id,email) VALUES('ac120000-0000-4000-8000-000000000001','radar-v4@example.invalid');
INSERT INTO profiles(id,name,email,role) VALUES('ac120000-0000-4000-8000-000000000001','Radar QA','radar-v4@example.invalid',2);
INSERT INTO carpool_rides(id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,departure_at,total_seats,seats_remaining,price_per_seat,radar_destination_public)
VALUES('ac121000-0000-4000-8000-000000000001','ac120000-0000-4000-8000-000000000001','PRIVATE PICKUP',21,21,'Public destination',2.23,102.46,now()+interval '2 hours',3,3,4,false);
SET LOCAL ROLE authenticated;SET LOCAL qa.uid='ac120000-0000-4000-8000-000000000001';
SELECT qa_radar_assert(campus_radar_version()=4,'current destination Radar capability explicit');
SELECT qa_radar_assert(NOT EXISTS(SELECT FROM campus_radar(2.20,102.44,2.24,102.47) WHERE id='ac121000-0000-4000-8000-000000000001'),'destination hidden until opt-in');
UPDATE carpool_rides SET radar_destination_public=true WHERE id='ac121000-0000-4000-8000-000000000001';
SELECT qa_radar_assert((SELECT lat=2.23 AND lng=102.46 AND details->>'destination'='Public destination' FROM campus_radar(2.20,102.44,2.24,102.47) WHERE id='ac121000-0000-4000-8000-000000000001'),'pin uses destination coordinates');
SELECT qa_radar_assert((SELECT coalesce(jsonb_agg(r)::text,'') NOT LIKE '%PRIVATE PICKUP%' FROM campus_radar(2.20,102.44,2.24,102.47)r),'private pickup is never exposed');
SELECT qa_radar_deny('INSERT INTO campus_radar_places(place_id,name,lat,lng) VALUES(''home'',''Home'',21,21)','drivers cannot invent verified public places');
SELECT qa_radar_deny('UPDATE campus_radar_places SET lat=21','drivers cannot move verified public places');
RESET ROLE;
UPDATE carpool_rides SET seats_remaining=0 WHERE id='ac121000-0000-4000-8000-000000000001';
SET LOCAL ROLE authenticated;
SELECT qa_radar_assert(NOT EXISTS(SELECT FROM campus_radar(2.20,102.44,2.24,102.47) WHERE id='ac121000-0000-4000-8000-000000000001'),'full rides disappear');
RESET ROLE;SET LOCAL ROLE anon;
SELECT qa_radar_deny('SELECT campus_radar_version()','anonymous capability denied');
SELECT qa_radar_deny('SELECT * FROM campus_radar(2.20,102.44,2.24,102.47)','anonymous Radar denied');
RESET ROLE;ROLLBACK;
