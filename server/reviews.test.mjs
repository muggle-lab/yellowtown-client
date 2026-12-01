import test from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {readFile} from 'node:fs/promises';

const schools=JSON.parse(await readFile(new URL('../assets/anyang_institutions.json',import.meta.url)));
const [first, second]=schools.map(s=>s.kindercode);
const auth='http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:';
async function identity(action,body){
  const res=await fetch(auth+action+'?key=demo',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body)});
  assert.equal(res.status,200);
  return res.json();
}
async function call(token,code,method='GET',suffix='',body){
  return fetch('http://127.0.0.1:8787/schools/'+code+'/reviews'+suffix,{method,headers:{Authorization:'Bearer '+token,'Content-Type':'application/json'},body:body===undefined?undefined:JSON.stringify({body})});
}
test('two Firebase accounts share only eligible reviews and enforce ownership',async t=>{
  const users=[];
  const saved=[];
  t.after(async()=>{
    for(const [token,code,id] of saved) await call(token,code,'DELETE','/'+id);
    for(const user of users) await identity('delete',{idToken:user.idToken});
  });
  async function user(){
    const credentials={email:randomUUID()+'@example.test',password:randomUUID(),returnSecureToken:true};
    users.push(await identity('signUp',credentials));
    return (await identity('signInWithPassword',credentials)).idToken;
  }
  const a=await user(), b=await user(), message=randomUUID();
  const read=async(token,code)=>(await (await call(token,code)).json()).reviews;
  const status=async(request,expected)=>assert.equal((await request).status,expected);
  await status(call('invalid',first),401);
  await status(call(a,first,'POST','',message),201);
  const id=(await read(a,first)).find(r=>r.body===message).id;
  saved.push([a,first,id]);
  assert.equal(await read(b,first),null);
  await status(call(b,second,'POST','',message+'B'),201);
  const other=(await read(b,second)).find(r=>r.body===message+'B').id;
  saved.push([b,second,other]);
  assert.equal((await read(b,first)).find(r=>r.id===id).mine,false);
  assert.ok(!(await read(b,second)).some(r=>r.id===id));
  await status(call(b,first,'PATCH','/'+id,'changed'),404);
  await status(call(b,first,'DELETE','/'+id),404);
  await status(call(a,first,'PATCH','/'+id,message+' updated'),204);
  assert.ok((await read(b,first)).some(r=>r.body===message+' updated'));
  await status(call(b,first,'POST','/'+id+'/reports','부적절한 내용'),204);
  await status(call(a,first,'POST','/'+id+'/reports','self'),404);
  await status(call(a,first,'DELETE','/'+id),204);
  assert.ok(!(await read(b,first)).some(r=>r.id===id));
});
