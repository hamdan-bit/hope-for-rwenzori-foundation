import assert from 'node:assert/strict';
import {test} from 'node:test';
import {blank,move,normalizeBlocks,routeFor,fields,kinds,editorialStage,formatSchedule,releaseLabel} from '../lib/cms-model.ts';
test('forward and backward block reordering without mutation',()=>{const x=['a','b','c'];assert.deepEqual(move(x,0,2),['b','c','a']);assert.deepEqual(move(x,2,0),['c','a','b']);assert.deepEqual(x,['a','b','c']);});
test('invalid positions leave order unchanged',()=>{const x=['a','b'];assert.equal(move(x,-1,1),x);assert.equal(move(x,0,3),x);assert.equal(move(x,1,1),x);});
test('normalized positions follow visual order',()=>{const x=move([{...blank('text'),body:'First'},{...blank('heading'),heading:'Second'}],0,1);assert.deepEqual(normalizeBlocks(x).map(b=>[b.position,b.kind]),[[0,'heading'],[1,'text']]);});
test('irrelevant fields removed and text trimmed',()=>{const x=normalizeBlocks([{...blank('heading'),heading:'  Title  ',body:'ignored',publication_id:'ignored',alt_text:'ignored'}])[0];assert.equal(x.heading,'Title');assert.equal(x.body,null);assert.equal(x.publication_id,null);assert.equal(x.alt_text,null);});
test('empty optional strings normalize to null',()=>{assert.equal(normalizeBlocks([{...blank('text'),body:'   '}])[0].body,null);});
test('media alt text retained only with media reference',()=>{assert.equal(normalizeBlocks([{...blank('hero'),alt_text:'caption'}])[0].alt_text,null);assert.equal(normalizeBlocks([{...blank('image'),publication_id:'id',alt_text:'caption'}])[0].alt_text,'caption');});
test('menu fields and routes',()=>{assert.equal(fields('nav_link').heading,false);assert.equal(fields('nav_link').link,true);assert.equal(routeFor('menu','main','/'),null);assert.equal(routeFor('page','home','/'),'/');});
test('article, news and story canonical routes',()=>{assert.equal(routeFor('article','example',''),'/articles/example');assert.equal(routeFor('news','example',''),'/news/example');assert.equal(routeFor('story','example',''),'/stories/example');assert.equal(kinds.length,10);});

test('revision status follows the inspected version',()=>{
 assert.equal(editorialStage('draft').step,0);
 assert.equal(editorialStage('in_review').step,1);
 assert.equal(editorialStage('approved').label,'Content approved');
 assert.equal(editorialStage('rejected').label,'Rejected');
 assert.equal(editorialStage('unknown').step,-1);
});
test('release review is distinct from public visibility',()=>{
 const r={reviewed:false,review_id:null};
 assert.equal(releaseLabel(r),'Awaiting release review');
 assert.equal(releaseLabel({...r,review_id:'x'}),'Review out of date');
 assert.equal(editorialStage('approved',{...r,reviewed:true}).label,'Release reviewed');
 assert.equal(releaseLabel({...r,reviewed:true,review_withdrawn_at:'x'}),'Review withdrawn');
 assert.equal(releaseLabel({...r,reviewed:true,withdrawn_at:'x'}),'Release withdrawn');
});
test('Kampala schedule crosses midnight without changing UTC inputs',()=>{
 assert.match(formatSchedule('2026-12-08T22:29:00Z'),/9 Dec 2026.*01:29 EAT/);
 assert.equal(formatSchedule('bad'),'Time unavailable');
});
