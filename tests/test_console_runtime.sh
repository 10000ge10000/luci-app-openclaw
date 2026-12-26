#!/bin/sh
# 在隔离的 DOM 和 XHR 中运行控制台模板里的完整 JS，覆盖实际监听与 UCI 不一致的情况。
set -eu
node <<'JS'
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const page = fs.readFileSync('luasrc/view/openclaw/console.htm', 'utf8');
const code = page.split('//<![CDATA[')[1].split('//]]>')[0]
  .replace(/<%=port%>/g, '18789').replace(/<%=[^%]*%>/g, '');
function run({ bind='lan', scope='lan', host='router.test', https='', state={gateway_running:true} }={}) {
  const els = {};
  const fake = () => ({style:{}, addEventListener(){}, appendChild(){}, querySelector(){return fake();}});
  const el = id => (els[id] ??= fake());
  el('oc-console-config').getAttribute = key => key==='data-gateway-bind' ? bind : https;
  const location = {hostname:host, protocol:'http:'};
  const document = {getElementById:el, createElement:fake};
  class XHR {
    post(url,obj,cb){cb({responseText:JSON.stringify({token:'example value'})});}
    get(url,obj,cb){cb({responseText:JSON.stringify({...state,port:'23456',gateway_scope:scope})});}
  }
  vm.runInNewContext(code,{window:{location},location,document,XHR,setTimeout(){},clearTimeout(){}},{timeout:1000});
  return key => el('oc-console-'+key);
}
for (const opt of [
  [{bind:'loopback'},'http://router.test:23456/#token=example%20value',false],
  [{scope:'loopback'},'http://127.0.0.1:18790/',true],
  [{scope:'loopback',https:'https://console.test/ui'},'https://console.test/ui',false],
  [{host:'127.0.0.1'},'http://127.0.0.1:23456/',false],
  [{host:'[::1]',scope:'loopback'},'http://[::1]:23456/',false],
  [{host:'[fd00::3]',scope:'loopback'},'http://127.0.0.1:18790/',true]
]) {
  const [args,url,hint] = opt, el = run(args);
  for (const link of ['open-btn','direct-btn','launch-btn']) assert.equal(el(link).href,url,link);
  assert.equal(el('loopback-hint').style.display==='block',hint);
  if (hint) assert.equal(el('loopback-tunnel').textContent, 'ssh -N -L 127.0.0.1:18790:127.0.0.1:23456 root@'+(args.host?'fd00::3':'router.test'));
}
const stopped = run({state:{gateway_failed:true, gateway_exit_code:127}});
assert.equal(stopped('open-btn').href,undefined);
assert.match(stopped('loading').innerHTML,/check_exec/);
const conflict = run({state:{gateway_failed:true,gateway_error:'<locked>'}});
assert.equal(conflict('open-btn').href,undefined);
assert.match(conflict('loading').innerHTML,/&lt;locked&gt;/);
console.log('ok');
JS
