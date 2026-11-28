import assert from 'node:assert/strict';
import {test} from 'node:test';
import {safeHref} from '../lib/links.ts';
import {minorLabel,progressPercent} from '../lib/public-model.ts';
import {isMoney,signedMoney,exactSum} from '../lib/finance-model.ts';
import {hasPermission,canAccess} from '../lib/access.ts';

const staff=(permissions=[])=>({status:'ready',display_name:'Synthetic',roles:[],permissions});
test('unknown and inherited module names fail closed',()=>{
  for(const key of ['unknown','constructor','__proto__','toString','hasOwnProperty']) assert.equal(canAccess(staff(),key),false,key);
});
test('scoped permission is not a global grant or a different project grant',()=>{
  const s=staff([{code:'operations.project',scope_id:'project-a'}]);
  assert.equal(hasPermission(s,'operations.project'),false);
  assert.equal(hasPermission(s,'operations.project','project-a'),true);
  assert.equal(hasPermission(s,'operations.project','project-b'),false);
  assert.equal(canAccess(s,'projects'),true);
  assert.equal(canAccess(s,'ledger'),false);
});
test('global financial permission enables only its relevant workspace',()=>{
  const s=staff([{code:'finance.ledger',scope_id:null}]);
  assert.equal(canAccess(s,'ledger'),true);
  assert.equal(canAccess(s,'donor-links'),false);
  assert.equal(canAccess(s,'pages'),false);
});
test('links reject unsafe schemes, protocol-relative URLs and control characters',()=>{
  for(const value of ['javascript:alert(1)','data:text/html,test','http://example.invalid','//example.invalid','/%2fexample.invalid','/\\example.invalid','https://user:pass@example.invalid/','https://example.invalid/\npath','/path%0d%0a']) assert.equal(safeHref(value),undefined,value);
  assert.equal(safeHref('/programmes/education'),'/programmes/education');
  assert.equal(safeHref('https://example.invalid/a'),'https://example.invalid/a');
});
test('currency display remains exact above JavaScript safe integer',()=>{
  assert.equal(minorLabel('9007199254740993',0,'UGX'),'UGX 9,007,199,254,740,993');
  assert.equal(minorLabel('9007199254740993',2,'USD'),'USD 90,071,992,547,409.93');
  assert.equal(minorLabel('-1',2,'USD'),'USD -0.01');
  assert.equal(minorLabel(9007199254740992,0,'UGX'),null);
});
test('campaign progress validates input and caps display at 100%',()=>{
  assert.equal(progressPercent('1','3'),33.33);
  assert.equal(progressPercent('9007199254740993','9007199254740993'),100);
  assert.equal(progressPercent('200','100'),100);
  for(const [raised,target] of [['1','0'],['-1','10'],[1,'10'],['1','1.5']]) assert.equal(progressPercent(raised,target),null);
});
test('financial bounds and exact sums',()=>{
  assert.equal(isMoney('9223372036854775807'),true);
  assert.equal(isMoney('9223372036854775808'),false);
  assert.equal(isMoney('0'),false);
  assert.equal(signedMoney('-9223372036854775808'),true);
  assert.equal(signedMoney('-9223372036854775809'),false);
  assert.equal(signedMoney('1e3'),false);
  assert.equal(exactSum(['9007199254740993','1']),'9007199254740994');
});
