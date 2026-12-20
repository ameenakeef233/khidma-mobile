import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:fyptest/services/job_handoff_service.dart';
import 'package:fyptest/models/transport_booking.dart';
import 'package:fyptest/models/delivery_request.dart';
import 'package:fyptest/models/carpool_ride.dart';

import 'carpool_service_test.dart' show clientFor,driverClientFor;

void main(){
  test('offering delegates to atomic RPC and never assigns a driver from the client',()async{
    final calls=<http.Request>[];
    final client=await driverClientFor((r)async{
      calls.add(r);
      return http.Response('"handoff-id"',200,request:r,headers:{'content-type':'application/json'});
    });addTearDown(client.dispose);
    expect(await JobHandoffService(client:client).offer('transport','job-id','other-driver'),'handoff-id');
    expect(calls,hasLength(1));expect(calls.single.url.path,'/rest/v1/rpc/offer_job_handoff');
    expect(jsonDecode(calls.single.body),{'p_kind':'transport','p_job_id':'job-id','p_to_driver_id':'other-driver'});
  });
  for(final action in ['accept','decline','cancel']){
    test('$action uses server response rather than assuming reassignment',()async{
      final client=await driverClientFor((r)async{
        expect(r.url.path,'/rest/v1/rpc/respond_job_handoff');
        expect(jsonDecode(r.body),{'p_id':'offer','p_action':action});
        return http.Response('{"status":"expired"}',200,request:r,headers:{'content-type':'application/json'});
      });addTearDown(client.dispose);
      expect(await JobHandoffService(client:client).respond('offer',action),'expired');
    });
  }
  test('normal mode cannot offer or accept but can decline an offer',()async{
    final calls=<http.Request>[];
    final client=await clientFor((r)async{
      calls.add(r);return http.Response('{"status":"declined"}',200,request:r,headers:{'content-type':'application/json'});
    });addTearDown(client.dispose);
    final s=JobHandoffService(client:client);
    await expectLater(s.offer('transport','job','other'),throwsA(isA<JobHandoffException>()));
    await expectLater(s.respond('offer','accept'),throwsA(isA<JobHandoffException>()));
    expect(calls,isEmpty);
    expect(await s.respond('offer','decline'),'declined');expect(calls,hasLength(1));
  });
  test('missing backend migration surfaces a clear recoverable message',()async{
    final client=await driverClientFor((r)async=>http.Response('{"code":"PGRST202","message":"missing"}',404,request:r,headers:{'content-type':'application/json'}));
    addTearDown(client.dispose);
    await expectLater(JobHandoffService(client:client).candidates('transport','job'),throwsA(isA<JobHandoffException>().having((e)=>e.message,'message',contains('not available on this server'))));
  });
  test('expiry is correct at the exact boundary and does not expire accepted history',(){
    final now=DateTime.utc(2026,12,12);
    JobHandoff h(String status)=>JobHandoff(id:'offer',kind:'delivery',jobId:'job',fromDriverId:'a',toDriverId:'b',pickup:'Shop',destination:'Campus',fare:8,status:status,expiresAt:now);
    expect(h('pending').statusAt(now.subtract(const Duration(milliseconds:1))),'pending');
    expect(h('pending').statusAt(now),'expired');expect(h('accepted').statusAt(now),'accepted');
  });
  test('all job models retain the persistent driver-change marker',(){
    final row={'id':'job','rider_id':'customer','driver_id':'driver','scheduled_at':'2026-12-12T00:00:00Z','departure_at':'2026-12-12T00:00:00Z','created_at':'2026-12-12T00:00:00Z','driver_changed_at':'2026-12-12T00:00:00Z'};
    expect(TransportBooking.fromMap(row).driverChangedAt,isNotNull);
    expect(DeliveryRequest.fromMap(row).driverChangedAt,isNotNull);
    expect(CarpoolRide.fromMap(row).driverChangedAt,isNotNull);
  });
}
