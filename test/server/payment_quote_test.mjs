import test from 'node:test';
import assert from 'node:assert/strict';
import {expectedFare} from '../../supabase/functions/create-payment/quote.ts';

function context(data) {
  const query = {select:()=>query,eq:()=>query,single:async()=>({data,error:null})};
  return {supabase:{from:()=>query}};
}
const order = {status:'pending',payment_status:'unpaid',deal_method:'delivery',
  amount:20,shipping_fee:5,fulfillment_method:null,delivery_requests:null};

test('deferred seller shipping charges item and stored fee before dispatch',async()=>{
  assert.equal(await expectedFare(context(order),'market:order'),25);
});
test('resuming payment cannot charge only the fee or add a linked fee twice',async()=>{
  assert.equal(await expectedFare(context({...order,delivery_requests:{fare:5,status:'pending_payment',payment_status:'unpaid'}}),'market:order'),25);
});
test('paid, cancelled, meetup and invalid quotes cannot create bills',async()=>{
  for(const patch of [{payment_status:'paid'},{status:'cancelled'},{deal_method:'meetup'},
    {shipping_fee:NaN},{shipping_fee:-1}]) {
    assert.equal(await expectedFare(context({...order,...patch}),'market:order'),null);
  }
});
test('legacy self shipping stays direct payment and existing runner quotes stay payable',async()=>{
  assert.equal(await expectedFare(context({...order,shipping_fee:null,fulfillment_method:'seller'}),'market:old'),null);
  assert.equal(await expectedFare(context({...order,shipping_fee:null,fulfillment_method:'khidma',
    delivery_requests:{fare:3,status:'pending_payment',payment_status:'unpaid'}}),'market:old'),23);
});
test('normal delivery includes goods and fee, with approved actual cost required',async()=>{
  const delivery={status:'purchased',payment_status:'unpaid',fare:3,item_cost:8.5,category:'food'};
  assert.equal(await expectedFare(context(delivery),'delivery:job'),11.5);
  for(const patch of [{item_cost:null},{status:'awaiting_approval'},{payment_status:'paid'}]) {
    assert.equal(await expectedFare(context({...delivery,...patch}),'delivery:job'),null);
  }
});
