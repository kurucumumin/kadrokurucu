const fs = require('node:fs');
const vm = require('node:vm');
const assert = require('node:assert/strict');
const code = fs.readFileSync('web/kadro_version.js','utf8');
async function run(build, name='kadro_kurucu_app') {
  let check;
  const children=[];
  const doc={baseURI:'https://kadrokurucu.com/',hidden:false,body:{append: el=>children.push(el)},createElement:()=>({style:{},setAttribute(){},append(...nodes){this.nodes=nodes;},remove(){}}),addEventListener(){}};
  const ctx={document:doc,window:{addEventListener(){}},URL,AbortController,Date,Number,console,setTimeout:(fn,ms)=>{if(ms===4000)check=fn;return 1;},clearTimeout(){},setInterval(){},fetch:async()=>({ok:true,json:async()=>({app_name:name,version:'3.2.0',build_number:String(build)})})};
  vm.runInNewContext(code,ctx);
  await check();
  return children;
}
(async()=>{
  assert.equal((await run(31)).length,0);
  assert.equal((await run(30)).length,0);
  assert.equal((await run(32,'other_app')).length,0);
  assert.equal((await run(32)).length,1);
  console.log('PASS: equal/older build, foreign app and new build');
})().catch(e=>{console.error(e);process.exitCode=1;});
