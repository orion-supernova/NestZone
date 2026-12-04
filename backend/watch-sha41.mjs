import { SignJWT, importPKCS8 } from "jose";
import fs from "fs";
const SHA = process.argv[2];
const key = await importPKCS8(fs.readFileSync(process.env.HOME+"/.appstoreconnect/private_keys/AuthKey_DNP96CSMJ2.p8","utf8"),"ES256");
const sign = () => new SignJWT({aud:"appstoreconnect-v1"}).setProtectedHeader({alg:"ES256",kid:"DNP96CSMJ2",typ:"JWT"}).setIssuer("33ee1d05-040f-46ad-ae55-8cea58f58e0a").setIssuedAt().setExpirationTime("15m").sign(key);
const H = {"Content-Type":"application/json"};
const get = async p => { H.Authorization="Bearer "+await sign(); return (await fetch("https://api.appstoreconnect.apple.com"+p,{headers:H})).json(); };
const sleep = ms => new Promise(s=>setTimeout(s,ms));
const prod = (await get("/v1/ciProducts")).data.find(p=>p.attributes.name.includes("NestZone"));
const findRun = async () => (await get(`/v1/ciProducts/${prod.id}/buildRuns?sort=-number&limit=5`)).data.find(r=>r.attributes.sourceCommit?.commitSha===SHA);
let run;
for (let i=0;i<4 && !run;i++){ await sleep(60000); run = await findRun(); }
if (!run) {
  const wf = (await get(`/v1/ciProducts/${prod.id}/workflows`)).data.find(w=>w.attributes.name==="Default");
  const repo = (await get(`/v1/ciWorkflows/${wf.id}/repository`)).data;
  const stage = (await get(`/v1/scmRepositories/${repo.id}/gitReferences?limit=200`)).data.find(r=>r.attributes.name==="stage"&&r.attributes.kind==="BRANCH");
  H.Authorization="Bearer "+await sign();
  run = (await (await fetch("https://api.appstoreconnect.apple.com/v1/ciBuildRuns",{method:"POST",headers:H,body:JSON.stringify({data:{type:"ciBuildRuns",attributes:{},relationships:{workflow:{data:{type:"ciWorkflows",id:wf.id}},sourceBranchOrTag:{data:{type:"scmGitReferences",id:stage.id}}}}})})).json()).data;
  console.log("started run", run.attributes.number, "by hand");
} else console.log("auto run", run.attributes.number);
for (let i=0;i<70;i++){
  await sleep(60000);
  const r = (await get(`/v1/ciBuildRuns/${run.id}`)).data;
  if (r.attributes.executionProgress==="COMPLETE"){
    console.log("run", r.attributes.number, r.attributes.completionStatus);
    for (const a of (await get(`/v1/ciBuildRuns/${run.id}/actions`)).data){ console.log(a.attributes.name, a.attributes.completionStatus);
      for (const x of ((await get(`/v1/ciBuildActions/${a.id}/issues?limit=100`)).data||[])) if (x.attributes.issueType==="ERROR") console.log("  ERROR", x.attributes.message?.slice(0,300)); }
    process.exit(0);
  }
}
console.log("still running after 70 min");
