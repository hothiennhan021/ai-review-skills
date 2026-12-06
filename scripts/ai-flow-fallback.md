# Standalone CLI Fallbacks (Load ONLY if `ai-flow.ps1` is absent)

Hierarchy Law (`Claude > Codex > Gemini`): Whenever >= 2 models participate, higher-ranked models NEVER edit source files directly -- they strictly architect, audit, rule, and verify; the lowest-ranked active model executes edits (`Gemini Carbon` retains full evidence-based re-analysis/rebuttal authority). All PS 5.1 commands use `cmd --% /d /s /c` (check `$LASTEXITCODE -eq 0` immediately after; write `in.md` via `[System.IO.File]::WriteAllText($p, $s, [System.Text.UTF8Encoding]::new($false))`; forbid `'%'` in redirected file paths).

## 1. Claude CLI (`claude.exe`)
- **Pure-Brain (`0-tool`, run from `C:\Users\Public\ai-flow-clean-cwd\empty` ONLY when 100% of target files are untruncated in `in.md`)**:
  ```powershell
  cmd --% /d /s /c ""claude.exe" -p --tools="" --disable-slash-commands --strict-mcp-config --no-chrome --exclude-dynamic-system-prompt-sections --no-session-persistence --effort medium < in.md > out.md 2> err.log"
  if ($LASTEXITCODE -ne 0) { throw "claude failed ($LASTEXITCODE)" }
  ```
- **Scoped Read-Only Architect / Reviewer (run in `$ProjectDir` when full-file reads or callers outside slice/diff are needed)**:
  ```powershell
  cmd --% /d /s /c ""claude.exe" -p --permission-mode plan --tools="Read,Grep,Glob" --disable-slash-commands --strict-mcp-config --no-chrome --exclude-dynamic-system-prompt-sections --no-session-persistence --effort medium < in.md > out.md 2> err.log"
  if ($LASTEXITCODE -ne 0) { throw "claude review failed ($LASTEXITCODE)" }
  ```
- **Single-Worker Delegated Writer (`claude` skill ONLY; stage `$tmpIn`/`$tmpOut`/`$tmpErr` strictly in `$env:TEMP`, reject `'%'` in paths, and clean up in `finally`)**:
  ```powershell
  if ("$tmpIn$tmpOut$tmpErr" -match '[%"\r\n]') { throw "Unsafe temp path character" }
  cmd /d /s /c "`"claude.exe`" -p --permission-mode bypassPermissions --disable-slash-commands --strict-mcp-config --no-chrome --exclude-dynamic-system-prompt-sections --no-session-persistence --effort medium < `"$tmpIn`" > `"$tmpOut`" 2> `"$tmpErr`""
  if ($LASTEXITCODE -ne 0) { throw "claude write failed ($LASTEXITCODE)" }
  ```

## 2. Codex CLI (`codex.exe`, add `--skip-git-repo-check` on non-Git dirs; never `--full-auto`)
- **Read-Only Planner / Auditor**:
  ```powershell
  cmd --% /d /s /c ""codex.exe" exec -s read-only --ephemeral -c "mcp_servers={}" -c "plugins={}" -c "notify=[]" --disable plugins --disable apps --disable browser_use --disable computer_use --disable image_generation -c "model_reasoning_effort='medium'" -o out.md - < in.md > stdout.log 2> err.log"
  if ($LASTEXITCODE -ne 0) { throw "codex audit failed ($LASTEXITCODE)" }
  ```
- **Designated Workspace Writer (`claude-codex`, standalone `codex`, or `overnight-runner` Stage-2 quota failover)**:
  ```powershell
  cmd --% /d /s /c ""codex.exe" exec -s workspace-write -c "approval_policy='never'" --ephemeral -c "mcp_servers={}" -c "plugins={}" -c "notify=[]" --disable plugins --disable apps --disable browser_use --disable computer_use --disable image_generation -c "model_reasoning_effort='medium'" -o out.md - < in.md > stdout.log 2> err.log"
  if ($LASTEXITCODE -ne 0) { throw "codex write failed ($LASTEXITCODE)" }
  ```

## 3. Antigravity Headless CLI (`agy`, Bash / Cross-Platform for `agy-review`: `Claude > Gemini`)
```bash
set -euo pipefail
export MSYS2_ARG_CONV_EXCL='*'
AGY_BIN=$(command -v agy || echo "$LOCALAPPDATA/agy/bin/agy.exe"); mkdir -p .ai-workflow
EXCL=$(git rev-parse --git-path info/exclude 2>/dev/null || true); EXCL=${EXCL%$'\r'}; [ -n "$EXCL" ] && { mkdir -p "$(dirname "$EXCL")"; grep -qxF '.ai-workflow/' "$EXCL" 2>/dev/null || echo '.ai-workflow/' >> "$EXCL"; }
DIFF_REDACTED=$(node -e '
const fs=require("fs"),os=require("os"),path=require("path"),cp=require("child_process"),cr=require("crypto");
const ET="4b825dc642cb6eb9a060e54bf8d69288fbee4904",EB="e69de29bb2d1d6434b8b29ae775ad8c2e48c5391";
const re=/(?:^|\/)\.ai-workflow(?:\/|$)|(?:^|\/)\.env(?:\.|$)|\.(?:pem|key|pfx|p12)$/i,al=/(?:^|\/)\.env(?:\.[^/]+)?\.(?:example|sample|template|dist|schema)$/i;
const isSec=p=>re.test(p)&&!al.test(p),mx={maxBuffer:64*1024*1024,stdio:["ignore","pipe","pipe"]};
const git=(args,opt={})=>cp.execFileSync("git",args,{...mx,...opt});
const gitStr=(args,opt={})=>git(args,{encoding:"utf8",...opt}).replace(/\r?\n$/,"");
const tryGit=args=>{try{return gitStr(args);}catch{return "";}};
const top=tryGit(["rev-parse","--show-toplevel"])||process.cwd();
const subRaw=tryGit(["rev-parse","--show-prefix"]).replace(/\\/g,"/").replace(/^\/+|\/+$/g,"");
const sub=subRaw?subRaw+"/":"";
const gitIdxPath=tryGit(["rev-parse","--git-path","index"]);
const realIdx=gitIdxPath?path.resolve(process.cwd(),gitIdxPath):"";
const io=Buffer.allocUnsafe(65536),lfO=Buffer.allocUnsafe(65536),crO=Buffer.allocUnsafe(131072);
const mkP1=sz=>{const h=cr.createHash("sha1");h.update("blob "+sz+"\0");return{rawH:h,lfs:0,crlfs:0,cr:false,seen:0};};
const stepP1=(buf,n,st)=>{st.rawH.update(n===buf.length?buf:buf.subarray(0,n));st.seen+=n;for(let i=0;i<n;i++){const b=buf[i];if(b===10){st.lfs++;if(st.cr)st.crlfs++;}st.cr=(b===13);}};
const mkP2=(sz,st)=>{const lfL=sz-st.crlfs,crL=lfL+st.lfs,lfH=(st.crlfs>0&&lfL>0)?cr.createHash("sha1"):null,crH=(st.lfs>0&&crL!==sz&&crL>0)?cr.createHash("sha1"):null;if(lfH)lfH.update("blob "+lfL+"\0");if(crH)crH.update("blob "+crL+"\0");return{lfH,crH,hold:false};};
const stepP2=(buf,n,p2)=>{if(!p2.lfH&&!p2.crH)return;let li=0,ci=0;const fl=()=>{if(li>0){if(p2.lfH)p2.lfH.update(lfO.subarray(0,li));li=0;}if(ci>0){if(p2.crH)p2.crH.update(crO.subarray(0,ci));ci=0;}};for(let i=0;i<n;i++){const b=buf[i];if(p2.hold){if(b!==10){lfO[li++]=13;crO[ci++]=13;}p2.hold=false;}if(b===13)p2.hold=true;else{lfO[li++]=b;if(b===10){crO[ci++]=13;crO[ci++]=10;}else crO[ci++]=b;}if(li>=65500||ci>=131000)fl();}fl();};
const endP2=(p2,addH)=>{if(p2.hold){const c1=Buffer.from([13]);if(p2.lfH)p2.lfH.update(c1);if(p2.crH)p2.crH.update(c1);}if(p2.lfH)addH(p2.lfH.digest("hex"));if(p2.crH)addH(p2.crH.digest("hex"));};
const rawFileSha=f=>{const fd=fs.openSync(f,"r");try{const sz=fs.fstatSync(fd).size;if(sz<=0)return EB;const s1=mkP1(sz);let pos=0,nr=0;while((nr=fs.readSync(fd,io,0,io.length,pos))>0){stepP1(io,nr,s1);pos+=nr;}if(s1.seen!==sz)process.exit(1);return s1.rawH.digest("hex");}finally{fs.closeSync(fd);}};
const hashSecFile=(f,addH)=>{const fd=fs.openSync(f,"r");try{const sz=fs.fstatSync(fd).size;if(sz<=0)return;const s1=mkP1(sz);let pos=0,nr=0;while((nr=fs.readSync(fd,io,0,io.length,pos))>0){stepP1(io,nr,s1);pos+=nr;}if(s1.seen!==sz)process.exit(1);addH(s1.rawH.digest("hex"));if(s1.lfs>0){const p2=mkP2(sz,s1);pos=0;while((nr=fs.readSync(fd,io,0,io.length,pos))>0){stepP2(io,nr,p2);pos+=nr;}endP2(p2,addH);}}finally{fs.closeSync(fd);}};
const runBlob=(oid,onChunk)=>new Promise((res,rej)=>{const p=cp.spawn("git",["-C",top,"cat-file","blob",oid],{stdio:["ignore","pipe","pipe"]});p.on("error",rej);p.stdout.on("data",c=>onChunk(c));p.on("close",code=>code===0?res():rej(new Error("cat-file "+code)));});
const runBatch=(oids,addH)=>new Promise((res,rej)=>{const p=cp.spawn("git",["-C",top,"cat-file","--batch"],{stdio:["pipe","pipe","pipe"]});let q=Buffer.alloc(0),cnt=0;p.on("error",rej);p.stdout.on("data",c=>{q=q.length?Buffer.concat([q,c]):c;while(q.length){const nl=q.indexOf(10);if(nl<0)break;const hm=q.subarray(0,nl).toString("ascii").replace(/\r$/,"").match(/^([0-9a-f]{40})\s+blob\s+(\d+)$/);if(!hm)process.exit(1);const len=+hm[2],ds=nl+1;if(q.length<ds+len+1)break;if(q[ds+len]!==10)process.exit(1);const b=q.subarray(ds,ds+len);if(b.length){const s1=mkP1(b.length);stepP1(b,b.length,s1);addH(s1.rawH.digest("hex"));if(s1.lfs>0){const p2=mkP2(b.length,s1);stepP2(b,b.length,p2);endP2(p2,addH);}}q=q.subarray(ds+len+1);cnt++;}});p.on("close",code=>{(code===0&&q.length===0&&cnt===oids.length)?res():process.exit(1);});p.stdin.end(oids.join("\n")+"\n");});
async function calcSecShas(brefs){
  const shas=new Set(),addH=h=>{if(h&&h!==EB)shas.add(h);},bs=[],big=[],seen=new Set();
  const qOid=(oid,sz)=>{if(sz>0&&oid!==EB&&!seen.has(oid)){seen.add(oid);addH(oid);if(sz<=8388608)bs.push(oid);else big.push([oid,sz]);}};
  for(const bref of brefs){
    if(!bref||bref===ET)continue;
    if(!tryGit(["-C",top,"rev-parse","-q","--verify",bref+"^{tree}"]))continue;
    const lt=gitStr(["-C",top,"-c","core.quotePath=false","ls-tree","--full-tree","-r","-l",bref]);
    for(const l of (lt?lt.split(/\r?\n/):[])){const m=l.match(/^\S+\s+blob\s+([0-9a-f]{40})\s+(\S+)\t(.+)$/);if(m&&isSec(m[3])){if(!/^\d+$/.test(m[2]))process.exit(1);qOid(m[1],+m[2]);}}
  }
  const stgOids=[],stgSeen=new Set(),stg=git(["-C",top,"-c","core.quotePath=false","ls-files","--stage","-z"]).toString("utf8").split("\0");
  for(const sl of stg){const sm=sl.match(/^(\S+)\s+([0-9a-f]{40})\s+\d+\t(.+)$/);if(sm&&sm[1]!=="160000"&&isSec(sm[3])&&sm[2]!==EB&&!seen.has(sm[2])&&!stgSeen.has(sm[2])){stgSeen.add(sm[2]);stgOids.push(sm[2]);}}
  if(stgOids.length){
    const chk=cp.execFileSync("git",["-C",top,"cat-file","--batch-check"],{...mx,stdio:["pipe","pipe","pipe"],input:stgOids.join("\n")+"\n",encoding:"utf8"}).trim().split(/\r?\n/).filter(Boolean);
    if(chk.length!==stgOids.length)process.exit(1);
    for(const cl of chk){const cm=cl.match(/^([0-9a-f]{40})\s+blob\s+(\d+)$/);if(!cm)process.exit(1);qOid(cm[1],+cm[2]);}
  }
  if(bs.length)await runBatch(bs,addH);
  for(const [oid,sz] of big){const s1=mkP1(sz);await runBlob(oid,c=>stepP1(c,c.length,s1));if(s1.seen!==sz)process.exit(1);addH(s1.rawH.digest("hex"));if(s1.lfs>0){const p2=mkP2(sz,s1);await runBlob(oid,c=>stepP2(c,c.length,p2));endP2(p2,addH);}}
  const lf=git(["-C",top,"ls-files","-z","--cached","--others"]).toString("utf8").split("\0");
  for(const f of lf){if(!f||!isSec(f))continue;const fp=path.join(top,f);if(fs.existsSync(fp)&&fs.lstatSync(fp).isFile())hashSecFile(fp,addH);}
  return shas;
}
function mkTmp(tag){return path.join(os.tmpdir(),"agy-fb-"+process.pid+"-"+tag+"-"+cr.randomBytes(6).toString("hex"));}
function scrubTree(treeSha,secShas,provSet){
  if(!treeSha||treeSha===ET)return ET;
  const rels=[],lt=git(["-c","core.quotePath=false","ls-tree","-r","-z",treeSha,"--","."]).toString("utf8").split("\0");
  for(const rec of lt){if(!rec)continue;const m=rec.match(/^\S+\s+blob\s+([0-9a-f]{40})\t(.+)$/);if(m&&(isSec(m[2])||secShas.has(m[1])||provSet.has(m[2])))rels.push(":(literal)"+sub+m[2]);}
  if(!rels.length)return treeSha;
  const idx=mkTmp("scidx"),ps=mkTmp("scps"),env={...process.env,GIT_INDEX_FILE:idx};
  try{
    fs.writeFileSync(ps,rels.join("\0")+"\0");
    git(["-C",top,"read-tree",treeSha],{env});
    git(["-C",top,"rm","--cached","-f","-q","--ignore-unmatch","--pathspec-from-file="+ps,"--pathspec-file-nul"],{env});
    return gitStr(["-C",top,"write-tree"],{env});
  }finally{for(const x of [idx,idx+".lock",ps])try{fs.unlinkSync(x);}catch{}}
}
function getProvSet(t1,t2){
  const pset=new Set(),raw=git(["-c","core.quotePath=false","diff","--no-ext-diff","--no-textconv","--raw","--no-abbrev","--relative","-M25%","-C25%","--find-copies-harder","-z",t1,t2,"--","."]).toString("utf8").split("\0");
  for(let i=0;i<raw.length;){const meta=raw[i++];if(!meta)continue;const mp=meta.replace(/^:/,"").trim().split(/\s+/),s1=mp[2]||"",s2=mp[3]||"",st=mp[4]||"";
    if(st.startsWith("R")||st.startsWith("C")){const p1=raw[i++]||"",p2=raw[i++]||"",sec1=isSec(p1),sec2=isSec(p2),ne=(s1!==EB&&s2!==EB);if(sec1){pset.add(p1);if(ne)pset.add(p2);}if(sec2){pset.add(p2);if(ne)pset.add(p1);}}
    else{const p1=raw[i++]||"";if(isSec(p1))pset.add(p1);}
  }
  return pset;
}
function buildWtTree(baseTree,secShas){
  const idx=mkTmp("wtidx"),excl=mkTmp("wtexcl"),ps=mkTmp("wtps"),ups=mkTmp("wtups"),env={...process.env,GIT_INDEX_FILE:idx};
  try{
    if(realIdx&&fs.existsSync(realIdx))fs.copyFileSync(realIdx,idx);
    const realExclPath=tryGit(["rev-parse","--git-path","info/exclude"]),realExcl=(realExclPath&&fs.existsSync(path.resolve(process.cwd(),realExclPath)))?fs.readFileSync(path.resolve(process.cwd(),realExclPath),"utf8"):"";
    fs.writeFileSync(excl,realExcl+"\n.ai-workflow/\n");
    const rmSet=new Set(),stg=git(["-c","core.quotePath=false","ls-files","--stage","-z","--","."],{env}).toString("utf8").split("\0");
    const idxPaths=[];
    for(const sl of stg){const m=sl.match(/^\S+\s+([0-9a-f]{40})\s+\d+\t(.+)$/);if(!m)continue;idxPaths.push(m[2]);if(isSec(m[2])||secShas.has(m[1]))rmSet.add(m[2]);}
    const chg=(baseTree!==ET)?git(["-c","core.quotePath=false","diff-index","--relative","--name-only","-z",baseTree,"--","."],{env}).toString("utf8").split("\0"):idxPaths;
    for(const mf of chg){if(!mf||rmSet.has(mf))continue;if(isSec(mf)){rmSet.add(mf);continue;}if(fs.existsSync(mf)&&fs.lstatSync(mf).isFile()&&secShas.has(rawFileSha(mf)))rmSet.add(mf);}
    if(rmSet.size){fs.writeFileSync(ps,[...rmSet].map(p=>":(literal)"+sub+p).join("\0")+"\0");git(["-C",top,"rm","--cached","-f","-q","--ignore-unmatch","--pathspec-from-file="+ps,"--pathspec-file-nul"],{env});}
    if(idxPaths.some(p=>!rmSet.has(p)))git(["-c","core.safecrlf=false","-c","core.excludesFile="+excl,"add","-u","--","."],{env});
    const uAll=git(["-c","core.quotePath=false","-c","core.excludesFile="+excl,"ls-files","-z","--others","--exclude-standard","--","."],{env}).toString("utf8").split("\0");
    let uCount=0;const uSafe=[];
    for(const uf of uAll){if(!uf||isSec(uf))continue;if(!fs.existsSync(uf)||!fs.lstatSync(uf).isFile())continue;if(secShas.has(rawFileSha(uf)))continue;uCount++;if(uCount<=50)uSafe.push(":(literal)"+sub+uf);}
    if(uSafe.length){fs.writeFileSync(ups,uSafe.join("\0")+"\0");git(["-C",top,"-c","core.safecrlf=false","-c","core.excludesFile="+excl,"add","--pathspec-from-file="+ups,"--pathspec-file-nul"],{env});}
    return {wtTree:gitStr(["-C",top,"write-tree"],{env}),uCount};
  }finally{for(const x of [idx,idx+".lock",excl,ps,ups])try{fs.unlinkSync(x);}catch{}}
}
const unq=(h,px)=>{h=h.trim();if(h==="/dev/null")return "";if(h.startsWith("\"")&&h.endsWith("\""))h=h.slice(1,-1).replace(/\\"/g,"\"").replace(/\\\\/g,"\\");return h.startsWith(px)?h.slice(px.length):"";};
const pemSet=txt=>{const st=new Set();let on=false,n=0;for(const l of txt.split(/\r?\n/)){n++;if(l.indexOf("PRIVATE KEY-----")<0){if(on)st.add(n);continue;}const sl=/-----BEGIN [A-Z ]*PRIVATE KEY-----.*-----END [A-Z ]*PRIVATE KEY-----/.test(l),b=sl||/^\s*[+\- ]?\s*-----BEGIN [A-Z ]*PRIVATE KEY-----\s*$/.test(l),e=sl||/^\s*[+\- ]?\s*-----END [A-Z ]*PRIVATE KEY-----\s*$/.test(l);if(on||b)st.add(n);if(b&&!e)on=true;else if(e)on=false;}return st;};
const getSet=(ref,p)=>{if(!ref||ref===ET||!p)return new Set();try{const t=gitStr(["show",ref+":./"+p]);return t.includes("PRIVATE KEY-----")?pemSet(t):new Set();}catch(e){if(e&&e.code==="ERR_CHILD_PROCESS_STDIO_MAXBUFFER")process.exit(1);return new Set();}};
(async()=>{
  const baseTree=tryGit(["rev-parse","-q","--verify","HEAD^{tree}"])||ET;
  let secShas=await calcSecShas([baseTree]);
  const {wtTree,uCount}=buildWtTree(baseTree,secShas);
  let prov=getProvSet(baseTree,wtTree),cOld=scrubTree(baseTree,secShas,prov),cNew=scrubTree(wtTree,secShas,prov);
  let diff=gitStr(["-c","core.quotePath=false","-c","diff.noprefix=false","-c","diff.mnemonicPrefix=false","diff","--no-ext-diff","--no-textconv","--no-renames","--relative",cOld,cNew,"--","."]);
  if(uCount>50)diff+=(diff?"\n":"")+"[UNTRACKED_CAP_REACHED: "+(uCount-50)+" additional untracked files exist; inspect via Read/Glob before clean sign-off]";
  if(!diff&&tryGit(["rev-parse","-q","--verify","origin/main"])&&tryGit(["rev-parse","-q","--verify","HEAD"])){
    const mb=tryGit(["merge-base","origin/main","HEAD"]),mbTree=mb?(tryGit(["rev-parse","-q","--verify",mb+"^{tree}"])||ET):ET;
    secShas=await calcSecShas([mbTree,baseTree]);
    prov=getProvSet(mbTree,baseTree);cOld=scrubTree(mbTree,secShas,prov);cNew=scrubTree(baseTree,secShas,prov);
    diff=gitStr(["-c","core.quotePath=false","-c","diff.noprefix=false","-c","diff.mnemonicPrefix=false","diff","--no-ext-diff","--no-textconv","--no-renames","--relative",cOld,cNew,"--","."]);
  }
  if(!diff)return;
  let oSet=new Set(),nSet=new Set(),oLn=0,nLn=0,rO=0,rN=0;
  let s=diff.split(/\r?\n/).map(l=>{let m;if(l.startsWith("diff --git ")){rO=0;rN=0;oSet=new Set();nSet=new Set();return l;}const act=(rO>0||rN>0);if(!act&&(m=l.match(/^---\s+(.+)$/))){oSet=getSet(cOld,unq(m[1],"a/"));return l;}if(!act&&(m=l.match(/^\+\+\+\s+(.+)$/))){nSet=getSet(cNew,unq(m[1],"b/"));return l;}if(!act&&(m=l.match(/^@@\s+-(\d+)(?:,(\d+))?\s+\+(\d+)(?:,(\d+))?\s+@@/))){oLn=+m[1];rO=m[2]!==undefined?+m[2]:1;nLn=+m[3];rN=m[4]!==undefined?+m[4]:1;return l;}if(act){if(l.startsWith("-")&&rO>0){const r=oSet.has(oLn)?"-[REDACTED_PRIVATE_KEY]":l;oLn++;rO--;return r;}if(l.startsWith("+")&&rN>0){const r=nSet.has(nLn)?"+[REDACTED_PRIVATE_KEY]":l;nLn++;rN--;return r;}if(l.startsWith(" ")&&rO>0&&rN>0){const r=(oSet.has(oLn)||nSet.has(nLn))?" [REDACTED_PRIVATE_KEY]":l;oLn++;nLn++;rO--;rN--;return r;}}return l;}).join("\n");
  s=s.replace(/([a-zA-Z][a-zA-Z0-9+.-]*:\/\/[^/\s:@]+:)[^@\s/]+(@)/g,"$1[REDACTED]$2").replace(/-----BEGIN [A-Z ]*PRIVATE KEY-----[^\r\n]*?-----END [A-Z ]*PRIVATE KEY-----/g,"[REDACTED_PRIVATE_KEY]").replace(/^[+\- ]?[ \t]*-----BEGIN [A-Z ]*PRIVATE KEY-----[ \t]*\r?$(?:(?!^(?:diff --git |@@ |\+\+\+ |--- ))[\s\S])*?^[+\- ]?[ \t]*-----END [A-Z ]*PRIVATE KEY-----[ \t]*\r?$/gm,m=>{const ls=m.split(/\r?\n/),kp=/^[+\- ]/.test(ls[0]||"");return ls.map(x=>kp?x.replace(/^([+\- ]?).*$/,"$1[REDACTED_PRIVATE_KEY]"):"[REDACTED_PRIVATE_KEY]").join("\n");}).replace(/^((?:[^\r\n:]+:\d+:[ \t]*)?[+-]?[ \t]*(?:export[ \t]+)?[A-Z0-9_]*(?:PASSWORD|PASSWD|PWD|SECRET|API_KEY|APIKEY|ACCESS_TOKEN|AUTH_TOKEN|PRIVATE_KEY|CLIENT_SECRET)[A-Z0-9_]*[ \t]*=[ \t]*)(?!(?:your_|example|demo|<|\[REDACTED|[ \t]*\r?$))[^\r\n#]+/gim,"$1[REDACTED]").replace(/((?:;|")[ \t]*(?:Password|Pwd|ApiKey|Api_Key|Secret|AccessToken)[ \t]*=[ \t]*)[^;"\r\n]+/gi,"$1[REDACTED]").replace(/("(?:password|appPassword|apiKey|api_key|client_secret|access_token|private_key)"[ \t]*:[ \t]*)"[^"]{4,}"/gi,"$1\"[REDACTED]\"").replace(/(gh[pousr]_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9_-]{20,}|AIza[0-9A-Za-z_-]{30,})/g,"[REDACTED_TOKEN]");
  process.stdout.write(s);
})().catch(()=>process.exit(1));
')
[ -n "$DIFF_REDACTED" ] || { echo "NO_CHANGES"; exit 0; }
{ printf '%s\n\n' "Read-only code review (NEVER edit files). Respect FIXED/REJECTED ledger items."; [ -f .ai-workflow/ISSUES_LEDGER.md ] && cat .ai-workflow/ISSUES_LEDGER.md && echo; printf '%s\n' "$DIFF_REDACTED"; } > .ai-workflow/AGY_IN.md
printf '%s' '{"type":"object","properties":{"ok":{"type":"boolean"},"items":{"type":"array","items":{"type":"object","properties":{"id":{"type":"string"},"s":{"type":"string","enum":["P0","P1","P2"]},"f":{"type":"string"},"w":{"type":"string"},"x":{"type":"string"}},"required":["id","s","f","w","x"],"additionalProperties":false}}},"required":["ok","items"],"additionalProperties":false}' > .ai-workflow/strict-schema.json
rm -f .ai-workflow/agy-raw.json
grep -q '[^[:space:]]' .ai-workflow/AGY_IN.md && "$AGY_BIN" --mode plan --disable-slash-commands --effort medium --output-format json --json-schema .ai-workflow/strict-schema.json < .ai-workflow/AGY_IN.md > .ai-workflow/agy-raw.json 2> .ai-workflow/agy.err || { cat .ai-workflow/agy.err >&2; exit 1; }
node -e 'const d=JSON.parse(require("fs").readFileSync(".ai-workflow/agy-raw.json","utf8")),s=d&&d.structured_output; if(!d||d.status!=="SUCCESS"||!s||typeof s.ok!=="boolean"||!Array.isArray(s.items)||s.ok!==(s.items.length===0))process.exit(1); for(const it of s.items){if(!it||typeof it!=="object"||Array.isArray(it))process.exit(1);const ks=Object.keys(it);if(ks.length!==5||!["id","s","f","w","x"].every(k=>typeof it[k]==="string"&&it[k].trim().length>0)||!["P0","P1","P2"].includes(it.s))process.exit(1);}' || { cat .ai-workflow/agy.err >&2; exit 1; }
# Delegated fix step (Claude > Gemini: Claude writes .ai-workflow/FIX_PLAN.md; Gemini applies valid fixes or returns Carbon proof rebuttal in response):
# grep -q '[^[:space:]]' .ai-workflow/FIX_PLAN.md && "$AGY_BIN" --mode auto --disable-slash-commands --effort medium --output-format json < .ai-workflow/FIX_PLAN.md > .ai-workflow/agy-fix.json 2> .ai-workflow/agy-fix.err || { cat .ai-workflow/agy-fix.err >&2; exit 1; }
# node -e 'const d=JSON.parse(require("fs").readFileSync(".ai-workflow/agy-fix.json","utf8")); if(!d||d.status!=="SUCCESS") process.exit(1);' || { cat .ai-workflow/agy-fix.err >&2; exit 1; }
```
