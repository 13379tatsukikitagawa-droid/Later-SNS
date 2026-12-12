(()=>{
const $=id=>document.getElementById(id), $$=(s,r=document)=>[...r.querySelectorAll(s)];
const dev=$('dev'), clamp=(v,a,b)=>Math.max(a,Math.min(b,v)), p2=n=>String(n).padStart(2,'0');
const sleep=ms=>new Promise(r=>setTimeout(r,ms));

/* ---------- 写真をはめる ---------- */
function fillPh(root=document){$$('img[data-ph]',root).forEach(im=>{const k=im.dataset.ph;if(PH[k])im.src=PH[k]})}
fillPh();

/* ---------- フィルムの粒 ---------- */
(()=>{const c=document.createElement('canvas');c.width=c.height=180;const x=c.getContext('2d'),d=x.createImageData(180,180);
  for(let i=0;i<d.data.length;i+=4){const v=Math.random()*255;d.data[i]=d.data[i+1]=d.data[i+2]=v;d.data[i+3]=40}
  x.putImageData(d,0,0);dev.style.setProperty('--grain',`url(${c.toDataURL()})`)})();

/* ---------- 画面サイズに合わせる ---------- */
let SC=1;
function fit(){
  const dock=$('dock').getBoundingClientRect().height;document.documentElement.style.setProperty('--dockH',(dock+4)+'px');
  const spec=$('spec');const specW=(getComputedStyle(spec).display!=='none'&&!spec.classList.contains('show'))?456:0;
  SC=Math.min(1,(innerHeight-dock-48)/852,(innerWidth-specW-28)/393);
  $('devwrap').style.transform=`scale(${SC})`;$('devcol').style.width=(393*SC)+'px';$('devcol').style.height=(852*SC+40)+'px';
  $('hlog').style.top=(852*SC+10)+'px';
}
addEventListener('resize',fit);

/* =========================================================
   触覚（iPhone の Safari では本物の振動が出る：iOS 18〜の switch を使う）
   ========================================================= */
const HP=window.__HP={
  sel:{ja:'コツ（えらんだ）',sw:'UISelectionFeedbackGenerator().selectionChanged()',t:[0],v:[8],a:.3},
  tap:{ja:'トン',sw:'UIImpactFeedbackGenerator(style: .light).impactOccurred()',t:[0],v:[12],a:.45},
  soft:{ja:'ふわっ',sw:'UIImpactFeedbackGenerator(style: .soft).impactOccurred()',t:[0],v:[10],a:.35},
  react:{ja:'ポン（タグで返した）',sw:'UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.7)',t:[0],v:[14],a:.5},
  shutter:{ja:'カシャッ',sw:'.rigid(1.0) → 0.07秒後 .light(0.6)',t:[0,70],v:[34,40,18],a:1},
  land:{ja:'トン（フィルムに入った）',sw:'UIImpactFeedbackGenerator(style: .medium).impactOccurred()',t:[0],v:[22],a:.7},
  light:{ja:'9:00：ふわ・ふわ・ふわ → ふくらむ',sw:'CHHapticPattern: transient(soft)×3・0.12秒おき → continuous 0.8秒（強さ0.2→0.7）',t:[0,120,240,420,560,700],v:[10,110,10,110,10,180,260],a:.9},
  dvWave:{ja:'現像液がひろがる：スーッ',sw:'DevelopReveal.ahap の 0〜0.7秒：continuous（強さ 0.10→0.35→0.15・鋭さ 0.10）',t:[0,140,280,420,560],v:[70,20,70,20,70],a:.3},
  dvShadow:{ja:'影が出た：トッ',sw:'DevelopReveal.ahap の transient（強さ 0.45・鋭さ 0.20）',t:[0],v:[14],a:.4},
  dvColor:{ja:'色が来た：トッ',sw:'DevelopReveal.ahap の transient（強さ 0.70・鋭さ 0.30）',t:[0],v:[20],a:.5},
  open:{ja:'ひらいた：トトトン',sw:'UINotificationFeedbackGenerator().notificationOccurred(.success)',t:[0,90,190],v:[16,60,16,60,40],a:1},
  post:{ja:'のせた：トトン',sw:'UINotificationFeedbackGenerator().notificationOccurred(.success)',t:[0,100],v:[18,70,30],a:.9},
  warn:{ja:'できない：トン、トン',sw:'UINotificationFeedbackGenerator().notificationOccurred(.warning)',t:[0,110],v:[22,90,22],a:.7},
  enter:{ja:'ブイッ（はじまる）',sw:'.heavy → CHHaptic continuous 0.35秒（強さ1.0・鋭さ0.2）',t:[0,60,120,180,240,300],v:[30,20,300],a:1},
};
const swl=document.createElement('label');swl.innerHTML='<input type="checkbox" switch>';swl.style.cssText='position:fixed;left:-9999px;top:0;opacity:0;pointer-events:none';document.body.appendChild(swl);
const canVib=()=>{try{return !navigator.userActivation||navigator.userActivation.hasBeenActive}catch(e){return true}};
/* 振動のために見えないスイッチを押す。フォーカスは動かさない（入力中のキーボードが閉じない・VoiceOverの位置が飛ばない） */
function ios(){const a=document.activeElement;try{swl.click()}catch(e){}
  const sw=swl.firstChild;if(document.activeElement===sw){try{if(a&&a!==document.body&&a.focus)a.focus({preventScroll:true});else sw.blur()}catch(e){}}}
let hlogTO=0,lastPt=null;
function logH(ja,sw){$('hlogT').textContent='触覚 ▸ '+ja;$('hlogC').textContent=sw;$('hlogIn').classList.add('on');clearTimeout(hlogTO);hlogTO=setTimeout(()=>$('hlogIn').classList.remove('on'),2400)}
function hap(n,o={}){const h=HP[n];if(!h)return;if(S.hapOff&&!o.force){logH('（振動オフ）'+h.ja,'');return}
  try{if(canVib()&&navigator.vibrate)navigator.vibrate(h.v)}catch(e){}
  h.t.forEach(d=>d?setTimeout(ios,d):ios());
  logH(h.ja,h.sw);
  if(h.a>=.7&&lastPt&&!o.norip)ripple();
  if(h.a>=1){dev.classList.remove('qk');void dev.offsetWidth;dev.classList.add('qk')}}
function ripple(){const r=document.createElement('i');r.className='rip';r.style.left=lastPt.x+'px';r.style.top=lastPt.y+'px';dev.appendChild(r);setTimeout(()=>r.remove(),600)}
dev.addEventListener('pointerdown',e=>{const b=dev.getBoundingClientRect();lastPt={x:(e.clientX-b.left)/SC,y:(e.clientY-b.top)/SC}},true);
/* ながおし：だんだん間かくが短く・強くなる（Opal の「Hold」） */
function ramp(){let p=0,alive=true,last=0;
  const loop=t=>{if(!alive)return;const gap=170-125*p;if(t-last>gap){last=t;ios();try{if(canVib()&&navigator.vibrate)navigator.vibrate(Math.round(4+26*p))}catch(e){}}requestAnimationFrame(loop)};
  requestAnimationFrame(loop);logH('ながおし：だんだん強く','CHHaptic continuous（強さ 0.15→1.0・鋭さ 0.3→0.8）＋ transient を 0.17→0.045秒おき');
  return{set:v=>p=v,stop:()=>{alive=false}}}

/* =========================================================
   時間（デモ用の時計）
   ========================================================= */
const S={time:'day',t:12*3600+30*60,shots:0,opened:0,posted:false,kept:false,postN:0,keepN:0,tags:[],front:false,story:null,obDone:false,mine:[]};
const TIMES={night:8*3600+45*60+48,morning:9*3600,day:12*3600+30*60};
const hm=t=>{t=((t%86400)+86400)%86400;return Math.floor(t/3600)+':'+p2(Math.floor(t/60)%60)};
const hms=s=>{s=Math.max(0,Math.floor(s));return Math.floor(s/3600)+':'+p2(Math.floor(s/60)%60)+':'+p2(s%60)};
const hmShort=s=>{s=Math.max(0,s);return Math.floor(s/3600)+':'+p2(Math.floor(s/60)%60)};
const toOpen=()=>S.t<9*3600?9*3600-S.t:(86400-S.t)+9*3600;
const toLightsOut=()=>86400-S.t;
const FIRST_SHOT_T=()=>S.firstShotAt??S.t;

function setTime(k){S.time=k;S.t=TIMES[k];dev.classList.remove('t-night','t-morning','t-day');dev.classList.add('t-'+k);
  $$('[data-time]').forEach(b=>b.classList.toggle('on',b.dataset.time===k));
  if(k==='night'){S.shots=0;S.shotLog=[]}
  S.devPreview=null;$$('.dock [data-dp]').forEach(x=>x.classList.remove('on'));
  render();}
function auraLevel(){if(S.time==='night')return 0;const frac=clamp((86400-S.t)/(15*3600),0,1);return .18+.62*frac}

/* ---------- 毎秒 ---------- */
setInterval(()=>{S.t++;tick()},1000);
function tick(){
  $('clk').textContent=hm(S.t);window.__feedTick&&window.__feedTick();
  const night=S.time==='night'&&S.t<9*3600;
  if(night){$('veilT').textContent=hms(9*3600-S.t);$('diT').textContent=hmShort(9*3600-S.t);$('accN').textContent=hms(9*3600-S.t);
    $('laT')&&cur==='lock'&&($('laS').textContent='あと '+hms(9*3600-S.t));}
  else{
    if(S.shots>0){$('accN').textContent=hms(toOpen());$('diT').textContent=hmShort(toOpen())}
    else{$('accN').textContent=hms(toLightsOut())}
  }
  $('dvN').textContent=hms(night?9*3600-S.t:(S.shots?toOpen():toLightsOut()));
  if(cur==='td'&&$('tdCd')&&tripNowDay(TRIP)){const v=durH(toOpenTrip());if($('tdCd').innerHTML!==v)$('tdCd').innerHTML=v;$('tdPg').style.width=(tdPg()*100).toFixed(2)+'%'}if(cur==='trip'&&$('trCd'))$('trCd').textContent=hmShort(toOpenTrip());if($('devN'))$('devN').textContent=hmShort(devRemain());   // v145：秒は出さない（せかさない）
  $('wgN').textContent=hmShort(night?9*3600-S.t:toOpen());
  document.documentElement.style.setProperty('--x',0);
}

/* =========================================================
   画面の切りかえ
   ========================================================= */
let cur='home';let dockbar=null;
const SCR={tpv:'s-tpv',rc:'s-rc',td:'s-td',nt:'s-nt',dev:'s-dev',tc:'s-tc',wg:'s-wg',open:'s-open',ob:'s-ob',lock:'s-lock',gm:'s-gm',home:'s-home',story:'s-story',tag:'s-tag',cam:'s-cam',rv:'s-rv',share:'s-share',inv:'s-inv',pf:'s-pf',fp:'s-fp',trip:'s-trip'};
/* 1つのしぐさに振動は1回：シートを出すときは「スッ」だけ。画面を移るときにシートをしまっても鳴らさない */
const SHEETS=['fr','dv','loc','ic','tm','st','day','mu','tq','jn','os','me','hp','pe','ct','fpm','pin'];
function go(n,opt={}){
  ['iosAlert','cfm'].forEach(id=>{const ia=document.getElementById(id);ia&&ia.classList.remove('on')});
  if(typeof pvReset==='function')pvReset();   // v146：画面を移る時は、大きく見ていたピンもしまう
  if(SHEETS.includes(n)){openSheet(n);return}
  if(n==='nt'&&cur!=='nt')S.ntFrom=cur;
  closeSheets(true);
  if(!SCR[n])return;
  if(n==='cam'&&S.time==='night'&&S.t<9*3600){hap('warn');return}
  $$('.scr.on').forEach(s=>s.classList.remove('on'));if(n!=='home'){const c=$('stChip');c&&c.classList.remove('on')}
  const el=$(SCR[n]);void el.offsetWidth;el.classList.add('on');cur=n;
  $$('[data-go]').forEach(b=>{if(b.closest('.dock'))b.classList.toggle('on',b.dataset.go===n)});
  dockbar&&dockbar.classList.remove('min');ENTER[n]&&ENTER[n](opt);render();
  window.__tagSync&&window.__tagSync();
}
const ENTER={};
document.addEventListener('click',e=>{
  const g=e.target.closest('[data-go]');
  if(g&&g.closest('.tabi.on')){const sc=cur==='home'?$('feed'):cur==='trip'?$('s-trip').querySelector('.tps'):null;if(sc&&sc.scrollTop>4)sc.scrollTo({top:0,behavior:REDUCE?'auto':'smooth'});
    const t=g.closest('.tabi');t.classList.remove('pop');void t.offsetWidth;t.classList.add('pop');return}   // v143：いまのタブをもう一度押すと、いちばん上へ（iOSと同じ）
  if(g){e.preventDefault();if(!g.closest('.dock')&&!SHEETS.includes(g.dataset.go))hap(g.closest('.tabi')?'sel':'tap');go(g.dataset.go);return}
  const o=e.target.closest('[data-open]');if(o){openSheet(o.dataset.open);return}
  const c=e.target.closest('[data-close]');if(c){closeSheets();return}
  const t=e.target.closest('[data-time]');if(t){setTime(t.dataset.time);if(t.dataset.time==='morning')go('lock');else go('home');return}
});

/* =========================================================
   共通の描画
   ========================================================= */
function render(){
  const night=S.time==='night'&&S.t<9*3600;window.__renderFeed&&window.__renderFeed();
  dev.style.setProperty('--aura',auraLevel());
  $('aura').style.opacity=auraLevel();
  // Dynamic Island（Live Activity）
  $('di').classList.toggle('live',(cur==='home'||cur==='trip'||cur==='pf')&&(night||S.shots>0));
  // #ボタン
  $('hashLens').classList.toggle('off',night||S.shots>=3);
  // アクセサリ
  const sl=$$('#accSlots i');
  sl.forEach((s,i)=>{s.classList.toggle('f',night?true:i<S.shots)});
  $('accM').textContent=night?'9:00まで':(S.shots>0?'ひらくまで':'24:00まで');
  if(night){$('accT').textContent='今日のフィルム';$('accS').textContent='9:00から撮れる'}
  else if(S.shots===0){$('accT').textContent='今日のフィルム';$('accS').textContent='24:00まで、あと3枚撮れる'}
  else if(S.shots<3){$('accT').textContent=`今日のフィルム ${S.shots}/3`;$('accS').textContent='あしたの9:00にひらく'}
  else{$('accT').textContent='今日のフィルム 3/3';$('accS').textContent='ぜんぶ撮った。あしたの9:00に'}
  // あなたのきのう
  const ys=$$('#ystack i');ys.forEach((y,i)=>y.classList.toggle('open',i<S.opened));
  $('ylk').style.display=S.opened>=3?'none':'grid';
  const mg=$('mineGo');
  if(night){$('mineSub').textContent='9:00から撮れる';mg.textContent='9:00から';mg.className='pill ghost';}
  else if(S.opened===0){$('mineSub').textContent='今日1枚撮ると、1枚ひらく';mg.textContent='撮る';mg.className='pill lime'}
  else{const rest=3-S.opened;const done=[S.postN?`${S.postN}枚のせた`:'',S.keepN?`${S.keepN}枚は自分だけ`:''].filter(Boolean).join(' · ')||`${S.opened}枚ひらいた`;
    $('mineSub').innerHTML=done+'<br>'+(rest>0?`あと${rest}枚は、撮るたびにひらく`:'きのうは、ぜんぶひらいた');
    if(S.shots>=3){mg.textContent='また明日';mg.className='pill ghost'}else{mg.textContent='撮る';mg.className='pill lime'}}
  tick();
}

/* =========================================================
   オープニング
   ========================================================= */
ENTER.open=()=>{const s=$('s-open');s.classList.remove('go');void s.offsetWidth;s.classList.add('go');
  setTimeout(()=>{if(cur==='open')hap('soft')},420);setTimeout(()=>{if(cur==='open')hap('tap')},1000);
  setTimeout(()=>{if(cur==='open')go('ob')},2600)};

/* =========================================================
   はじめての設定 v142：v132の儀式 × v141のフィルム
   0 Apple（v143：プリントは自動で出てくる）→ 1 NAME → 2 TAG → 3 FRIENDS → 4 NOTICE → 5 長押しで、あしたへ → 白いLattag → Home
   ・主役は全部の段で同じ1枚。白いフチのプリント（v132）。9:00まで見えない（v141）
   ・振動は1つのしぐさに1回：さわる（まだ見えない）／シールが貼られた瞬間／申請／1時間ごとのカチ／9:00／最後のブイッ
   ========================================================= */
const sOb=$('s-ob'), film=$('obFilm'), fin=film.querySelector('.obf-in');
const OB=window.__ob={st:0,shot:false,appleName:'たつき',name:'たつき',id:'tatsuki',idTouched:false,idState:'ok',tags:[],fr:[],mailHide:true,ava:false,notif:false,ticks:0,tickPow:[]};
const OB_TAKEN=['yui','mio','rena','kai','yoko','saki','riko','tatsu','hana','yuki','aoi','sakura','mei','rin','miku','lattag','admin','film'];
let obi=0, obTO=[];
const obLater=(f,ms)=>{const t=setTimeout(f,ms);obTO.push(t);return t};
const OBE={};
const REDUCE=matchMedia('(prefers-reduced-motion: reduce)').matches;
Object.assign(HP,{
  req:{ja:'トトン（申請した）',sw:'UINotificationFeedbackGenerator().notificationOccurred(.success)',t:[0,100],v:[18,70,30],a:.9}});

/* ---------- 名前 → ID（ひらがな・カタカナをローマ字に） ---------- */
const KANA=(()=>{const m={};const rows={'':'aiueo',k:'かきくけこ',s:'さしすせそ',t:'たちつてと',n:'なにぬねの',h:'はひふへほ',m:'まみむめも',r:'らりるれろ',g:'がぎぐげご',z:'ざじずぜぞ',d:'だぢづでど',b:'ばびぶべぼ',p:'ぱぴぷぺぽ'};
  'あいうえお'.split('').forEach((c,i)=>m[c]='aiueo'[i]);'ぁぃぅぇぉ'.split('').forEach((c,i)=>m[c]='aiueo'[i]);
  for(const [k,cs] of Object.entries(rows)){if(!k)continue;cs.split('').forEach((c,i)=>m[c]=k+'aiueo'[i])}
  Object.assign(m,{'し':'shi','ち':'chi','つ':'tsu','ふ':'fu','じ':'ji','ぢ':'ji','づ':'zu','や':'ya','ゆ':'yu','よ':'yo','わ':'wa','を':'wo','ん':'n','ゔ':'vu'});return m})();
function romaji(str){
  const s=[...(str||'').normalize('NFKC').toLowerCase()].map(c=>{const k=c.codePointAt(0);return k>=0x30A1&&k<=0x30F6?String.fromCodePoint(k-0x60):c});
  let out='';
  for(let i=0;i<s.length;i++){const c=s[i],nx=s[i+1];
    if(c==='っ'){const r=KANA[nx]||'';out+=r.startsWith('ch')?'t':(r[0]&&!'aiueo'.includes(r[0])?r[0]:'');continue}
    if(c==='ー')continue;
    let r=KANA[c];
    if(r===undefined){if(/[a-z0-9._]/.test(c))out+=c;continue}
    if('ゃゅょ'.includes(nx)&&r.endsWith('i')&&r.length>1){const st=r.slice(0,-1),v={'ゃ':'a','ゅ':'u','ょ':'o'}[nx];r=/(sh|ch|j)$/.test(st)?st+v:st+'y'+v;i++}
    out+=r}
  return out}
window.__obRomaji=romaji;
const cleanId=v=>(v||'').normalize('NFKC').toLowerCase().replace(/[^a-z0-9._]/g,'').slice(0,20);
function idFromName(n){let b=cleanId(romaji(n));if(!b)return '';if(b.length<3)b+='26';return b.slice(0,20)}

/* ---------- v132：みんなのきのう（サインインのうしろの写真の壁） ---------- */
(()=>{const P='abcdef';const st=document.createElement('style');st.textContent=[...P].map(p=>`.ob-wall .p-${p} i{background-image:url(${PH[p]})}`).join('');document.head.appendChild(st);
  let h='';for(let c=0;c<4;c++){let col='';for(let k=0;k<14;k++){const p=P[(c*3+k*5)%6],m=(c+k)%3===0;col+=`<div class="w p-${p}${m?' m':''}" style="--r:${(((c*7+k*11)%9)-4)*1.1}deg"><i></i></div>`}h+=`<div class="col">${col}</div>`}
  $('obWall').innerHTML=h})();

/* ---------- 0 サインイン：画面をひらくと、プリントがスロットから出てくる（v132の動き）。中身は9:00まで見えない
   v143：「撮ってみて」はなくした。サインインの前にカメラの許可を聞かずにすむ。自分で起こしたことではないので振動もなし ---------- */
function obEject(delay){if(REDUCE||!fin.animate)return;sOb.classList.add('ejecting');
  const an=fin.animate([{transform:'translateY(-100%)',clipPath:'inset(100% 0 0 0)'},{transform:'translateY(3%)',clipPath:'inset(0 0 0 0)',offset:.82},{transform:'none',clipPath:'inset(0 0 0 0)'}],{duration:1000,delay,easing:'cubic-bezier(.33,.1,.3,1)',fill:'backwards'});
  an.id='eject';an.onfinish=an.oncancel=()=>sOb.classList.remove('ejecting')}
film.addEventListener('click',()=>{if(!film.classList.contains('seal')||sOb.classList.contains('ejecting'))return;hap('warn');
  film.classList.remove('wob');void film.offsetWidth;film.classList.add('wob')});
film.addEventListener('animationend',e=>{if(e.animationName==='wob')film.classList.remove('wob')});

/* ---------- Sign in with Apple：動くリングのロゴボタン（v132）＋ メールはかくす ---------- */
const siwa=$('siwa'), apl=$('obApple');
function siwaClose(){siwa.classList.remove('on');siwa.setAttribute('aria-hidden','true');apl.classList.remove('go');obLater(()=>siwa.classList.remove('fid','ok'),450)}
apl.onclick=()=>{if(!OB.shot)return;hap('tap');apl.classList.remove('ok');apl.classList.add('go');siwa.classList.toggle('noemail',OB.mailHide);siwa.classList.remove('fid','ok');siwa.classList.add('on');siwa.setAttribute('aria-hidden','false')};
$('siwaX').onclick=siwaClose;
$$('#siwa [data-em]').forEach(b=>b.onclick=()=>$$('#siwa [data-em]').forEach(x=>x.classList.toggle('on',x===b)));
$('siwaGo').onclick=()=>{siwa.classList.add('fid');
  obLater(()=>siwa.classList.add('ok'),750);
  obLater(()=>{siwaClose();apl.classList.add('ok');OB.name=OB.appleName;OB.id=idFromName(OB.name)||'tatsuki';OB.idTouched=false;nameSync(true)},1250);
  obLater(()=>obShow(1,1),1650)};
/* オン（はじめから）＝Lattagはメールを頼まない（requestedScopes = [.fullName]）。オフ＝iOSのシートで「共有／非公開」をえらぶ */
$('obMail').onclick=()=>{OB.mailHide=!OB.mailHide;const m=$('obMail');m.classList.toggle('on',OB.mailHide);m.setAttribute('aria-checked',String(OB.mailHide));hap('sel')};

/* ---------- 1 NAME：アイコンの丸（v132）＋ 名前はAppleから・IDは自動（v141） ---------- */
const nameIn=$('obNameIn'), idIn=$('obIdIn'), ava=$('obAva');
const AVG=['g-yo','g-re','g-mi','g-ri','g-sa','g-ka'];
function avaSync(){const n=OB.name.trim();$('obAvaI').textContent=n?[...n][0]:'';
  const g=AVG[[...n].reduce((a,c)=>a+c.codePointAt(0),0)%AVG.length];AVG.forEach(c=>ava.classList.toggle(c,c===g));
  ava.classList.toggle('img',OB.ava);ava.style.backgroundImage=OB.ava?`url(${PH.c})`:''}
ava.onclick=()=>{OB.ava=!OB.ava;avaSync();hap('sel')};
function filmName(){const n=OB.name.trim();const el=$('obfName');el.textContent=n;el.style.fontSize=Math.min(40,Math.max(13,150/Math.max(1,[...n].length)))+'px'}   /* 長い名前は字を小さくして、右下の「9:00」にぶつけない */
function nameSync(full){nameIn.value=OB.name;idIn.value=OB.id;filmName();nameDeco();avaSync();if(full)idCheck(true);ctaName()}
function nameDeco(){const lab=nameIn.closest('.obx');lab.classList.toggle('apple',OB.name===OB.appleName&&!!OB.name);lab.classList.toggle('has',!!nameIn.value);
  const L=[...nameIn.value].length;$('obNameN').textContent=L>=16?`${L}/20`:''}
const ID_TXT={ok:'使える',taken:'使われてる',short:'3文字から',bad:'「.」は間だけ',checking:'','':''};
function setIdState(s){OB.idState=s;const el=$('obIdSt');el.dataset.s=s;el.querySelector('b').textContent=ID_TXT[s]||'';
  const sg=$('obSug');
  if(s==='taken'){const b=OB.id.replace(/[._]+$/,'');const c=[`${b}_1127`,`${b}.film`,`${b}26`].filter(x=>!OB_TAKEN.includes(x)).map(x=>x.slice(0,20));
    sg.innerHTML=c.map(x=>`<button type="button">${x}</button>`).join('')}else sg.innerHTML='';
  ctaName()}
let idT=0;
function idCheck(now){clearTimeout(idT);const v=OB.id;
  const bad=/^\.|\.$|\.\./.test(v);
  if(v.length<3||bad){setIdState('');if(now)setIdState(v.length<3?'short':'bad');else idT=setTimeout(()=>setIdState(v.length<3?'short':'bad'),700);return}
  if(now){setIdState(OB_TAKEN.includes(v)?'taken':'ok');return}
  setIdState('checking');idT=setTimeout(()=>setIdState(OB_TAKEN.includes(v)?'taken':'ok'),520)}
const nameOk=()=>OB.name.trim().length>0;
function ctaName(){$('obNameNext').setAttribute('aria-disabled',nameOk()?'false':'true');if(typeof ctaId==='function'){ctaId();idPrint()}}
nameIn.addEventListener('input',()=>{OB.name=nameIn.value;filmName();nameDeco();avaSync();
  if(!OB.idTouched){const g=idFromName(OB.name);if(g&&g!==OB.id){OB.id=g;idIn.value=g;idCheck()}}
  ctaName()});
idIn.addEventListener('input',()=>{const c=cleanId(idIn.value);if(c!==idIn.value)idIn.value=c;OB.idTouched=true;if(c!==OB.id){OB.id=c;idCheck()}});
idIn.addEventListener('blur',()=>{if(OB.idState===''&&OB.id)idCheck(true)});
$('obSug').addEventListener('click',e=>{const b=e.target.closest('button');if(!b)return;hap('sel');OB.id=b.textContent;OB.idTouched=true;idIn.value=OB.id;idCheck()});
$('obNameX').addEventListener('pointerdown',e=>e.preventDefault());
$('obNameX').addEventListener('click',e=>{e.preventDefault();nameIn.value='';nameIn.dispatchEvent(new Event('input',{bubbles:true}));nameIn.focus()});
function shake(el){el.classList.remove('bad');void el.offsetWidth;el.classList.add('bad');setTimeout(()=>el.classList.remove('bad'),450)}
$('obNameNext').onclick=()=>{
  if(!nameOk()){hap('warn');shake(nameIn.closest('.ob-nrow'));return}
  hap('tap');obShow(2,1)};
/* v144：IDの段。使えるIDになるまで進めない（実機で、途中を飛ばして入れてしまう道があったため） */
function ctaId(){$('obIdNext').setAttribute('aria-disabled',OB.idState==='ok'?'false':'true')}
$('obIdNext').onclick=()=>{
  if(OB.idState!=='ok'){hap('warn');shake(idIn.closest('.obx'));if(OB.id.length<3)setIdState('short');return}
  hap('tap');obShow(3,1)};
function idPrint(){$('obfId').textContent=OB.id?'@'+OB.id:''}

/* ---------- キーボード（モックの絵。iPhoneでは本物が出る） ---------- */
const kb=$('obKb');
const KBB='<div class="kbb"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6"><circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c2.5 2.6 3.8 5.6 3.8 9s-1.3 6.4-3.8 9c-2.5-2.6-3.8-5.6-3.8-9S9.5 5.6 12 3z"/></svg><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6"><rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5 11a7 7 0 0 0 14 0M12 18v3"/></svg></div>';
const key=(t,cls='',k=t)=>`<i class="${cls}" data-k="${k}">${t}</i>`;
function kbBuild(kind,ret,el=kb){const rk=key(ret,'f ret'+(ret==='完了'?' go':'')+(kind==='kana'?' t2':' w5'),'enter');
  let h='';
  if(kind==='kana'){h=key('☆123','f','noop')+['あ','か','さ'].map(c=>key(c)).join('')+key('⌫','f','del')
    +key('ABC','f','noop')+['た','な','は'].map(c=>key(c)).join('')+key('空白','f','space')
    +key('あいう','f','noop')+['ま','や','ら'].map(c=>key(c)).join('')+rk
    +key('🙂','f','noop')+key('小ﾞﾟ','f','noop')+key('わ')+key('、。?!','','、')}
  else{h='qwertyuiop'.split('').map(c=>key(c)).join('')+'<i class="sp"></i>'+'asdfghjkl'.split('').map(c=>key(c)).join('')+'<i class="sp"></i>'
    +key('⇧','f w3','noop')+'zxcvbnm'.split('').map(c=>key(c)).join('')+key('⌫','f w3','del')
    +key('123','f w5','noop')+key('space','f w10','space')+rk}
  el.innerHTML=h+KBB;el.className='kb'+(kind==='en'?' en':'')+(el.classList.contains('on')?' on':'');el.dataset.kind=kind;el.dataset.ret=ret}
function kbShow(inp){const kind=inp===idIn?'en':'kana';const ret=inp.getAttribute('enterkeyhint')==='next'?'次へ':'完了';
  if(kb.dataset.kind!==kind||kb.dataset.ret!==ret||!kb.childElementCount)kbBuild(kind,ret);
  kb.classList.add('on');sOb.classList.add('kbup')}
function kbHide(){kb.classList.remove('on');sOb.classList.remove('kbup')}
sOb.addEventListener('focusin',e=>{if(e.target.matches('#s-ob input'))kbShow(e.target)});
sOb.addEventListener('focusout',()=>setTimeout(()=>{const a=document.activeElement;if(!a||!a.matches||!a.matches('#s-ob input'))kbHide()},30));
function obEnter(inp){if(inp===nameIn){nameIn.blur();$('obNameNext').click();return}   /* v144：IDは次の段 */
  if(inp===idIn){idIn.blur();$('obIdNext').click();return}
  if(inp===$('obTagIn')){tagAddCommit();return}}
$$('#s-ob input').forEach(i=>i.addEventListener('keydown',e=>{if(e.key==='Enter'){e.preventDefault();obEnter(i)}}));
kb.addEventListener('pointerdown',e=>{const k=e.target.closest('[data-k]');e.preventDefault();if(!k)return;
  k.classList.add('dn');setTimeout(()=>k.classList.remove('dn'),110);
  const inp=document.activeElement;if(!inp||!inp.matches('#s-ob input'))return;
  const v=k.dataset.k;if(v==='noop')return;
  if(v==='enter'){obEnter(inp);return}
  const a=inp.selectionStart??inp.value.length,b=inp.selectionEnd??a;
  if(v==='del'){if(a===b&&a===0)return;const from=a===b?a-1:a;inp.setRangeText('',from,b,'end')}
  else{const t=v==='space'?' ':v;if(inp.maxLength>0&&[...inp.value].length-(b-a)+1>inp.maxLength)return;inp.setRangeText(t,a,b,'end')}
  inp.dispatchEvent(new Event('input',{bubbles:true}))});
kb.addEventListener('mousedown',e=>e.preventDefault());

/* ---------- 2 TAG：#がシールになって飛び、プリントのまわり3か所に貼られる（色はピンク・黄・空色） ---------- */
const tagBtns=()=>$$('#obTags .tg:not(#obTagAdd)');
const STK=[{sc:'#EE5E9C',st:'#fff',r:-8},{sc:'#FFD84D',st:'#111',r:7},{sc:'#9ED8FF',st:'#111',r:5}];
function renderStickers(){$$('#obfTags .stk').forEach((el,i)=>{const t=OB.tags[i];const on=!!(t&&t.landed);el.classList.toggle('on',on);el.textContent=on?t.text:''})}
function ctaTags(){$('obTagNext').setAttribute('aria-disabled',OB.tags.length>=3?'false':'true')}
function devXY(r){const D=dev.getBoundingClientRect(),s=D.width/393;return{x:(r.left-D.left)/s,y:(r.top-D.top)/s,w:r.width/s,h:r.height/s}}
function flyTag(t){const i=OB.tags.indexOf(t);const slot=$$('#obfTags .stk')[i];const c=STK[i];
  const a=devXY(t.b.getBoundingClientRect()),z=devXY(slot.getBoundingClientRect());
  const f=document.createElement('span');f.className='ob-fly';f.textContent=t.text;f.style.cssText=`left:${a.x}px;top:${a.y}px;width:${a.w}px;height:${a.h}px;--sc:${c.sc};--st:${c.st}`;
  sOb.appendChild(f);
  const dx=(z.x+z.w/2)-(a.x+a.w/2),dy=(z.y+z.h/2)-(a.y+a.h/2),k=Math.max(.35,Math.min(1,z.h/a.h));
  const done=()=>{f.remove();if(!OB.tags.includes(t))return;t.landed=true;renderStickers();hap('land',{norip:1})};
  if(REDUCE||!f.animate){done();return}
  const an=f.animate([{transform:'none'},{transform:`translate(${dx*.55}px,${dy*.55-34}px) scale(${(1+k)/2+.08}) rotate(${c.r*.5}deg)`,offset:.55},{transform:`translate(${dx}px,${dy}px) scale(${k}) rotate(${c.r}deg)`}],{duration:460,easing:'cubic-bezier(.3,.7,.3,1)'});
  an.onfinish=done}
function tagClick(b){
  if(b.classList.contains('sel')){b.classList.remove('sel');OB.tags=OB.tags.filter(t=>t.b!==b);renderStickers();ctaTags();hap('sel');return}
  if(OB.tags.length>=3){hap('warn');b.classList.remove('nope');void b.offsetWidth;b.classList.add('nope');return}
  b.classList.add('sel');const t={b,text:b.textContent,landed:false};OB.tags.push(t);ctaTags();flyTag(t)}
$('obTags').addEventListener('click',e=>{const b=e.target.closest('.tg');if(!b)return;
  if(b.id==='obTagAdd'){tagAddOpen();return}tagClick(b)});
const tagIn=$('obTagIn'), tagAdd=$('obTagAdd');
function tagAddOpen(){if(tagAdd.classList.contains('editing'))return;tagAdd.classList.add('editing');tagIn.value='';tagIn.focus()}
function tagAddClose(){tagAdd.classList.remove('editing');tagIn.value=''}
function tagAddCommit(){const v=tagIn.value.normalize('NFKC').replace(/[#＃\s]/g,'').slice(0,10);
  if(!v){tagAddClose();tagIn.blur();return}
  if(OB.tags.length>=3){hap('warn');shake(tagAdd);return}
  let b=tagBtns().find(x=>x.textContent===v);
  if(!b){b=document.createElement('button');b.className='tg own';b.textContent=v;tagAdd.before(b)}
  tagAddClose();tagIn.blur();if(!b.classList.contains('sel'))tagClick(b)}
tagIn.addEventListener('blur',()=>setTimeout(()=>{if(document.activeElement!==tagIn&&!tagIn.value)tagAddClose()},60));
$('obTagNext').onclick=()=>{if(OB.tags.length<3){hap('warn');return}hap('tap');obShow(4,1)};

/* ---------- 3 FRIENDS（v132）：申請した人は、プリントのまわりに丸で集まる ---------- */
const FRC=[{k:'ri',n:'りこ',g:'g-ri'},{k:'mi',n:'みお',g:'g-mi'},{k:'sa',n:'さき',g:'g-sa'}];
const FRPOS=[[-96,83],[393,56],[-99,228],[396,211]];
const frInv=$('obFrList').innerHTML;
function frDots(popKey){$('obfFr').innerHTML=OB.fr.map((f,i)=>{const p=FRPOS[i%4];return `<i class="${f.g}${f.k===popKey?' pop':''}" style="left:${p[0]}px;top:${p[1]}px">${f.n[0]}</i>`}).join('')}
function frCta(){$('obFrNext').textContent=OB.fr.length?'つぎへ':'あとで'}
$('obFrList').addEventListener('click',e=>{const b=e.target.closest('.req-b');if(!b)return;const row=b.closest('.fr-row'),k=row.dataset.k,i=OB.fr.findIndex(f=>f.k===k);
  if(i<0){OB.fr.push({k,n:row.querySelector('b').textContent,g:[...row.querySelector('.ava').classList].find(c=>c.startsWith('g-'))});
    b.textContent='申請ずみ';b.classList.replace('lime','ghost');hap('req');frDots(k)}
  else{OB.fr.splice(i,1);b.textContent='申請';b.classList.replace('ghost','lime');hap('sel');frDots()}
  frCta()});
/* v144：連絡先は、先に説明のシート → iOSの許可 → 結果。閉じたら、Lattagにいた人をここに並べる（申請した人は申請ずみで） */
$('obFrCon').onclick=()=>{hap('tap');openContacts('ob')};
function obFromContacts(){if(!CT.allowed)return;const L=$('obFrList');
  FRC.forEach((f,i)=>{if(L.querySelector(`[data-k="${f.k}"]`))return;const on=CT.req.has(f.k);const r=document.createElement('div');r.className='fr-row new';r.dataset.k=f.k;r.style.animationDelay=(i*70)+'ms';
    r.innerHTML=`<span class="ava ${f.g}">${f.n[0]}</span><span class="t"><b>${f.n}</b><small>連絡先にいます</small></span><button class="pill ${on?'ghost':'lime'} req-b">${on?'申請ずみ':'申請'}</button>`;L.appendChild(r);
    if(on&&!OB.fr.some(x=>x.k===f.k))OB.fr.push({k:f.k,n:f.n,g:f.g})});
  frDots();frCta();$('obFrCon').classList.add('gone')}
$('obFrLink').onclick=()=>{osShare({title:'Lattagに招待',sub:'lattag.app/i/k8x2',kind:'link'})};
$('obFrNext').onclick=()=>{hap('tap');obShow(5,1)};

/* ---------- 4 NOTICE：あしたの9:00のロック画面の見本（v141）＋「朝の1回と、Friendのことだけ」（v132） ---------- */
OBE[5]=()=>{const ck=$('obClock'),nt=$('obNtf');nt.classList.remove('in');ck.querySelector('.h').textContent='8';ck.querySelector('.m').textContent='59';
  obLater(()=>nt.classList.add('in'),REDUCE?0:380);
  obLater(()=>{const h=ck.querySelector('.h'),m=ck.querySelector('.m');h.textContent='9';m.textContent='00';[h,m].forEach(x=>{x.classList.remove('roll');void x.offsetWidth;x.classList.add('roll')})},REDUCE?0:820)};
let iaCtx=null;
$('obNtOn').onclick=()=>{hap('tap');iaCtx='ob';$('iosAlert').classList.add('on')};
$('obNtLater').onclick=()=>{hap('tap');obShow(6,1)};
function obAfterAlert(on){iaCtx=null;OB.notif=on;if(on)S.notifOn=true;obLater(()=>{if(obi===5)obShow(6,1)},450)}

/* ---------- 5 長押しで、あしたへ（24時間ダイヤル）：9:00に近づくほどカチが強くなり、プリントが小さくふるえる ---------- */
Object.assign(HP,{hour:{ja:'カチ、カチ…（1時間ごとに1回。9:00に近づくほど強く）',sw:'CHHapticEngine transient を1時間ごと（強さ0.25→0.85・鋭さ0.55）＋ continuous（強さ0→0.35）。指をはなすまで',t:[0],v:[5],a:.25}});
const DIAL={dur:2400,hs:12.5,he:33,h:12.5,t0:0,raf:0,holding:false,done:false,last:12,rew:0};
const easeIO=p=>p<.5?4*p*p*p:1-Math.pow(-2*p+2,3)/2;
const daylight=h=>h>=9&&h<16?1:h>=16&&h<19.5?1-(h-16)/3.5:h>=5&&h<9?(h-5)/4:0;
function dialBuild(){const g=$('obDialG');if(g.childElementCount)return;let h='';
  for(let k=0;k<24;k++){const a=k*Math.PI/12,sn=Math.sin(a),cs=-Math.cos(a),mj=k%6===0,r1=mj?86:91,r2=98;
    /* 目盛りの数字は、行き先の9だけ。9の目盛りのかわりに置く（時計のベゼルの数字のように） */
    if(k===9){const x=(sn*91).toFixed(2),y=(cs*91).toFixed(2);h+=`<text class="nine" data-h="9" x="${x}" y="${y}" transform="rotate(${k*15} ${x} ${y})">9</text>`;continue}
    h+=`<line class="tk${mj?' mj':''}" data-h="${k}" x1="${(sn*r1).toFixed(2)}" y1="${(cs*r1).toFixed(2)}" x2="${(sn*r2).toFixed(2)}" y2="${(cs*r2).toFixed(2)}"/>`}
  g.innerHTML=h}
function dialSet(h){DIAL.h=h;$('obDialG').setAttribute('transform',`rotate(${(-h*15).toFixed(2)})`);
  const H=Math.floor(h+1e-9),M=Math.min(59,Math.floor((h-H)*60+1e-6));$('obTime').textContent=`${H%24}:${p2(M)}`;$('obDay').textContent=h>=24?'あした':'きょう';
  const past=new Set();for(let m=Math.ceil(DIAL.hs+1e-9);m<=H;m++)past.add(m%24);
  $$('#obDialG .tk').forEach(t=>t.classList.toggle('past',past.has(+t.dataset.h)));
  $('obSky').style.opacity=(daylight(h%24)*.9).toFixed(3)}
function dialTick(){OB.ticks++;const pw=.25+.6*Math.pow(Math.min(1,(DIAL.last-DIAL.hs)/(DIAL.he-DIAL.hs)),1.4);OB.tickPow.push(+pw.toFixed(3));
  if(OB.ticks===1)logH(HP.hour.ja,HP.hour.sw);if(S.hapOff)return;
  try{if(canVib()&&navigator.vibrate)navigator.vibrate(Math.round(4+14*pw))}catch(e){}ios()}
function dialLoop(t){if(!DIAL.holding)return;if(cur!=='ob'){DIAL.holding=false;return}
  const p=Math.min(1,(t-DIAL.t0)/DIAL.dur),h=DIAL.hs+(DIAL.he-DIAL.hs)*easeIO(p);
  const H=Math.floor(h+1e-9);while(DIAL.last<H){DIAL.last++;if(DIAL.last<DIAL.he)dialTick()}
  const tr=REDUCE||p<.55?0:(p-.55)/.45*5;fin.style.translate=tr?`${((Math.random()-.5)*tr).toFixed(1)}px ${((Math.random()-.5)*tr).toFixed(1)}px`:'';
  dialSet(h);if(p>=1){dialDone();return}DIAL.raf=requestAnimationFrame(dialLoop)}
function dialStart(e){if(obi!==6||DIAL.done||DIAL.holding)return;e.preventDefault();cancelAnimationFrame(DIAL.rew);
  DIAL.holding=true;OB.ticks=0;OB.tickPow=[];DIAL.last=Math.floor(DIAL.hs);dialSet(DIAL.hs);sOb.classList.add('holding');hap('lensDown');
  DIAL.t0=performance.now();DIAL.raf=requestAnimationFrame(dialLoop)}
function dialCancel(){if(!DIAL.holding||DIAL.done)return;DIAL.holding=false;cancelAnimationFrame(DIAL.raf);sOb.classList.remove('holding');fin.style.translate='';hap('chargeCancel');
  const from=DIAL.h,t0=performance.now(),d=REDUCE?1:480;
  const back=t=>{const p=Math.min(1,(t-t0)/d),e=1-Math.pow(1-p,3);dialSet(from+(DIAL.hs-from)*e);if(p<1)DIAL.rew=requestAnimationFrame(back)};DIAL.rew=requestAnimationFrame(back)}
function dialDone(){DIAL.done=true;DIAL.holding=false;dialSet(DIAL.he);fin.style.translate='';sOb.classList.remove('holding');hap('light');
  film.classList.remove('seal');film.classList.add('dev');$('obHelloN').textContent=OB.name.trim()||'あなた';sOb.classList.add('morning');
  obLater(()=>{$('obWc').classList.add('on');hap('enter')},2000);   /* 最初と最後は、白いLattag（v132）。ここで「ブイッ」 */
  obLater(obFinish,3200)}
function obFinish(){if(cur!=='ob')return;S.obDone=true;
  const h1=document.querySelector('.pf-head h1'),sm=document.querySelector('.pf-head small');if(h1)h1.textContent=OB.name.trim()||'たつき';$('pfBig').textContent=OB.name.trim()||'たつき';if(sm)sm.textContent=`@${OB.id}`;pfFit();
  go('home');setTimeout(()=>$('obWc').classList.remove('on'),700)}
const dl=$('obDialLens');
dl.addEventListener('pointerdown',dialStart);['pointerup','pointerleave','pointercancel'].forEach(ev=>dl.addEventListener(ev,dialCancel));
dl.addEventListener('contextmenu',e=>e.preventDefault());
OBE[6]=()=>{dialBuild();if(DIAL.done)return;const t=S.t/3600;DIAL.hs=t;DIAL.he=t<9?9:33;DIAL.last=Math.floor(t);dialSet(t)};

/* ---------- 段の切りかえ ---------- */
const CNT={1:'NAME',2:'ID',3:'TAG',4:'FRIENDS',5:'NOTICE'};
function obShow(i,dir){dir=dir??(i>=obi?1:-1);obi=i;OB.st=i;
  const a=document.activeElement;if(a&&a.matches&&a.matches('#s-ob input'))a.blur();kbHide();
  sOb.dataset.dir=dir>0?'f':'b';sOb.dataset.st=i;
  $$('.ob-step',sOb).forEach(s=>{const k=+s.dataset.st;clearTimeout(s._in);
    if(k===i){s.classList.add('pre');void s.offsetWidth;s.classList.remove('pre');s.classList.add('on');s._in=setTimeout(()=>s.classList.add('in'),900)}
    else s.classList.remove('on','in')});
  if(CNT[i]){$('obCntN').textContent='0'+i;$('obCntL').textContent=CNT[i]}
  if(i>0&&!film.classList.contains('dev')){film.classList.remove('live');film.classList.add('seal')}
  OBE[i]&&OBE[i]()}
OBE[1]=()=>nameSync(false);
OBE[2]=()=>{idIn.value=OB.id;idCheck(true);idPrint()};
OBE[3]=()=>{renderStickers();ctaTags()};
OBE[4]=()=>frCta();
$('obBack').onclick=()=>{if(obi<2||DIAL.holding||DIAL.done)return;hap('tap');obShow(obi-1,-1)};
function obReset(){obTO.forEach(clearTimeout);obTO=[];cancelAnimationFrame(DIAL.raf);cancelAnimationFrame(DIAL.rew);fin.getAnimations().forEach(x=>x.cancel());fin.style.translate='';
  Object.assign(OB,{st:0,shot:false,name:OB.appleName,id:'tatsuki',idTouched:false,idState:'ok',tags:[],fr:[],mailHide:true,ava:false,notif:false,ticks:0,tickPow:[]});
  Object.assign(DIAL,{holding:false,done:false});
  sOb.classList.remove('shot','kbup','holding','morning','leave','ejecting');film.className='obf live';
  siwa.classList.remove('on','fid','ok');siwa.setAttribute('aria-hidden','true');apl.classList.remove('go','ok');$('iosAlert').classList.remove('on');iaCtx=null;
  const m=$('obMail');m.classList.add('on');m.setAttribute('aria-checked','true');
  tagBtns().forEach(b=>{b.classList.remove('sel','nope');if(b.classList.contains('own'))b.remove()});tagAddClose();renderStickers();ctaTags();
  $('obFrList').innerHTML=frInv;$('obFrCon').classList.remove('gone');frDots();frCta();
  $('obWc').classList.remove('on');
  nameSync(true);$('obSky').style.opacity=0;
  film.className='obf seal jump';sOb.classList.add('shot');OB.shot=true;obShow(0,1);obEject(260);
  requestAnimationFrame(()=>requestAnimationFrame(()=>film.classList.remove('jump')))}
ENTER.ob=obReset;
/* テスト・画面確認用：その段の前までを終えた状態にして、その段を出す */
window.__obJump=n=>{if(cur!=='ob')go('ob');
  if(n>=1&&!OB.shot){OB.shot=true;film.classList.remove('live');film.classList.add('seal');sOb.classList.add('shot')}
  if(n>=4&&OB.tags.length<3){tagBtns().filter(b=>!b.classList.contains('sel')).slice(0,3-OB.tags.length).forEach(b=>{b.classList.add('sel');OB.tags.push({b,text:b.textContent,landed:true})});renderStickers();ctaTags()}
  obShow(n,1)};

/* ---------- ながおしの部品（撮影・はじめる・ひらく） ---------- */
function setupHold(el,o){if(el._hold)return;el._hold=1;let st=0,raf=0,rp=null,done=false;
  const ring=o.ring;
  const step=t=>{const p=clamp((t-st)/o.dur,0,1);if(ring)ring.style.strokeDashoffset=100-100*p;o.onProgress&&o.onProgress(p);rp&&rp.set(p);
    if(p>=1){end(true);return}raf=requestAnimationFrame(step)};
  const begin=e=>{if(o.can&&!o.can()){hap('warn');return}e.preventDefault();done=false;st=performance.now();rp=ramp();o.onStart&&o.onStart();el.classList.add('hold');raf=requestAnimationFrame(step)};
  const end=ok=>{if(!rp)return;cancelAnimationFrame(raf);rp.stop();rp=null;el.classList.remove('hold');
    if(ok){done=true;o.onDone&&o.onDone()}else{if(ring){ring.style.transition='stroke-dashoffset .35s';ring.style.strokeDashoffset=100;setTimeout(()=>ring.style.transition='',360)}o.onCancel&&o.onCancel()}};
  el.addEventListener('pointerdown',begin);['pointerup','pointerleave','pointercancel'].forEach(ev=>el.addEventListener(ev,()=>{if(rp&&!done)end(false)}));
  el._begin=begin;el._end=end;}

/* =========================================================
   ロック画面
   ========================================================= */
ENTER.lock=()=>{const night=S.time==='night';$('s-lock').classList.toggle('morning',!night);
  $('lkTime').textContent=night?hm(S.t):'9:00';$('nt').classList.remove('on');
  if(night){$('laT').textContent='9:00まで';$('laS').textContent='あと '+hms(9*3600-S.t);$('laBar').style.setProperty('--p','93%');$('lkHint').textContent='9:00に通知が来ます'}
  else{$('laT').textContent='きのうの写真がひらけます';$('laS').textContent='きのう撮った3枚';$('laBar').style.setProperty('--p','100%');$('lkHint').textContent='通知をタップ';
    setTimeout(()=>{if(cur==='lock'){$('nt').classList.add('on');hap('light',{norip:1})}},800)}};
$('nt').onclick=()=>{hap('tap');go('gm')};

/* =========================================================
   9:00 GOOD MORNING
   ========================================================= */
ENTER.gm=()=>{const b=$('gmBloom');b.classList.remove('go');void b.offsetWidth;b.classList.add('go');
  const f=$('gmFilms');f.classList.remove('go');void f.offsetWidth;f.classList.add('go');
  const d=new Date(2026,10,26);$('gmDate').textContent='11.26';$('gmDow').textContent='THU';
  setTimeout(()=>{if(cur==='gm')hap('light',{norip:1})},250)};
$('gmShoot').onclick=()=>{hap('tap');if(S.time!=='day'){S.time='morning';S.t=9*3600+60;dev.classList.remove('t-night');dev.classList.add('t-day')}go('tag')};
$('gmLater').onclick=()=>{hap('tap');S.t=Math.max(S.t,9*3600+60);dev.classList.remove('t-night');dev.classList.add('t-day');S.time='morning';go('home')};

/* =========================================================
   HOME
   ========================================================= */
const feed=$('feed');dockbar=$('dockbar');let lastY=0;
feed.addEventListener('scroll',()=>{const y=feed.scrollTop,dy=y-lastY;lastY=y;
  if(y>90&&dy>3)dockbar.classList.add('min');else if(dy<-3||y<40)dockbar.classList.remove('min')},{passive:true});
$('hashBtn').onclick=()=>{if($('hashLens').classList.contains('off')){hap('warn');return}hap('tap');go('tag')};
$('mineGo').onclick=()=>{if(S.time==='night'&&S.t<9*3600||S.shots>=3){hap('warn');return}hap('tap');go('tag')};
// 写真の中の左右タップ（複数枚）
$$('.post').forEach(p=>{const car=p.querySelector('.car');if(!car)return;let i=0;const n=car.children.length;
  const page=d=>{const ni=clamp(i+d,0,n-1);if(ni===i){hap('warn');return}i=ni;car.style.transform=`translateX(${-100*i}%)`;
    p.querySelectorAll('.bars i').forEach((x,k)=>x.classList.toggle('on',k===i));hap('sel')};
  /* タップ＝めくる／ダブルタップ＝いつものタグを送る／長押し＝写真だけを見る */
  const tz=p.querySelector('.tapz');let tapTO=0,lastTap=0,holdTO=0,held=false;
  if(tz){tz.addEventListener('pointerdown',()=>{held=false;clearTimeout(holdTO);holdTO=setTimeout(()=>{held=true;p.classList.add('clean');hap('peek')},380)});
    const endHold=()=>{clearTimeout(holdTO);if(held){p.classList.remove('clean')}};
    tz.addEventListener('pointerleave',endHold);tz.addEventListener('pointercancel',endHold);
    tz.addEventListener('pointerup',e=>{clearTimeout(holdTO);if(held){held=false;p.classList.remove('clean');return}
      const now=performance.now(),b=tz.getBoundingClientRect(),d=(e.clientX-b.left)<b.width/2?-1:1;
      if(now-lastTap<280){clearTimeout(tapTO);lastTap=0;quickTag(p);return}
      lastTap=now;clearTimeout(tapTO);tapTO=setTimeout(()=>page(d),240)});
    tz.querySelectorAll('b').forEach(b=>b.onclick=e=>e.preventDefault())}
  p.querySelectorAll('.rx .q').forEach(q=>q.onclick=()=>{const was=q.classList.contains('sel');p.querySelectorAll('.rx .q').forEach(x=>x.classList.remove('sel'));
    if(!was){q.classList.add('sel');hap('react')}else hap('sel');p.querySelector('.rx-note').classList.toggle('on',!was)})});

/* =========================================================
   ストーリー
   ========================================================= */
const FR={
  yoko:{n:'ようこ',g:'g-yo',a:'よ',ph:['b','f'],meta:'16:42に撮った · 16h20m 待った',tags:[['放課後','p'],['ケーキ','']]},
  rena:{n:'れな',g:'g-re',a:'れ',ph:['e'],meta:'22:14に撮った · 11h03m 待った',tags:[['夜のコンビニ','s'],['最高','y']]},
  kai:{n:'かい',g:'g-ka',a:'か',ph:['a','c'],meta:'17:05に撮った · 16h31m 待った',tags:[['帰り道','l'],['エモい','p']]},
  mio:{n:'みお',g:'g-mi',a:'み',ph:['e'],yet:1,meta:'きのう 19:20 · まだひらいていない',tags:[['部活',''],['つかれた','']]},
  saki:{n:'さき',g:'g-sa',a:'さ',ph:['f'],yet:1,meta:'きのう 21:48 · まだひらいていない',tags:[['テスト前','']]},
};
const ORDER=['yoko','rena','kai','mio','saki'];
/* ---------- v146：人のデータは1か所（PEOPLE）。どの画面のアイコンも、ここから描く ----------
   ・アイコン：写真があれば写真、なければ頭文字と色（g-xx）。新しく出たアイコンも、ひとりでに写真になる
   ・tags はプロフィールのタグ（3つ）。投稿のタグ（FR.tags）とは別
   ・pins：のせた写真から3枚まで。Friend だけが読める（実機：Friend でない人の端末には届かない） */
const PEOPLE={
  yoko:{n:'ようこ',id:'yoko_1118',g:'g-yo',a:'よ',avaD:'10.14',ava:'b',rel:'friend',since:'2026年9月',tags:[['放課後','p'],['ケーキ',''],['写真部','y']],
    pins:[{ph:'b',d:'11.18',w:'16h20m',tg:['放課後','ケーキ']},{ph:'a',d:'11.09',w:'14h05m',tg:['帰り道']},{ph:'f',d:'10.30',w:'15h48m',tg:['写真部']}]},
  rena:{n:'れな',id:'rena_0722',g:'g-re',a:'れ',avaD:'11.02',ava:'e',rel:'friend',since:'2026年10月',tags:[['夜ふかし','s'],['コンビニ',''],['K-POP','p']],
    pins:[{ph:'e',d:'11.22',w:'11h03m',tg:['夜のコンビニ']},{ph:'d',d:'11.03',w:'13h40m',tg:['最高']}]},
  kai:{n:'かい',id:'kai_0909',g:'g-ka',a:'か',avaD:'09.21',ava:'a',rel:'friend',since:'2026年9月',tags:[['帰り道','l'],['空',''],['自転車','s']],
    pins:[{ph:'c',d:'11.10',w:'16h31m',tg:['空']}]},
  mio:{n:'みお',id:'mio_0303',g:'g-mi',a:'み',ava:null,rel:'friend',since:'2026年11月',tags:[['部活',''],['バスケ','y'],['朝練','l']],pins:[]},
  saki:{n:'さき',id:'saki_6611',g:'g-sa',a:'さ',ava:null,rel:'friend',since:'2026年10月',tags:[['テスト前',''],['猫','y'],['ねむい','s']],
    pins:[{ph:'f',d:'11.19',w:'12h10m',tg:['猫']},{ph:'b',d:'11.06',w:'15h02m',tg:['放課後']},{ph:'e',d:'10.25',w:'10h44m',tg:['夜']}]},
  yu:{n:'ゆい',id:'yui_0612',g:'g-yu',a:'ゆ',avaD:'11.20',ava:'f',rel:'none',sub:'連絡先にいます',tags:[['写真','y'],['古着','p'],['夜ふかし','s']],pins:[]},
  riko:{n:'りこ',id:'riko_6982',g:'g-ri',a:'り',avaD:'11.03',ava:'d',rel:'in',join:'Oct 2026',mut:['yoko','kai'],sub:'あなたに申請しています',tags:[['ダンス','p'],['朝型','l'],['カフェ','']],
    pins:[{ph:'d',d:'11.21',w:'13h12m',tg:['カフェ']},{ph:'c',d:'11.14',w:'15h30m',tg:['朝']}]},
  nana:{n:'なな',id:'nana_0417',g:'g-na',a:'な',avaD:'11.24',ava:'a',rel:'in',join:'Nov 2026',mut:['rena'],sub:'あなたに申請しています',tags:[['古着','y'],['夜ふかし','s'],['映画','p']],
    pins:[{ph:'a',d:'11.24',w:'12h40m',tg:['映画']}]},
};
const PEOPLE0=JSON.stringify(PEOPLE);
const G2K={};Object.entries(PEOPLE).forEach(([k,p])=>G2K[p.g]=k);
function G2P(el){if(!el||!el.classList)return null;for(const c of el.classList)if(G2K[c])return G2K[c];return null}
/* アイコンを1つの描き方で：写真 → 写真、なければ頭文字。自分（.me）はさわらない */
function avaFill(el){if(!el.classList||el.classList.contains('me'))return;const k=G2P(el);if(!k)return;const p=PEOPLE[k],im=el.querySelector('img[data-k]');
  if(p.ava){if(im&&im.dataset.k===k)return;el.textContent='';const i=document.createElement('img');i.src=PH[p.ava];i.alt='';i.dataset.k=k;i.setAttribute('aria-hidden','true');el.appendChild(i)}
  else if(im){im.remove();if(!el.textContent.trim())el.textContent=p.a}}
new MutationObserver(ms=>{for(const m of ms){const t=m.target;
    if(m.type==='attributes'){if(t.classList&&t.classList.contains('ava'))avaFill(t);continue}
    if(t.nodeType===1&&t.classList.contains('ava'))avaFill(t);
    m.addedNodes.forEach(n=>{if(n.nodeType!==1)return;if(n.classList.contains('ava'))avaFill(n);n.querySelectorAll('.ava').forEach(avaFill)})}})
  .observe(dev,{childList:true,subtree:true,attributes:true,attributeFilter:['class']});
$$('.ava',dev).forEach(avaFill);
HP.pin={ja:'カチッ（ピンした）',sw:'UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.8)',t:[0],v:[16],a:.6};
HP.friend={ja:'トトン（Friendになった）',sw:'UINotificationFeedbackGenerator().notificationOccurred(.success)',t:[0,100],v:[18,70,30],a:.9};
function fpBecome(k){const p=PEOPLE[k];if(!p)return;p.rel='friend';p.since=p.since||'2026年11月'}
let sv={f:null,i:0,st:0,raf:0};
$$('#rail .st[data-f]').forEach(b=>b.onclick=()=>{hap('tap');openStory(b.dataset.f)});
function openStory(f){sv.f=f;sv.i=0;go('story')}
ENTER.story=()=>{if(!sv.f)sv.f='yoko';sv.i=0;showStory()};
/* ---------- v140：Friendが「のせた時刻」。9:00以降、時刻をすぎた人から現像される ----------
   まだの人：タグと場所だけ。写真は本物を強くぼかし、白いくもりをかける（撮った時刻は出さない）。
   見ている間に時刻をすぎたら、その場で現像（並びは動かさない）。並べ直すのは、次にHomeを描く時 */
Object.assign(FR.yoko,{st:16*3600+42*60,pt:9*3600+14*60,pl:'世田谷区'});
Object.assign(FR.kai,{st:17*3600+5*60,pt:10*3600+2*60,pl:'目黒区'});
Object.assign(FR.rena,{st:22*3600+14*60,pt:11*3600+40*60,pl:'渋谷区'});
Object.assign(FR.mio,{st:19*3600+20*60,pt:12*3600+31*60,pl:'品川区'});
Object.assign(FR.saki,{st:21*3600+48*60,pt:null,pl:'目黒区'});
HP.arrive={ja:'ふわっ（Friendが、いまのせた）',sw:'UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.5)',t:[0],v:[10],a:.35};
const posted=f=>{const d=FR[f];return !!d&&d.pt!=null&&!(S.time==='night'&&S.t<9*3600)&&S.t>=d.pt};
const waitOf=(shot,at)=>{const w=(86400-shot)+at;return `${Math.floor(w/3600)}h${p2(Math.floor(w/60)%60)}m 待った`};
const feedSt={};
function postView(f,on,live){const p=document.querySelector(`#feed .post[data-f="${f}"]`),d=FR[f];
  if(p){p.querySelector('.post-h .nm small').textContent=on?`${hm(d.pt)}にのせた`:'まだひらいていない';
    const w=p.querySelector('.wait');if(w&&on)w.innerHTML=ICON.clock+waitOf(d.st,d.pt);
    if(live){p.classList.add('developing');void p.offsetWidth;p.classList.remove('pending');setTimeout(()=>p.classList.remove('developing'),1700)}
    else p.classList.toggle('pending',!on)}
  const r=document.querySelector(`#rail .st[data-f="${f}"]`);if(r){r.classList.toggle('pend',!on);r.classList.toggle('new',on)}}
function feedCount(){const n=ORDER.filter(f=>feedSt[f]).length,m=ORDER.length-n;
  $('feedN').textContent=n===0?`${m}人とも、まだ`:`${n}人がのせた`+(m?` · ${m}人はまだ`:'')}
window.__renderFeed=()=>{ORDER.forEach(f=>{feedSt[f]=posted(f)});
  const on=ORDER.filter(f=>feedSt[f]).sort((a,b)=>FR[a].pt-FR[b].pt),off=ORDER.filter(f=>!feedSt[f]).sort((a,b)=>FR[a].st-FR[b].st);
  const wrap=document.querySelector('#feed .feedwrap'),end=wrap.querySelector('.endcap'),rail=$('rail'),inv=rail.querySelector('.inv');
  [...on,...off].forEach(f=>{const p=wrap.querySelector(`.post[data-f="${f}"]`);if(p)wrap.insertBefore(p,end);
    const r=rail.querySelector(`.st[data-f="${f}"]`);if(r)rail.insertBefore(r,inv);postView(f,feedSt[f],false)});
  feedCount()};
window.__feedTick=()=>{let ch=false;
  ORDER.forEach(f=>{const now=posted(f);if(now===feedSt[f])return;feedSt[f]=now;ch=true;
    const live=now&&cur==='home';postView(f,now,live);if(live)hap('arrive')});
  if(ch)feedCount()};

let stTO=0;
function stChip(on){const c=$('stChip');if(!c)return;clearTimeout(stTO);c.classList.toggle('on',on);if(on)stTO=setTimeout(()=>c.classList.remove('on'),6000)}
$('stChipGo').onclick=()=>{stChip(false);hap('tap');go('share')};
$('stChipX').onclick=()=>{stChip(false);hap('sel')};

/* ---------- v140：自分のきのう。ひらいた写真（消したもの以外）を、ストーリーの画面で見る ---------- */
function mineItems(){const out=[];for(let i=0;i<Math.min(S.opened,3);i++){const m=S.mine[i]||{st:'open'};if(m.st!=='del')out.push({k:i,...m})}return out}
function openMine(){const it=mineItems();
  if(!it.length){hap('warn');const y=$('ystack');y.classList.remove('nudge');void y.offsetWidth;y.classList.add('nudge');return}
  FR.me={n:'あなた',me:1,items:it,ph:it.map(m=>YD[m.k].ph)};hap('tap');openStory('me')}
$('mine').addEventListener('click',e=>{if(e.target.closest('#mineGo'))return;openMine()});

function showStory(){const d=FR[sv.f];cancelAnimationFrame(sv.raf);
  const av=$('svAv'),scr=$('s-story'),im=$('svImg');scr.classList.toggle('sv-mine',!!d.me);
  let yet=false,tags;
  if(d.me){const m=d.items[sv.i],y=YD[m.k];
    av.className='ava s32 me';av.innerHTML=`<img src="${PH.c}" alt="">`;$('svName').textContent='あなた';
    $('svMeta').textContent=m.st==='post'?`${hm(m.at)}にのせた · ${waitOf(y.t,m.at)}`:m.st==='keep'?'自分だけ · Friendには出ていない':'ひらいた · まだ決めていない';
    $('svReply').textContent=m.st==='post'?'FriendのHomeに出ています':m.st==='keep'?'自分だけ。Friendには見えません':'のせるか、まだ決めていません';
    $('svPost').textContent=m.st==='post'?'のせるのをやめる':'のせる';$('svPost').classList.toggle('lime',m.st!=='post');$('svStory').hidden=m.st!=='post';
    tags=y.tag.split(' ').map(t=>[t.replace('#',''),'']).concat([[y.pl,'pl']])}
  else{const on=posted(sv.f);yet=!on;
    av.className='ava s32 '+d.g;av.textContent=d.a;$('svName').textContent=d.n;
    $('svMeta').textContent=on?`${hm(d.pt)}にのせた · ${waitOf(d.st,d.pt)}`:`まだひらいていない · ${d.pl}`;
    $('svReply').textContent=yet?`${d.n}は、まだひらいていません`:`${d.n}に返信`;
    tags=d.tags.concat(yet?[[d.pl,'pl']]:[])}
  scr.classList.toggle('sv-wait',yet);   // まだの人には、タグで返せない
  im.src=PH[d.ph[sv.i]];im.style.filter=yet?'blur(22px) saturate(.85) contrast(.85)':'none';im.style.transform=yet?'scale(1.2)':'none';
  $('svTags').innerHTML=tags.map(([t,c])=>c==='pl'?`<span class="tg pl">${ICON.pin}${t}</span>`:`<span class="tg ${c}">${t}</span>`).join('');
  $('svStamp').style.display=yet?'none':'block';
  $('sbars').innerHTML=d.ph.map((_,k)=>`<i><b style="width:${k<sv.i?100:0}%"></b></i>`).join('');
  sv.st=performance.now();const bar=$('sbars').children[sv.i].firstChild;
  const step=t=>{const p=clamp((t-sv.st)/4800,0,1);bar.style.width=p*100+'%';if(p>=1){nextStory(1);return}sv.raf=requestAnimationFrame(step)};sv.raf=requestAnimationFrame(step)}
function nextStory(d){const fr=FR[sv.f];const ni=sv.i+d;
  if(ni>=0&&ni<fr.ph.length){sv.i=ni;hap('sel',{norip:1});showStory();return}
  if(fr.me){if(d<0){sv.i=0;showStory();return}cancelAnimationFrame(sv.raf);go('home');return}   // 自分の分を見終わったらHomeへ
  const k=ORDER.indexOf(sv.f)+d;if(d>0&&k<ORDER.length){sv.f=ORDER[k];sv.i=0;hap('sel',{norip:1});showStory();return}
  if(d<0){sv.i=0;showStory();return}
  cancelAnimationFrame(sv.raf);go('home')}
$$('#s-story [data-sd]').forEach(b=>b.onclick=()=>{hap('sel',{norip:1});nextStory(+b.dataset.sd)});
$('svX').onclick=()=>{cancelAnimationFrame(sv.raf);hap('tap');go('home')};
/* v143：自分の写真は、あとからでも「のせるのをやめる」「消す」ができる */
const mineCur=()=>FR.me&&FR.me.items[sv.i];
$('svPost').onclick=()=>{const m=mineCur();if(!m)return;const k=m.k;
  if(m.st==='post'){S.mine[k]={st:'keep',at:m.at};S.postN=Math.max(0,S.postN-1);S.keepN++;hap('tap');gtoast('FriendのHomeから外しました')}
  else{if(m.st==='keep')S.keepN=Math.max(0,S.keepN-1);S.mine[k]={st:'post',at:S.t};S.postN++;S.posted=true;hap('post');gtoast('FriendのHomeにのせました')}
  FR.me.items[sv.i]={k,...S.mine[k]};showStory()};
$('svStory').onclick=()=>{cancelAnimationFrame(sv.raf);hap('tap');go('share')};
$('svDel').onclick=()=>{const m=mineCur();if(!m)return;cancelAnimationFrame(sv.raf);
  confirmBox('この写真を消しますか？','FriendのHomeからも消えます。もとにもどせません。','消す',()=>{const k=m.k,was=(S.mine[k]||{}).st;
    if(was==='post')S.postN=Math.max(0,S.postN-1);else if(was==='keep')S.keepN=Math.max(0,S.keepN-1);
    S.mine[k]={st:'del'};gtoast('写真を消しました');const it=mineItems();
    if(!it.length){go('home');return}
    FR.me.items=it;FR.me.ph=it.map(x=>YD[x.k].ph);sv.i=Math.min(sv.i,it.length-1);showStory()},()=>showStory())};
$$('#s-story .svb .q').forEach(q=>q.onclick=()=>{const was=q.classList.contains('sel');$$('#s-story .svb .q').forEach(x=>x.classList.remove('sel'));if(!was){q.classList.add('sel');hap('react')}});

/* =========================================================
   タグ（撮る前）
   ========================================================= */
const W1=['エモい','ねむい','しあわせ','キモい','ぴえん','最高','つかれた','天才','むり','わかる','好きすぎる','ちょっと泣いた','おなかすいた','ときめき'];
const W2=['放課後','帰り道','推し活','天気よすぎ','テスト前','部活','夜ふかし','カフェ','雨','空','遠回り','青春','ひとり時間','バイト'];
const Q=['今日は、どんな日？','いま、なにしてる？','今日いちばんの音は？','だれといる？','いまの気分を、ひとことで。'];let qi=0;
/* 流れる列は、同じ並びを2回つなげて切れ目なくする。2回目は読み上げ・Tabの対象にしない */
function mkRow(r,w,cls='tg'){r.innerHTML=w.map(x=>`<button class="${cls}" type="button">${x}</button>`).join('')+w.map(x=>`<button class="${cls}" type="button" aria-hidden="true" tabindex="-1">${x}</button>`).join('')}
const W3=['朝','夕方','雨上がり','電車','教室','コンビニ','海','公園','屋上','自分の部屋','駅','体育館','図書室','夜空'];
mkRow($$('#mq .row')[0],W1);mkRow($$('#mq .row')[1],W2);mkRow($$('#mq .row')[2],W3);
const tgIn=$('tgIn');
const XSVG='<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round" aria-hidden="true"><path d="M6 6l12 12M18 6L6 18"/></svg>';
const tagClean=v=>(v||'').normalize('NFKC').replace(/[#＃\s]/g,'').slice(0,10);
function renderTagSel(){$('tgSel').innerHTML=S.tags.map(t=>`<button class="tg" data-rm="${t}" aria-label="#${t}を外す">${t}${XSVG}</button>`).join('');
  $('tgBox').classList.toggle('has',S.tags.length>0);const n=$('tgN');n.textContent=`${S.tags.length}/3`;n.classList.toggle('full',S.tags.length>=3);
  tgIn.placeholder=S.tags.length>=3?'3つまで':'じぶんで書く';
  $$('#mq .tg').forEach(b=>b.classList.toggle('used',S.tags.includes(b.textContent)))}
function tagRefuse(){hap('warn');$('tgBox').animate([{transform:'translateX(0)'},{transform:'translateX(-6px)'},{transform:'translateX(6px)'},{transform:'translateX(0)'}],{duration:260})}
/* 1つ足す。同じ#がもうある時は、そのシールをゆらして知らせるだけ */
function tgAddTag(w){w=tagClean(w);if(!w){hap('warn');return false}
  if(S.tags.includes(w)){hap('sel');const c=$('tgSel').querySelector(`[data-rm="${w}"]`);if(c){c.classList.remove('hit');void c.offsetWidth;c.classList.add('hit')}return true}
  if(S.tags.length>=3){tagRefuse();return false}
  S.tags.push(w);hap('sel');renderTagSel();return true}
function tgSync(){const v=tagClean(tgIn.value);if(tgIn.value!==v)tgIn.value=v;$('tgBox').classList.toggle('typing',!!v)}
function tagCommit(){if(!tagClean(tgIn.value)){hap('warn');return}if(tgAddTag(tgIn.value)){tgIn.value='';tgSync()}}
tgIn.addEventListener('input',tgSync);
tgIn.addEventListener('keydown',e=>{if(e.key==='Enter'&&!e.isComposing){e.preventDefault();tagCommit()}});
$('tgAdd').onclick=tagCommit;
$('mq').addEventListener('mousedown',e=>e.preventDefault());   // 書く欄からフォーカスを外さない
$('mq').addEventListener('pointerdown',()=>$('mq').classList.add('hold'));   // 指をのせている間は流れを止める（WCAG 2.2.2）
['pointerup','pointercancel','pointerleave'].forEach(ev=>$('mq').addEventListener(ev,()=>$('mq').classList.remove('hold')));
$('mq').addEventListener('click',e=>{const b=e.target.closest('.tg');if(!b)return;const w=b.textContent;
  if(S.tags.includes(w)){S.tags=S.tags.filter(x=>x!==w);hap('sel');renderTagSel();return}
  if(S.tags.length>=3){tagRefuse();return}
  S.tags.push(w);hap('sel');renderTagSel()});
$('tgSel').addEventListener('mousedown',e=>e.preventDefault());
$('tgSel').addEventListener('click',e=>{const b=e.target.closest('[data-rm]');if(!b)return;S.tags=S.tags.filter(x=>x!==b.dataset.rm);hap('sel');renderTagSel()});
$('tgQ').onclick=()=>{qi=(qi+1)%Q.length;$('tgQ').textContent=Q[qi];hap('sel')};
$('tgX').onclick=()=>{hap('tap');go('home')};
$('tgGo').onclick=()=>{const v=tagClean(tgIn.value);if(v&&S.tags.length<3&&!S.tags.includes(v)){S.tags.push(v);tgIn.value='';tgSync();renderTagSel()}hap('shutter');const g=$('tgGo');g.classList.remove('fire');void g.offsetWidth;g.classList.add('fire');setTimeout(()=>{g.classList.remove('fire');go('cam')},260)};   // 書きかけの#も、つけて撮る
/* 画面のキーボード（モックの絵。iPhoneでは本物が出る）。キーを押すと、書く欄に入る */
(()=>{const kbT=$('tgKb');
  kbT.innerHTML=key('☆123','f','noop')+['あ','か','さ'].map(c=>key(c)).join('')+key('⌫','f','del')
    +key('ABC','f','noop')+['た','な','は'].map(c=>key(c)).join('')+key('空白','f','noop')
    +key('あいう','f','noop')+['ま','や','ら'].map(c=>key(c)).join('')+key('完了','f ret go t2','enter')
    +key('🙂','f','noop')+key('小ﾞﾟ','f','noop')+key('わ')+key('ー')+KBB;
  kbT.addEventListener('mousedown',e=>e.preventDefault());
  kbT.addEventListener('pointerdown',e=>{const k=e.target.closest('[data-k]');e.preventDefault();if(!k)return;
    k.classList.add('dn');setTimeout(()=>k.classList.remove('dn'),110);
    const v=k.dataset.k;if(v==='noop')return;
    if(document.activeElement!==tgIn)tgIn.focus({preventScroll:true});
    if(v==='enter'){tagCommit();return}
    const a=tgIn.selectionStart??tgIn.value.length,b=tgIn.selectionEnd??a;
    if(v==='del'){if(a===b&&a===0)return;tgIn.setRangeText('',a===b?a-1:a,b,'end')}
    else{if([...tgIn.value].length-(b-a)+1>10){tagRefuse();return}tgIn.setRangeText(v,a,b,'end')}
    tgSync()})})();
ENTER.tag=()=>{renderTagSel();tgSync();$$('#tgFilm i').forEach((f,i)=>f.classList.toggle('u',i<S.shots));$('tgLeft').textContent=`のこり${3-S.shots}枚`;
  syncPlace();syncSong();setTimeout(()=>{if(cur==='tag')tgIn.focus({preventScroll:true})},60)};

/* ---- 曲（v143）：右上の♪から。えらぶと15秒だけ試聴（モックは動くバーだけ） ---- */
const SONGS=[['夜明けのレモンソーダ','ミナトリ','#FFD84D','#FF7EB6'],['放課後ドライブ','sora tone','#6FC6FF','#C8F25A'],['Blue Hour Walk','Kiyo','#2B3A4A','#6FC6FF'],
  ['まだ帰りたくない','はるか','#FF7EB6','#FFB36B'],['Film Summer','Lilac 13','#C8F25A','#FFD84D'],['おやすみ、また明日','ねむの木','#1D1D20','#FF7EB6']];   // ジャケットはブランドの差し色だけ（紫〜青のグラデーションは使わない）
S.song=null;let muPlay=-1,muTO=0;
function syncSong(){const on=S.song!=null;$('tgMuL').textContent=on?SONGS[S.song][0]:'曲';$('tgMusic').classList.toggle('on',on);
  $('tgMusic').setAttribute('aria-label',on?`曲：${SONGS[S.song][0]}`:'曲をつける')}
function muRender(){$('muList').innerHTML=SONGS.map(([t,a,c1,c2],i)=>`<button class="mu-row${S.song===i?' on':''}${muPlay===i?' play':''}" data-i="${i}" aria-pressed="${S.song===i}">
  <i class="art" style="--c1:${c1};--c2:${c2}" aria-hidden="true"><span class="eq"><b></b><b></b><b></b><b></b></span></i>
  <span class="t"><b>${t}</b><small>${a}</small></span><span class="pv" aria-hidden="true"><i></i></span><i class="ck" aria-hidden="true">${ICON.check}</i></button>`).join('')}
$('tgMusic').onclick=()=>{muPlay=-1;muRender();openSheet('mu')};
$('muList').addEventListener('click',e=>{const r=e.target.closest('.mu-row');if(!r)return;const i=+r.dataset.i;
  if(S.song===i&&muPlay===i){muPlay=-1}else{S.song=i;muPlay=i;clearTimeout(muTO);muTO=setTimeout(()=>{muPlay=-1;muRender()},15000)}
  hap('sel');muRender();syncSong()});
$('muNone').onclick=()=>{S.song=null;muPlay=-1;clearTimeout(muTO);hap('sel');muRender();syncSong();closeSheets(true)};
/* =========================================================
   撮影
   ========================================================= */
let volShown=false;
ENTER.cam=()=>{renderCamChips();renderThumb();
  $$('#camFilm i').forEach((f,i)=>f.classList.toggle('u',i<S.shots));$('vfStamp').textContent=`'26 11 26  ${hm(S.t)}`;$('vfDark').style.opacity=0;
  $('disc').style.transform='';$('camHint').textContent='長押しで撮る';afHide();FOCUS.x=.5;FOCUS.y=.5;
  if(!volShown){volShown=true;setTimeout(()=>{$('volhint').classList.add('on');setTimeout(()=>{$('volhint').classList.remove('on')},4200)},700)}};
$('camBack').onclick=()=>{hap('tap');go('tag')};
$('camFlash').onclick=()=>{hap('sel');$('camFlash').style.color=$('camFlash').style.color?'':'#FFD84D'};
$('camFlip').onclick=()=>{S.front=!S.front;hap('sel');const im=$('vfImg');im.style.opacity=0;setTimeout(()=>{im.src=PH[S.front?'f':'c'];$('vf').classList.toggle('front',S.front);im.style.opacity=1},180)};
/* ---- v143：ゲージではなく「ピント合わせ」。長押しすると、四すみのカギが写真の中でピントの場所へ寄っていき、
   絵がいちど少しぼけてからくっきりする。合った瞬間（1.0秒）にカシャッ。画面をタップすると、ピントの場所を変えられる ---- */
const FOCUS={x:.5,y:.5};const af=$('af'),vfEl=$('vf'),vfImgEl=$('vfImg');
const ease3=x=>1-Math.pow(1-x,3);
function afBox(p){const W=vfEl.clientWidth,H=vfEl.clientHeight,e=ease3(p),s=96;
  const x0=18,y0=18,w0=W-36,h0=H-36;let cx=FOCUS.x*W,cy=FOCUS.y*H;cx=clamp(cx,s/2+10,W-s/2-10);cy=clamp(cy,s/2+10,H-s/2-10);
  const x1=cx-s/2,y1=cy-s/2;af.style.left=(x0+(x1-x0)*e)+'px';af.style.top=(y0+(y1-y0)*e)+'px';af.style.width=(w0+(s-w0)*e)+'px';af.style.height=(h0+(s-h0)*e)+'px';af.style.setProperty('--p',p.toFixed(3))}
function afBlur(p){const b=p<.3?p/.3*3:3*(1-(p-.3)/.7);vfImgEl.style.filter=b>.05?`blur(${b.toFixed(2)}px)`:''}
function afHide(){af.classList.remove('on','lock','tap');vfImgEl.style.filter=''}
let afTapTO=0;
vfEl.addEventListener('click',e=>{if(e.target.closest('button')||$('shutter').classList.contains('hold'))return;
  const r=vfEl.getBoundingClientRect();FOCUS.x=clamp((e.clientX-r.left)/r.width,.08,.92);FOCUS.y=clamp((e.clientY-r.top)/r.height,.08,.92);
  af.classList.remove('on','lock','tap');afBox(1);void af.offsetWidth;af.classList.add('tap');hap('sel');
  clearTimeout(afTapTO);afTapTO=setTimeout(()=>af.classList.remove('tap'),1100)});
setupHold($('shutter'),{dur:1000,
  can:()=>S.shots<3,
  onStart:()=>{clearTimeout(afTapTO);af.classList.remove('tap','lock');afBox(0);af.classList.add('on');$('camHint').textContent=''},
  onProgress:p=>{afBox(p);afBlur(p)},
  onCancel:()=>{afHide();$('camHint').textContent='もう少し長く'},
  onDone:()=>{af.classList.add('lock');vfImgEl.style.filter='';capture()}});
// キーボードの V を「音量ボタン」として使える（パソコンでのデモ用）
addEventListener('keydown',e=>{if(cur==='cam'&&(e.key==='v'||e.key==='V')&&!e.repeat){const sh=$('shutter');sh._begin({preventDefault(){}})}});
addEventListener('keyup',e=>{if(cur==='cam'&&(e.key==='v'||e.key==='V')){$('shutter')._end(false)}});
async function capture(){
  hap('shutter');const fl=$('flash');fl.classList.remove('go');void fl.offsetWidth;fl.classList.add('go');
  $('vfDark').style.opacity=1;$('disc').style.transform='';$('camHint').textContent='';setTimeout(afHide,260);
  // 写真は見せない：ミルク色の「中身の見えない1枚」になってフィルムへ
  const vf=$('vf').getBoundingClientRect(),d=dev.getBoundingClientRect();const slot=$('camThumb').querySelector('.stk').getBoundingClientRect();
  const fly=document.createElement('div');fly.className='fly';const L=(vf.left-d.left)/SC,T=(vf.top-d.top)/SC,W=vf.width/SC,H=vf.height/SC;
  fly.style.cssText=`left:${L}px;top:${T}px;width:${W}px;height:${H}px;background:linear-gradient(165deg,#EEEBE4,#CDC8BC)`;dev.appendChild(fly);
  await sleep(140);
  fly.style.left=(slot.left-d.left)/SC+'px';fly.style.top=(slot.top-d.top)/SC+'px';fly.style.width=slot.width/SC+'px';fly.style.height=slot.height/SC+'px';fly.style.borderRadius='6px';
  await sleep(640);fly.remove();
  if(S.tripCam){const t=S.tripCam;S.tripCam=null;TD.used=Math.min(23,TD.used+1);TD.by[TD.used-1]='me';TD.at[TD.used-1]={t:S.t,pl:S.place||'',ph:S.front?'f':'c'};TD.justShot=true;hap('land',{norip:1});await sleep(300);go('td',{trip:t});gtoast(`${t.dest}のフィルムに入りました（${TD.used}/23）`);return}   // v143：Tripのフィルムで撮った
  if(S.shots===0)S.firstShotAt=S.t;S.shotLog.push({t:S.t,ph:S.front?'f':'c',tags:[...S.tags],place:S.place});S.shots++;$$('#camFilm i').forEach((f,i)=>f.classList.toggle('u',i<S.shots));hap('land',{norip:1});
  renderThumb();const ct=$('camThumb');ct.classList.remove('pop');void ct.offsetWidth;ct.classList.add('pop');
  const ac=$$('#accSlots i')[S.shots-1];ac&&(ac.classList.remove('land'),void ac.offsetWidth,ac.classList.add('land'));
  await sleep(380);
  if(S.opened<S.shots&&S.opened<3)go('rv');else go('home');
}

/* =========================================================
   ひらく（きのうが現像される）
   ========================================================= */
const YD=[{ph:'d',t:17*3600+12*60,tag:'#帰り道 #エモい',pl:'目黒区'},{ph:'e',t:22*3600+14*60,tag:'#夜のコンビニ',pl:'目黒区'},{ph:'f',t:9*3600+12*60,tag:'#教室 #ねむい',pl:'目黒区'}];
/* =========================================================
   v145：チェキの現像エンジン（実機は Metal の instaxDevelop と同じ式。reference/InstaxDevelop.metal）
   ・9:00 まで（現像中）は 6×8 の「気配」しか使わない ＝ 形は出ない
   ・ひらく時は、くっきりした写真が うす灰緑の膜の下から 暗い所 → 色 → 明るい所 の順に浮かぶ（ぼかしは使わない）
   ・はじめは青みどり寄り、最後にあたたかい色。できたあとも少しずつ濃くなる（後追い）
   ========================================================= */
const DVV=[.79,.83,.81];                                   // 現像前の膜（うす灰緑）
const DV_LMAX=.34, LAT={eCap:.55,satK:1.25};                  // 現像中の上限（ここまでは形が出ない）
const rmNow=()=>matchMedia('(prefers-reduced-motion: reduce)').matches;
const sstep=(a,b,x)=>{const k=clamp((x-a)/(b-a),0,1);return k*k*(3-2*k)};
const dvA=y=>.02+.30*Math.pow(y,1.2);                     // 浮かびはじめ：暗いほど早い
const dvEmerge=(y,t)=>{const a=dvA(y);return sstep(a,a+.55,t)};
function dvGrade(t){const deep=clamp((t-1)/.12,0,1),cool=1-sstep(.25,.85,t),warm=sstep(.65,1,t);
  return{sat:(.30+.70*sstep(.2,.95,t))*(1+.08*deep),con:(.72+.28*sstep(0,.9,t))*(1+.05*deep),gam:1+.14*deep,
    cast:[-.035*cool+.012*warm,.018*cool+.004*warm,.020*cool-.018*warm]}}
const DVIMG={},DVC={};
function dvImg(ph){if(!DVIMG[ph]){const im=new Image();im.src=PH[ph];DVIMG[ph]=im}return DVIMG[ph]}
Object.keys(PH).forEach(dvImg);
function dvCover(x,im,w,h){const ir=im.naturalWidth/im.naturalHeight,cr=w/h;let sw,sh,sx,sy;
  if(ir>cr){sh=im.naturalHeight;sw=sh*cr;sx=(im.naturalWidth-sw)/2;sy=0}else{sw=im.naturalWidth;sh=sw/cr;sx=0;sy=(im.naturalHeight-sh)/2}
  x.imageSmoothingEnabled=true;x.imageSmoothingQuality='high';x.drawImage(im,sx,sy,sw,sh,0,0,w,h)}
/* 気配：撮った時に端末で作る 6×8 の色（9:00 まではこれしか使わない） */
function dvGrid(ph){const k=ph+'|grid';if(DVC[k])return DVC[k];const im=dvImg(ph);if(!im.complete||!im.naturalWidth)return null;
  const c=document.createElement('canvas');c.width=60;c.height=80;const x=c.getContext('2d',{willReadFrequently:true});dvCover(x,im,60,80);
  const d=x.getImageData(0,0,60,80).data,g=new Float32Array(144);
  for(let gy=0;gy<8;gy++)for(let gx=0;gx<6;gx++){let r=0,gg=0,b=0;for(let yy=0;yy<10;yy++)for(let xx=0;xx<10;xx++){const q=((gy*10+yy)*60+gx*10+xx)*4;r+=d[q];gg+=d[q+1];b+=d[q+2]}
    const o=(gy*6+gx)*3;g[o]=r/25500;g[o+1]=gg/25500;g[o+2]=b/25500}
  return DVC[k]=g}
const bsw=t=>{const t2=t*t,t3=t2*t;return[(1-3*t+3*t2-t3)/6,(4-6*t2+3*t3)/6,(1+3*t+3*t2-3*t3)/6,t3/6]};   // 3次Bスプライン（角も線も出ない）
function dvPrep(ph,w,h,latent){const key=`${ph}|${w}|${latent?1:0}`;if(DVC[key])return DVC[key];
  const n=w*h,src=new Float32Array(n*3),Y=new Float32Array(n),A=new Float32Array(n);
  if(latent){const g=dvGrid(ph);if(!g)return null;
    for(let j=0;j<h;j++){const fy=(j+.5)/h*8-.5,iy=Math.floor(fy),wy=bsw(fy-iy);
      for(let i=0;i<w;i++){const fx=(i+.5)/w*6-.5,ix=Math.floor(fx),wx=bsw(fx-ix);let r=0,gg=0,b=0;
        for(let m=0;m<4;m++){const yy=clamp(iy-1+m,0,7);for(let q=0;q<4;q++){const xx=clamp(ix-1+q,0,5),ww=wy[m]*wx[q],o=(yy*6+xx)*3;r+=g[o]*ww;gg+=g[o+1]*ww;b+=g[o+2]*ww}}
        const o=(j*w+i)*3;src[o]=r;src[o+1]=gg;src[o+2]=b}}}
  else{const im=dvImg(ph);if(!im.complete||!im.naturalWidth)return null;const c=document.createElement('canvas');c.width=w;c.height=h;
    const x=c.getContext('2d',{willReadFrequently:true});dvCover(x,im,w,h);const d=x.getImageData(0,0,w,h).data;
    for(let i=0;i<n;i++){src[i*3]=d[i*4]/255;src[i*3+1]=d[i*4+1]/255;src[i*3+2]=d[i*4+2]/255}}
  for(let i=0;i<n;i++){const px=(i%w)/(w-1)*2-1,py=Math.floor(i/w)/(h-1)*2-1,v=1-.035*(px*px+py*py);   // レンズのわずかな周辺落ち（像の一部なので、像と一緒に出てくる）
    const o=i*3;src[o]*=v;src[o+1]*=v;src[o+2]*=v;const y=.299*src[o]+.587*src[o+1]+.114*src[o+2];Y[i]=y;A[i]=dvA(y)}
  return DVC[key]={w,h,n,src,Y,A}}
/* 1ピクセルずつ：膜の色 と 色づけした写真 を、浮かび方 e でまぜる（Metal の instaxDevelop と同じ） */
function dvPaint(buf,P,t,o={}){const g=dvGrade(t),sat=g.sat*(o.satK||1),con=g.con,gam=g.gam,cr=g.cast[0],cg=g.cast[1],cb=g.cast[2],cap=o.eCap||1;
  const n=P.n,src=P.src,Y=P.Y,A=P.A,V0=DVV[0],V1=DVV[1],V2=DVV[2];
  for(let i=0,q=0;i<n;i++,q+=4){let k=(t-A[i])/.55;k=k<0?0:k>1?1:k;let e=k*k*(3-2*k);if(e>cap)e=cap;
    const o3=i*3,y=Y[i];let r=y+(src[o3]-y)*sat,gg=y+(src[o3+1]-y)*sat,b=y+(src[o3+2]-y)*sat;
    r=(r-.5)*con+.5+cr;gg=(gg-.5)*con+.5+cg;b=(b-.5)*con+.5+cb;
    if(gam!==1){r=r>0?Math.pow(r,gam):r;gg=gg>0?Math.pow(gg,gam):gg;b=b>0?Math.pow(b,gam):b}
    buf[q]=(V0+(r-V0)*e)*255;buf[q+1]=(V1+(gg-V1)*e)*255;buf[q+2]=(V2+(b-V2)*e)*255;buf[q+3]=255}}
/* 現像液がひろがる：front（0=上・1=下）より下は膜。境目は少しぬれたように暗い */
function dvWaveFx(buf,w,h,front){const fr=front*h,band=h*.06;
  for(let j=0;j<h;j++){const d=j-fr;if(d<-band)continue;let m,k;
    if(d<0){m=1+d/band;m*=m;k=1-.10*m}else{m=1;k=1-.10*Math.exp(-d/band)}      // ぬれた所は少し暗く、後ろから乾いていく
    const hl=Math.exp(-Math.abs(d+2)/1.6)*.16;                              // 先の細い光（液のふち）
    for(let i=0;i<w;i++){const q=(j*w+i)*4;for(let c=0;c<3;c++){const v=DVV[c]*255*k+255*hl;buf[q+c]+=(v-buf[q+c])*m}}}}
function dvStats(buf,w,h,y0=0,y1=1){let n=0,sr=0,sg=0,sb=0,sl=0,sl2=0,ed=0,en=0;const j0=Math.floor(y0*h),j1=Math.min(h,Math.ceil(y1*h));
  const L=q=>(.299*buf[q]+.587*buf[q+1]+.114*buf[q+2])/255;
  for(let j=j0;j<j1;j++)for(let i=0;i<w;i++){const q=(j*w+i)*4,l=L(q);n++;sr+=buf[q];sg+=buf[q+1];sb+=buf[q+2];sl+=l;sl2+=l*l;
    if(i+1<w&&j+1<j1){ed+=Math.abs(l-L(q+4))+Math.abs(l-L(q+w*4));en++}}
  const m=sl/n;return{mean:[sr/n/255,sg/n/255,sb/n/255],luma:m,lumaStd:Math.sqrt(Math.max(0,sl2/n-m*m)),edge:ed/Math.max(1,en)}}
function dvFinalMean(ph){const g=dvGrid(ph);if(!g)return DVV.slice();const gr=dvGrade(1),m=[0,0,0];
  for(let i=0;i<48;i++){const o=i*3,y=.299*g[o]+.587*g[o+1]+.114*g[o+2],e=dvEmerge(y,1);
    for(let c=0;c<3;c++){let v=y+(g[o+c]-y)*gr.sat;v=(v-.5)*gr.con+.5+gr.cast[c];m[c]+=(DVV[c]+(v-DVV[c])*e)/48}}
  return m}

/* ---- ひらく（v145）：現像液がひろがる → 本物のチェキの濃くなり方 → 後追い。長押しは「あたためる」（8倍） ---- */
const RVW=360,RVH=480;
const RV={c:0,last:0,raf:0,press:false,rp:null,done:false,phase:'wave',t:0,fired:{},ph:'d',lat:null,rm:false,id:null};
function rvTiming(c,rm){                                   // c＝現像の時計（秒）。振動の AHAP も同じ時計で動く
  if(rm){if(c<.3)return{phase:'milky',t:0};if(c<2.3)return{phase:'develop',t:(c-.3)/2};return{phase:'after',t:1+.12*(1-Math.exp(-(c-2.3)/20))}}
  if(c<.7)return{phase:'wave',t:0,front:1-sstep(0,1,c/.7)};
  if(c<2)return{phase:'milky',t:0};
  if(c<11){const k=(c-2)/9;return{phase:'develop',t:k*k*(3-2*k)}}
  return{phase:'after',t:1+.12*(1-Math.exp(-(c-11)/20))}}
function rvDraw(){const cv=$('rvCv');if(!cv)return;const x=cv.getContext('2d');if(!RV.id)RV.id=x.createImageData(RVW,RVH);const b=RV.id.data;
  const T=rvTiming(RV.c,RV.rm);RV.phase=T.phase;RV.t=T.t;
  if(T.phase==='wave'){const L=dvPrep(RV.ph,RVW,RVH,true);if(L){if(!RV.lat){RV.lat=new Uint8ClampedArray(RVW*RVH*4);dvPaint(RV.lat,L,DV_LMAX,LAT)}b.set(RV.lat);dvWaveFx(b,RVW,RVH,T.front)}}
  else if(T.phase==='milky'){for(let q=0;q<b.length;q+=4){b[q]=DVV[0]*255;b[q+1]=DVV[1]*255;b[q+2]=DVV[2]*255;b[q+3]=255}}
  else{const P=dvPrep(RV.ph,RVW,RVH,false);if(P)dvPaint(b,P,T.t)}
  x.putImageData(RV.id,0,0);$('chek').style.setProperty('--dt',Math.min(1,T.t).toFixed(3))}
function rvHaps(){const f=RV.fired;if(!f.wave&&!RV.rm){f.wave=1;hap('dvWave',{norip:1})}
  if(RV.t>=.15&&!f.sh){f.sh=1;hap('dvShadow',{norip:1})}
  if(RV.t>=.55&&!f.co){f.co=1;hap('dvColor',{norip:1})}}
function rvLoop(now){const dt=Math.min(.1,(now-RV.last)/1000);RV.last=now;if(cur!=='rv'){RV.raf=0;return}
  RV.c+=dt*(RV.press&&!RV.done?8:1);rvDraw();rvHaps();RV.rp&&RV.rp.set(clamp(RV.c/11,0,1));
  if(!RV.done&&RV.phase==='after'){RV.done=true;if(RV.rp){RV.rp.stop();RV.rp=null}$('chek').classList.remove('press');$('rvHint').classList.remove('warm');developed()}
  RV.raf=RV.c<(RV.rm?62.3:71)?requestAnimationFrame(rvLoop):0}
ENTER.rv=()=>{const y=YD[S.opened]||YD[0];Object.assign(RV,{ph:y.ph,lat:null,c:0,t:0,fired:{},done:false,press:false,rm:rmNow()});RV.phase=RV.rm?'milky':'wave';
  $('rvTags').textContent=y.tag;$('rvLbl').textContent=`YESTERDAY · 11.25 · ${hm(y.t)}`;$('rvH').textContent=`${S.opened+1} / 3`;
  $('rvAfter').classList.remove('on');$('rvHint').style.opacity=1;$('rvHint').classList.remove('warm');
  const b=$('rvBloom');b.classList.remove('go');void b.offsetWidth;b.classList.add('go');b.style.opacity=0;
  cancelAnimationFrame(RV.raf);rvDraw();rvHaps();RV.last=performance.now();RV.raf=requestAnimationFrame(rvLoop)};
const chek=$('chek');
chek.addEventListener('pointerdown',e=>{if(RV.done)return;e.preventDefault();RV.press=true;chek.classList.add('press');$('rvHint').classList.add('warm');RV.rp=ramp();RV.rp.set(clamp(RV.c/11,0,1))});
['pointerup','pointerleave','pointercancel'].forEach(ev=>chek.addEventListener(ev,()=>{RV.press=false;chek.classList.remove('press');$('rvHint').classList.remove('warm');if(RV.rp){RV.rp.stop();RV.rp=null}}));
function developed(){hap('open');const fl=$('flash');fl.style.opacity=0;
  S.openedAt=S.t;S.opened=Math.min(3,S.opened+1);$('rvHint').style.opacity=0;
  const rest=3-S.opened;$('rvNote').textContent=rest>0?`あと${rest}枚は、今日撮るたびにひらきます`:'きのうの3枚、ぜんぶひらきました';
  $('rvAfter').classList.add('on');fillShare();}
/* v143：のせたら、すぐHome。ストーリーは下の小さなチップから（6秒で消える・×でも消せる）。のせる流れを止めない */
$('rvPost').onclick=()=>{hap('post');S.posted=true;S.postN++;S.mine[S.opened-1]={st:'post',at:S.t};go('home');stChip(true)};
$('rvKeep').onclick=()=>{hap('tap');S.kept=true;S.keepN++;S.mine[S.opened-1]={st:'keep',at:S.t};go('home')};
$('rvDel').onclick=()=>confirmBox('この写真を消しますか？','消した写真は、もとにもどせません。Friendにも出ません。','消す',()=>{S.mine[S.opened-1]={st:'del'};gtoast('写真を消しました');go('home')});

/* =========================================================
   シェアカード
   ========================================================= */
function fillShare(){const y=YD[Math.max(0,S.opened-1)]||YD[0];const w=(86400-y.t)+(S.openedAt||S.t);
  const H=Math.floor(w/3600),M=Math.floor(w/60)%60;
  $$('#c916 .w8 .disp').forEach(e=>e.textContent=`${H}H ${p2(M)}M`);$$('#c916 .cs-time .big .disp').forEach(e=>e.innerHTML=`${H}H<br>${p2(M)}M`);
  $$('#c916 .ln span')[0].textContent='SHOT '+hm(y.t);$$('#c916 .ln span')[1].textContent='OPENED '+hm(S.openedAt||S.t);
  $$('#c916 img').forEach(i=>i.src=PH[y.ph])}
$$('#shSeg button').forEach(b=>b.onclick=()=>{$$('#shSeg button').forEach(x=>x.classList.remove('on'));b.classList.add('on');hap('sel');
  $$('#c916 > div').forEach((d,k)=>d.style.opacity=k===+b.dataset.s?1:0)});
$('shGo').onclick=()=>{osShare({title:'ストーリーにのせる',sub:'9:16 · '+['Film','Time','Clean'][+(document.querySelector('#shSeg .on')||{dataset:{s:0}}).dataset.s],kind:'photo',done:()=>go('home')})};
$('shSave').onclick=e=>{hap('tap');okFlash(e.currentTarget,'');gtoast('画像を保存しました')};

/* =========================================================
   招待
   ========================================================= */
$$('#ipick button').forEach(b=>b.onclick=()=>{$$('#ipick button').forEach(x=>x.classList.remove('on'));b.classList.add('on');hap('sel');$('ipImg').src=b.querySelector('img').src});
$('invGo').onclick=()=>{osShare({title:'Lattagに招待',sub:'lattag.app/i/k8x2',kind:'link',done:()=>go('home')})};
$('invCopy').onclick=e=>{hap('tap');okFlash(e.currentTarget,'');gtoast('リンクをコピーしました')};
$('invQr').onclick=()=>openMyQr();

/* =========================================================
   プロフィール（思い出カレンダー）
   ========================================================= */
(()=>{const cal=$('cal');const first=new Date(2026,10,1).getDay();const keys=['a','b','c','d','e','f'];
  let h=['日','月','火','水','木','金','土'].map(w=>`<span class="wd">${w}</span>`).join('');
  for(let i=0;i<first;i++)h+='<span></span>';
  const skip=[3,9,10,17];
  for(let d=1;d<=30;d++){const fut=d>26,today=d===26,has=!fut&&!today&&!skip.includes(d);
    const k=keys[(d*5)%6];const pos=['50% 30%','30% 60%','70% 40%','50% 70%','40% 50%','60% 20%'][d%6];
    h+=`<span class="d${has?' p':''}${today?' today':''}${fut?' fut':''}">${has?`<img data-ph="${k}" style="object-position:${pos};filter:saturate(${.75+((d*7)%5)/10})">`:''}<span>${d}</span></span>`}
  cal.innerHTML=h;
  const s7=$('s7');let t='';for(let d=26,k=0;d>=20;d--,k++){const kk=keys[(d*5)%6];t+=`<div class="f"><img data-ph="${kk}"><span>11.${d}</span><b class="left">${d===26?'今日':'あと'+(d-19)+'日'}</b></div>`}
  s7.innerHTML=t;fillPh(cal);fillPh(s7);
  /* v148：Memories＝この14日（7×2）。写真のある日は写真、ない日は数字だけ。きょうは「現像中」：押すと現像中の画面へ */
  let m='';for(let d=13;d<=26;d++){const today=d===26,has=!today&&!skip.includes(d),k=keys[(d*5)%6],pos=['50% 30%','30% 60%','70% 40%','50% 70%','40% 50%','60% 20%'][d%6];
    const tg=has||today?'button':'span';   // 写真のない日は押せない（ボタンにしない）
    m+=`<${tg} class="d${has?' p':''}${today?' today':''}" data-d="${d}"${tg==='span'?' role="img"':''} aria-label="${today?'きょう。現像中の写真を見る':`11月${d}日${has?'の写真':'（写真なし）'}`}">${has?`<img data-ph="${k}" alt="" style="object-position:${pos}">`:''}${today?'<i class="dev" aria-hidden="true"></i>':''}<span class="n">${today?'今日':d}</span></${tg}>`}
  $('pfMem').innerHTML=m;fillPh($('pfMem'));
  /* v144：直近7日だけ。データのない日は低い点（棒が1本だけ立って壊れて見えないように） */
  const wk=[{d:'金',h:16},{d:'土',h:15},{d:'日',h:0},{d:'月',h:13},{d:'火',h:17},{d:'水',h:15},{d:'今日',h:14}];
  $('pfBars').innerHTML=wk.map((w,i)=>`<i class="${i===6?'t':(w.h?'':'z')}" style="height:${w.h?Math.max(10,w.h/19*100):0}%"></i>`).join('');
  $('pfDays').innerHTML=wk.map((w,i)=>`<span class="${i===6?'t':''}">${w.d}</span>`).join('');
  $('pfBars').setAttribute('role','img');$('pfBars').setAttribute('aria-label','直近7日の、見ないで待った時間。きょうは14時間')})();
/* v144：上の @ID はスクロールした時だけ出す（名前の下と二重にしない）。長い名前は字を小さくして1行に */
/* v147：上の @ID は、チェキの名前が上のフェードに入ってから出す（名前と二重にしない） */
const heroThr=card=>card?card.offsetTop+card.offsetHeight-60-138:210;
/* v148：上の @ID は、名前の下の @ID が上の帯に入ってから出す。帯は黒くぬる（下の文字が、時計の下にすけないように） */
const idThr=id=>{const e=$(id);return e?e.offsetTop+e.offsetHeight-96:210};
$('s-pf').querySelector('.pfs').addEventListener('scroll',e=>{const y=e.target.scrollTop,sc=$('s-pf');sc.classList.toggle('pf-under',y>8);sc.classList.toggle('pf-scrolled',y>idThr('pfId'))},{passive:true});
function fitText(h,max,min){if(!h)return;h.style.fontSize='';let f=max;h.style.fontSize=f+'px';while(h.scrollWidth>h.clientWidth+1&&f>min){f-=1;h.style.fontSize=f+'px'}}
function pfFit(){fitText(document.querySelector('.pf-head h1'),30,18)}
window.__pfFit=pfFit;

/* =========================================================
   シート
   ========================================================= */
function openSheet(n,quiet){closeSheets(true);const w=$('sh-'+n);if(!w)return;if(!quiet)hap('sheet');if(n==='dv')renderDv();if(n==='fr'&&typeof frRender==='function'){frRender();frSeg(S.frSegNext||'req');S.frSegNext=null}w.classList.add('on')}
function closeSheets(silent){const open=$$('.sheetwrap.on');open.forEach(w=>w.classList.remove('on'));if(open.length&&!silent)hap('sheet')}
$$('#sh-fr .req.sg .ok').forEach(b=>b.onclick=()=>{const k=b.closest('.req').dataset.k;fpAsk(k)});   /* v146：申請の状態は PEOPLE に1つだけ（プロフィールの［申請］と同じ） */
$$('#sh-fr .req .x').forEach(b=>b.onclick=()=>{hap('sel');b.closest('.req').style.display='none'});
$$('#sh-fr .seg button').forEach(b=>b.onclick=()=>{if(b.classList.contains('on')&&b.dataset.seg!=='q'){b.classList.remove('pop');void b.offsetWidth;b.classList.add('pop');return}frSeg(b.dataset.seg);hap('sel')});   // いまのタブをもう一度：小さくはずむだけ（振動なし）
function frSeg(k){const sh=$('frSheet');if(!sh)return;if(k!=='q')sh.dataset.seg=k;$$('#sh-fr .seg button').forEach(x=>{const on=x.dataset.seg===k;x.classList.toggle('on',on);x.setAttribute('aria-selected',on)})}

function renderDv(){const night=S.time==='night'&&S.t<9*3600;const n=night?3:S.shots;
  const times=night?['09:12','17:12','22:14']:[...Array(3)].map((_,i)=>i<S.shots?hm((S.firstShotAt||S.t)+i*1800):'—');
  $('dvFilms').innerHTML=[0,1,2].map(i=>`<div class="fm${i<n?'':' empty'}"><div class="w"></div><span>${times[i]}</span></div>`).join('');
  $('dvFrom').textContent=night?'撮った 09:12':(S.shots?'撮った '+hm(S.firstShotAt||S.t):'まだ撮っていない');
  const total=night?(9*3600+86400-(9*3600+12*60)):(toOpen()+(S.t-(S.firstShotAt||S.t)));const done=total-(night?9*3600-S.t:toOpen());
  $('dvBar').style.setProperty('--p',(S.shots||night?clamp(done/total,0.02,1)*100:0)+'%');
  $('dvCap').textContent=night?'9:00から撮れる':(S.shots?'中身は、あしたの9:00まで見えない':'24:00まで、あと3枚撮れる')}

/* =========================================================
   ドックのボタン
   ========================================================= */

$('bReset').onclick=()=>{Object.assign(S,{mine:[],shots:0,opened:0,posted:false,kept:false,postN:0,keepN:0,tags:[],firstShotAt:null,openedAt:null,shotLog:[],place:'目黒区',placeKind:'ku',trip:null,obDone:false});setFriends(true);setTrip(true);
  setTime('day');go('open')};   /* はじめての設定は、入るたびに最初から（ENTER.ob） */
$('bSpec').onclick=()=>{$('spec').classList.toggle('show');fit()};


/* =========================================================
   v135：撮影場所・現像中・Tripをつくる・空の画面
   ========================================================= */
Object.assign(S,{friends:true,hasTrip:true,place:'目黒区',placeKind:'ku',shotLog:[],trip:null});
Object.assign(HP,{
  peek:{ja:'ふっ（写真だけにした）',sw:'UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.5)',t:[0],v:[8],a:.3},
  sheet:{ja:'スッ（シートが出た／しまった）',sw:'UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.45)',t:[0],v:[6],a:.25},
  lensDown:{ja:'ふにっ（レンズを押した）',sw:'UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.6)',t:[0],v:[10],a:.4},
  charge:{ja:'カチ、カチ…だんだん強く（ためている）',sw:'CHHapticEngine transient×8（間隔 0.22→0.10秒・強さ 0.25→0.85・鋭さ 0.4→0.8）＋ continuous（強さ 0.1→0.5）',t:[],v:[0],a:.3},
  chargeDone:{ja:'パキッ＋成功（招待カードができた）',sw:'.rigid(1.0) → 0.08秒後 UINotificationFeedbackGenerator().notificationOccurred(.success)',t:[0,80,170],v:[30,50,16,40,30],a:1},
  chargeCancel:{ja:'すっと止まる（途中ではなした）',sw:'continuous の強さを 0.15秒で 0 にする',t:[],v:[0],a:.2},
  keep:{ja:'コトン（1年のこす1枚をきめた）',sw:'UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.7)',t:[0,60],v:[14,40,10],a:.6},
  print:{ja:'ジジジ（発券）',sw:'CHHaptic transient ×12・0.065秒おき（強さ0.35・鋭さ0.9）',t:[0,65,130,195,260,325,390,455,520,585,650,715],v:[6,59,6,59,6,59,6,59,6,59,6,59,6,59,6,59],a:.5},
  tear:{ja:'ビリッ（ちぎれる）',sw:'.rigid(0.9) → continuous 0.12秒（強さ0.6・鋭さ1.0）',t:[0,40],v:[24,16,40],a:.8},
  peekMine:{ja:'トッ（自分の写真がならんだ）',sw:'UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.5)',t:[0],v:[12],a:.45},
  chekiSet:{ja:'ジッ…トッ（プロフィールの写真がチェキになった）',sw:'.soft(0.45) → 1.6秒後 .rigid(0.5)。現像の始まりと終わり',t:[0,1600],v:[14,0,12],a:.45},
  devin:{ja:'ふわ…（待っている写真を見た）',sw:'CHHaptic continuous 1.2秒（強さ 0.1→0.4→0・鋭さ0.1）',t:[0,260,560,900],v:[8,250,8,290,12,330,8],a:.4},
});
/* ---- v143：共有シート（iOSの共有シートのモック）。アプリのロゴは使わない ---- */
let osDone=null;
function osShare(o){osDone=o.done||null;$('osT').textContent=o.title||'';$('osS').textContent=o.sub||'';$('osTh').innerHTML=o.kind==='story'?ICON.play:o.kind==='photo'?ICON.image:ICON.link;openSheet('os')}
$('osApps').addEventListener('click',e=>{const b=e.target.closest('[data-app]');if(!b)return;hap('tap');closeSheets(true);gtoast(`${b.dataset.app}にわたしました`);const d=osDone;osDone=null;d&&setTimeout(d,250)});
$('osActs').addEventListener('click',e=>{const b=e.target.closest('[data-act]');if(!b)return;hap('tap');closeSheets(true);gtoast(b.dataset.act==='copy'?'リンクをコピーしました':'写真に保存しました')});
let gtTO=0;function gtoast(t){const g=$('gtoast');g.textContent=t;g.classList.add('on');clearTimeout(gtTO);gtTO=setTimeout(()=>g.classList.remove('on'),1800)}

/* ---- Friend0人／Trip まだない（ドックで切りかえ） ---- */
function setFriends(on){S.friends=on;dev.classList.toggle('no-friends',!on);$$('[data-fr]').forEach(b=>b.classList.toggle('on',(b.dataset.fr==='1')===on));
  $$('.tabi .badge').forEach(x=>x.style.display=on?'grid':'none');ntSync();if(cur==='nt')ntRender();$$('.sech small')[0]&&($$('.sech small')[0].style.display='');
  window.__tagSync&&window.__tagSync()}
function setTrip(on){S.hasTrip=on;$('s-trip').classList.toggle('empty',!on);$$('[data-tp]').forEach(b=>b.classList.toggle('on',(b.dataset.tp==='1')===on))}
$$('[data-fr]').forEach(b=>b.onclick=()=>{setFriends(b.dataset.fr==='1');go('home')});
$$('[data-tp]').forEach(b=>b.onclick=()=>{setTrip(b.dataset.tp==='1');go('trip')});
$$('.nfreq').forEach(b=>b.onclick=()=>{if(b.classList.contains('ghost'))return;b.textContent='申請ずみ';b.className='pill ghost nfreq';b.style.background='var(--s3)';hap('post')});
$$('.nf-card .x').forEach(b=>b.onclick=()=>{hap('sel');const c=b.closest('.nf-card');c.style.transition='all .3s';c.style.opacity=0;c.style.transform='scale(.9)';setTimeout(()=>c.remove(),300)});

$$('[data-nf="qr"]').forEach(b=>b.onclick=()=>openMyQr());
$$('[data-nf="id"]').forEach(b=>b.onclick=()=>{openSheet('fr');$('frQ').focus({preventScroll:true})});
$$('.te-ideas button').forEach(b=>b.onclick=()=>{hap('tap');go('tc',{dest:b.dataset.dest})});

/* ---- 撮影場所（区・市・町・村まで） ---- */
const PLACES={ku:'目黒区',pref:'東京都',word:'屋上',none:null};
function renderLoc(){$$('#sh-loc .lo').forEach(b=>b.classList.toggle('on',b.dataset.p===S.placeKind));
  const m=$('locMap');m.classList.toggle('wide',S.placeKind==='pref');m.classList.toggle('none',S.placeKind==='none'||S.placeKind==='word');
  $('locAl').innerHTML={ku:'目黒区<small>MEGURO</small>',pref:'東京都<small>TOKYO</small>',word:'屋上<small>地図には出ない</small>',none:'場所なし<small>NO PLACE</small>'}[S.placeKind];
  $('locWordT').textContent=S.placeKind==='word'?'屋上':'ことばで書く'}
function syncPlace(){$('tgPlL').textContent=S.place||'場所なし';$('tgPlace').setAttribute('aria-label',`撮影場所：${S.place||'なし'}`);$('tgPlace').classList.toggle('on',!!S.place);if(cur==='cam')renderCamChips()}
function openLoc(){openSheet('loc');renderLoc()}
$$('#sh-loc .lo').forEach(b=>b.onclick=()=>{S.placeKind=b.dataset.p;S.place=PLACES[b.dataset.p];hap('sel');renderLoc();syncPlace()});
$('tgPlace').onclick=openLoc;
$('bLoc').onclick=()=>{go('tag');setTimeout(openLoc,350)};

/* ---- 撮影：場所チップ・左のフィルム・ズーム ---- */
function renderCamChips(){$('camChips').innerHTML=(S.tripCam?`<span class="trp">${ICON.ticket}${S.tripCam.dest}のフィルム ${TD.used}/23</span>`:'')+`<button class="cp" id="camPlace">${ICON.pin}${S.place||'場所なし'}${ICON.chevD}</button>`+(S.song!=null&&!S.tripCam?`<span class="so">${ICON.music}${SONGS[S.song][0]}</span>`:'')+(S.tripCam?'':S.tags.map(t=>`<span class="t">${t}</span>`).join(''));
  $('camPlace').onclick=openLoc}
function renderThumb(){const n=S.shots,t=$('camThumb');t.querySelector('.stk').classList.toggle('empty',n===0);
  $$('#camThumb .stk i').forEach((x,i)=>x.style.display=(n===0?i===0:i<n)?'block':'none');const b=t.querySelector('b');b.textContent=n;b.style.display=n?'grid':'none'}
$('camThumb').onclick=()=>{hap('tap');go('dev')};
$$('#zoom button').forEach(b=>b.onclick=()=>{$$('#zoom button').forEach(x=>x.classList.remove('on'));b.classList.add('on');hap('sel');$('vfImg').style.scale=b.dataset.z});

/* ---- 現像中（v145）：同じエンジンで「気配」だけ。濃くなるのは1時間に1段（何度見に来ても、1時間のうちは変わらない） ---- */
let devI=0;const DVR={t:[],raf:0};
function devItems(){const night=S.time==='night'&&S.t<9*3600;
  if(night)return YD.map(y=>({t:y.t,ph:y.ph,tags:y.tag.replace(/#/g,'').split(' '),place:'目黒区',night:true})).sort((a,b)=>a.t-b.t);
  return S.shotLog.slice()}
function dvStep(shot,now,night){const total=(86400-shot)+9*3600,el=night?(86400-shot)+now:(now-shot),n=Math.ceil(total/3600);
  return{done:clamp(Math.floor(el/3600),0,n),total:n,totalSec:total}}
window.__dvStep=(shot,now,night)=>{const s=dvStep(shot,now,!!night);return{done:s.done,total:s.total}};
/* いま何段目か。モックの「現像」ボタンで見る時は、その段の 18分目にいることにする */
function devDone(s){const st=dvStep(s.t,S.t,!!s.night);return S.devPreview!=null?Math.round(S.devPreview*(st.total-1)):st.done}
function dvFrac(s){const st=dvStep(s.t,S.t,!!s.night);return clamp(devDone(s)/Math.max(1,st.total-1),0,1)}   // 9:00 の前の1時間で、いちばん濃い気配になる
function latentT(s){return s?DV_LMAX*(1-Math.pow(1-dvFrac(s),1.5)):0}
function devPaint(cv,s,t){const P=dvPrep(s.ph,cv.width,cv.height,true);if(!P)return;const x=cv.getContext('2d'),id=x.createImageData(cv.width,cv.height);dvPaint(id.data,P,t,LAT);x.putImageData(id,0,0)}
function devRemain(){const night=S.time==='night'&&S.t<9*3600,it=devItems()[0];
  if(S.devPreview!=null&&it)return Math.max(0,dvStep(it.t,S.t,!!it.night).totalSec-(devDone(it)*3600+1080));
  return night?9*3600-S.t:(S.shotLog.length?toOpen():toLightsOut())}
ENTER.dev=()=>{const night=S.time==='night'&&S.t<9*3600;const items=devItems();const rest=night?0:3-items.length;
  const pages=items.map((s,k)=>`<div class="dpg"><div class="dfr" data-k="${k}"><div class="dw"><canvas width="240" height="320" role="img" aria-label="${hm(s.t)}に撮った写真。現像中"></canvas><i class="chem"></i><i class="grain"></i><i class="gl"></i></div><div class="cap"><small>${s.tags.length?s.tags.map(t=>'#'+t).join(' '):'タグなし'}</small><span class="stamp">'26 11 ${night?'25':'26'}</span></div></div></div>`);
  if(rest>0)pages.push(`<div class="dpg"><div class="dfr empty"><div class="dw"><div class="eh"><span class="num">${rest}</span><small>のこり${rest}枚</small><button class="pill lime" data-go="tag">撮る</button></div></div></div></div>`);
  $('dpager').innerHTML=pages.join('');$('dpager').scrollLeft=0;devI=0;dvPagerFx();
  $('ddots').innerHTML=pages.length>1?pages.map((_,k)=>`<button data-k="${k}" class="${k?'':'on'}" aria-label="${k+1}枚目"></button>`).join(''):'';
  $('devCnt').textContent=`${items.length}/3`;
  const none=!night&&items.length===0;
  $('devSub').textContent=night?'9:00に見られる':none?'撮った写真は、ここに入ります':'あしたの9:00に見られる';
  $('devCap').textContent=night?'9:00まで':none?'24:00まで':'見られるまで';$('devN').textContent=hmShort(devRemain());
  devMeta(0);
  cancelAnimationFrame(DVR.raf);DVR.t=items.map(()=>0);
  const frs=$$('#dpager .dfr:not(.empty)');
  frs.forEach((f,i)=>{if(i>0){DVR.t[i]=latentT(items[i]);devPaint(f.querySelector('canvas'),items[i],DVR.t[i])}});
  if(frs.length){setTimeout(()=>{if(cur==='dev')hap('devin',{norip:1})},280);
    const t0=performance.now(),cv=frs[0].querySelector('canvas'),goal=latentT(items[0]),sq=$$('#dwedge i.on');devPaint(cv,items[0],0);
    /* 開くたびに「ここまでの夜」を 1.4 秒で早送り：プリントが濃くなるのと一緒に、ウェッジのマスが1つずつ埋まる */
    const step=now=>{const k=rmNow()?1:clamp((now-t0-260)/1400,0,1),e=1-Math.pow(1-k,3);DVR.t[0]=goal*e;devPaint(cv,items[0],DVR.t[0]);
      const shown=Math.round(e*sq.length);sq.forEach((q,i)=>q.classList.toggle('sh',i<shown));
      if(k<1&&cur==='dev')DVR.raf=requestAnimationFrame(step)};DVR.raf=requestAnimationFrame(step)}
  frs.forEach(f=>{f.onclick=()=>{f.classList.remove('wob');void f.offsetWidth;f.classList.add('wob');hap('warn');const d=$('dtoast');d.classList.add('on');clearTimeout(d._t);d._t=setTimeout(()=>d.classList.remove('on'),1300)};
    f.addEventListener('animationend',e=>{if(e.animationName==='wob')f.classList.remove('wob')});
    /* かたむけると、プリントが少し傾いてツヤが動く（実機は CoreMotion。モックは指／マウスの位置） */
    f.addEventListener('pointermove',e=>{if(rmNow())return;const r=f.getBoundingClientRect(),x=clamp((e.clientX-r.left)/r.width,0,1),y=clamp((e.clientY-r.top)/r.height,0,1);
      f.classList.add('tilt');f.style.setProperty('--rx',((.5-y)*7).toFixed(2)+'deg');f.style.setProperty('--ry',((x-.5)*9).toFixed(2)+'deg');
      f.style.setProperty('--gx',((x-.5)*44).toFixed(1)+'%');f.style.setProperty('--gy',((y-.5)*30).toFixed(1)+'%')});
    f.addEventListener('pointerleave',()=>f.classList.remove('tilt'))})};
/* となりのプリントは小さく・暗く（実機は .scrollTransition） */
function dvPagerFx(){const pg=$('dpager'),w=pg.clientWidth||1;$$('#dpager .dpg').forEach((d,i)=>{const off=clamp(Math.abs(i-pg.scrollLeft/w),0,1);d.style.scale=String(1-.08*off);d.style.opacity=String(1-.5*off)})}
/* ステップウェッジ：1マス＝1時間。マスの色は、この写真が最後になる色へ少しずつ近づく（形は出ない） */
function devMeta(k){const items=devItems(),s=items[k];
  if(s){$('dmeta').textContent=`${hm(s.t)}に撮った · ${s.place||'場所なし'}`;$('dwedgeBox').style.display='block';
    const st=dvStep(s.t,S.t,!!s.night),done=devDone(s),fin=dvFinalMean(s.ph);
    $('dwedge').innerHTML=Array.from({length:st.total},(_,i)=>{if(i>=done)return '<i></i>';const f=(i+1)/st.total,c=DVV.map((v,j)=>Math.round((v+(fin[j]-v)*f)*255));
      return `<i class="on sh${i===done-1?' cur':''}" style="background:rgb(${c})"></i>`}).join('');
    $('dwedge').setAttribute('aria-label',`現像 ${st.total}段のうち ${done}段`);
    $('dlFrom').textContent=(s.night?'きのう ':'')+hm(s.t);$('dlTo').textContent=s.night?'9:00':'あした 9:00'}
  else{$('dmeta').textContent='今日は、まだ撮れる';$('dwedgeBox').style.display='none'}}
$('dpager').addEventListener('scroll',()=>{dvPagerFx();const pg=$('dpager');const k=Math.round(pg.scrollLeft/pg.clientWidth);if(k!==devI){devI=k;hap('sel',{norip:1});$$('#ddots button').forEach((b,i)=>b.classList.toggle('on',i===k));devMeta(k)}},{passive:true});
$('ddots').addEventListener('click',e=>{const b=e.target.closest('button');if(!b)return;const pg=$('dpager');pg.scrollTo({left:pg.clientWidth*+b.dataset.k,behavior:'smooth'})});
/* モックだけ：現像の進みを先に見る（撮った直後／まんなか／9:00直前） */
$$('.dock [data-dp]').forEach(b=>b.onclick=()=>{S.devPreview=+b.dataset.dp;$$('.dock [data-dp]').forEach(x=>x.classList.toggle('on',x===b));if(cur==='td'){tdRender();return}if(cur==='dev')go('dev');else $('bDev').click()});   // v147：Trip の中なら、その場で山の現像が進む
window.__dv={emerge:dvEmerge,grade:dvGrade,latentMax:()=>DV_LMAX,items:()=>devItems(),printT:k=>DVR.t[k],latentT:k=>latentT(devItems()[k]),
  state:()=>({phase:RV.phase,t:RV.t,c:RV.c}),
  canvasStats(sel,y0=0,y1=1){const cv=document.querySelector(sel);const d=cv.getContext('2d').getImageData(0,0,cv.width,cv.height).data;return dvStats(d,cv.width,cv.height,y0,y1)},
  sample(ph,t){const w=240,h=320,buf=new Uint8ClampedArray(w*h*4);let P;
    if(t==='src'){P=dvPrep(ph,w,h,false);for(let i=0;i<P.n;i++){buf[i*4]=P.src[i*3]*255;buf[i*4+1]=P.src[i*3+1]*255;buf[i*4+2]=P.src[i*3+2]*255;buf[i*4+3]=255}}
    else if(t==='latentMax'){P=dvPrep(ph,w,h,true);dvPaint(buf,P,DV_LMAX,LAT)}
    else{P=dvPrep(ph,w,h,false);dvPaint(buf,P,t)}
    return dvStats(buf,w,h)}};
$('bDev').onclick=()=>{if(S.time!=='night'&&S.shotLog.length===0){S.shotLog=[{t:9*3600+12*60,ph:'a',tags:['ねむい'],place:'目黒区'},{t:11*3600+48*60,ph:'b',tags:['放課後','しあわせ'],place:'目黒区'}];
  S.shots=2;S.firstShotAt=9*3600+12*60;S.opened=Math.max(S.opened,2)}go('dev')};

/* =========================================================
   v143：Trip（このTripだけのQR・一覧・つくる・中の画面・トーク・写真ビューア・Recap）
   ・Tripの写真は、Friendのストーリーにはつながらない。写真は専用のビューアで見る
   ・QRは本当に読める（qrcode-generator, MIT）。中身は https://lattag.app/t/<コード>。コードは行き先と日にちから決まる
   ========================================================= */
const DCODE={'京都':'KYO','大阪':'OSA','沖縄':'OKA','北海道':'HKD','東京':'TYO','福岡':'FUK','名古屋':'NGO','金沢':'KMQ','広島':'HIJ','箱根':'HKN','横浜':'YOK','神戸':'UKB','仙台':'SDJ',
  '修学旅行':'SCH','部活の合宿':'CMP','卒業旅行':'GRD','近所':'NBR','遠足':'EXC','文化祭':'FES','オープンキャンパス':'OPC','花火大会':'HNB','初詣':'HTM','海':'SEA','誕生日':'BDY','テーマパーク':'PRK','スキー合宿':'SKI','ライブ遠征':'LIV'};
const DEST_ROWS=[['京都','大阪','沖縄','北海道','東京','福岡','金沢','広島','箱根','神戸','仙台','名古屋'],
  ['修学旅行','部活の合宿','卒業旅行','遠足','文化祭','オープンキャンパス','スキー合宿','ライブ遠征'],
  ['近所','海','花火大会','初詣','誕生日','テーマパーク','横浜'],
  ['春休み','夏休み','冬休み','週末','日帰り','お泊まり会','卒業式のあと','テストおわり']];
const FRS=[['yoko','ようこ','g-yo','よ'],['rena','れな','g-re','れ'],['kai','かい','g-ka','か'],['mio','みお','g-mi','み'],['saki','さき','g-sa','さ']];
const md=d=>`${d.getMonth()+1}.${p2(d.getDate())}`;
const TODAY=new Date(2026,10,26),DAYMS=864e5;
const tripDays=t=>Math.round((t.to-t.from)/DAYMS)+1;
const fr=k=>k==='me'?['me','あなた','me','']:FRS.find(x=>x[0]===k)||['?','?','',''];
const avaH=(k,sz='s28')=>k==='me'?`<span class="ava ${sz} me"><img src="${PH.c}" alt=""></span>`:`<span class="ava ${sz} ${fr(k)[2]}" aria-hidden="true">${fr(k)[3]}</span>`;
function tripCode(t){let h=2166136261;for(const ch of `${t.dest}|${+t.from}|${+t.to}`){h^=ch.codePointAt(0);h=Math.imul(h,16777619)>>>0}
  const A='ABCDEFGHJKLMNPQRSTUVWXYZ23456789';let k='';for(let i=0;i<4;i++){k+=A[h%32];h=Math.floor(h/32)}return (DCODE[t.dest]||'TRP')+'-'+k}
const tripUrl=t=>'https://lattag.app/t/'+tripCode(t);
/* 誤り訂正H（3割まで欠けても読める）。真ん中にアプリの#をのせる */
/* v144：点は角を丸く、3つの目は角を少しだけ丸く（丸めすぎると読めないカメラがある：OpenCVで確かめた上限）。誤り訂正Hのまま */
function qrSvg(text){const q=qrcode(0,'H');q.addData(text);q.make();const n=q.getModuleCount();let d='';
  const eye=(r,c)=>(r<7&&c<7)||(r<7&&c>=n-7)||(r>=n-7&&c<7);const k=.3;
  for(let r=0;r<n;r++)for(let c=0;c<n;c++)if(q.isDark(r,c)&&!eye(r,c))d+=`M${c+k} ${r}h${1-2*k}a${k} ${k} 0 0 1 ${k} ${k}v${1-2*k}a${k} ${k} 0 0 1 -${k} ${k}h-${1-2*k}a${k} ${k} 0 0 1 -${k} -${k}v-${1-2*k}a${k} ${k} 0 0 1 ${k} -${k}z`;
  const eyes=[[0,0],[0,n-7],[n-7,0]].map(([r,c])=>`<g data-eye><rect x="${c+.5}" y="${r+.5}" width="6" height="6" rx=".4" fill="none" stroke="#0B0D06" stroke-width="1"/><rect x="${c+2}" y="${r+2}" width="3" height="3" rx=".2" fill="#0B0D06"/></g>`).join('');
  const L=Math.round(n*.2),o=(n-L)/2;
  return `<svg viewBox="-3 -3 ${n+6} ${n+6}" role="img" aria-label="QRコード：${text}"><rect x="-3" y="-3" width="${n+6}" height="${n+6}" fill="#fff"/><path d="${d}" fill="#0B0D06"/>${eyes}`
    +`<rect x="${o-.8}" y="${o-.8}" width="${L+1.6}" height="${L+1.6}" rx="${(L+1.6)*.26}" fill="#fff"/><rect x="${o}" y="${o}" width="${L}" height="${L}" rx="${L*.24}" fill="#C8F25A"/>`
    +window.APPICON.replace('<svg ',`<svg x="${o+L*.16}" y="${o+L*.13}" width="${L*.68}" height="${L*.74}" `)+'</svg>'}
window.__trip={code:tripCode,url:tripUrl};

/* ---- Tripのデータ（モック） ---- */
const TRIPS={
  osa:{id:'osa',dest:'大阪',from:new Date(2026,10,25),to:new Date(2026,10,27),mem:['yoko','rena','kai'],unread:2,
    tk:[{sys:'11.26 9:00 · 1日目の写真が18枚ひらきました',act:'day1'},{by:'rena',ph:'e',cap:"道頓堀 '26 11 26"},{by:'rena',text:'ついた！'},{by:'me',stk:'たこ焼き'},{by:'kai',text:'あした何時に集合？'},{by:'yoko',text:'10時に駅で！'}]},
  cmp:{id:'cmp',dest:'部活の合宿',from:new Date(2026,10,8),to:new Date(2026,10,10),mem:['yoko','rena','kai','mio'],cover:'a',n:41},
  kyo:{id:'kyo',dest:'京都',from:new Date(2026,9,12),to:new Date(2026,9,13),mem:['rena','kai'],cover:'c',n:26}};
let TRIP=TRIPS.osa;
const PLC={'大阪':['道頓堀','通天閣','新世界','大阪城','梅田','心斎橋'],'部活の合宿':['体育館','グラウンド','食堂','宿舎','バス','河原'],'京都':['清水寺','鴨川','嵐山','祇園','錦市場','京都駅']};
const POS=['50% 30%','30% 60%','70% 40%','50% 70%','20% 50%','60% 20%','80% 80%','40% 40%','50% 90%'];
/* その日に、みんなが撮った写真（同じ写真でも切り取りと寄りを変える） */
function tripShots(t,day,n){const who=['me',...t.mem],out=[];
  for(let k=0;k<n;k++){const m=9*60+Math.floor(k*(12*60)/n)+((k*17+day*7)%29);
    out.push({ph:'abcdef'[(day*7+k*5+t.dest.length)%6],pos:POS[(k+day)%9],z:1+((k+day)%3)*.16,by:who[(k*3+day)%who.length],
      tm:`${Math.floor(m/60)}:${p2(m%60)}`,pl:(PLC[t.dest]||['とちゅう'])[(k+day)%6],day})}
  return out}
function dayInfo(t,d){const date=new Date(+t.from+(d-1)*DAYMS),diff=Math.round((date-TODAY)/DAYMS);
  return {date,diff,st:diff<0?'open':diff===0?'now':diff===1?'next':'later'}}
function tripNowDay(t){const n=tripDays(t);for(let d=1;d<=n;d++)if(dayInfo(t,d).diff===0)return d;return 0}
function tripStatus(t){const n=tripDays(t),d=tripNowDay(t),until=Math.round((t.from-TODAY)/DAYMS);
  if(d)return `${d}日目 / ${n}日間`;if(until>0)return until===1?'あした出発':`${until}日後に出発`;return 'おわった'}
function toOpenTrip(){return (86400-S.t)+9*3600}
const TCOL={'g-yo':'#A8225F','g-re':'#2850B8','g-ka':'#4A2FB0','g-mi':'#7E4A08','g-sa':'#1A6B44',me:'#3A5C07'};   // ミルク色のコマの上で 4.5:1 以上   // フィルムのコマに書く頭文字の色

/* ---- QRのシート ---- */
let tqTrip=null;
function tqMode(trip){$('tqLbl').textContent=trip?'LATTAG TRIP':'LATTAG ID';$('tqCard').classList.toggle('qstub',!!trip);$('tqNote').querySelector('span').textContent=trip?'読みこんだ人は、このTripに参加できる':'読みこむと、Friend申請が届く'}
function openMyQr(){tqTrip=null;tqMode(false);const nm=(document.querySelector('.pf-head h1')||{}).textContent||'たつき',id=ME_ID();
  $('tqCode').textContent='@'+id;$('tqQr').innerHTML=qrSvg('https://lattag.app/u/'+id);$('tqT').textContent=nm;$('tqS').textContent='Friendに読んでもらう';openSheet('tq')}
const ME_ID=()=>(((document.querySelector('.pf-head small')||{}).textContent||'@tatsuki').match(/@([a-z0-9._]+)/)||[0,'tatsuki'])[1];
function openTq(t){tqTrip=t;tqMode(true);$('tqCode').textContent=tripCode(t);fillStub(t,{c3:'tqC3',dn:'tqDn',dt:'tqDt'});$('tqQr').innerHTML=qrSvg(tripUrl(t));$('tqT').textContent=t.dest;
  $('tqS').textContent=`${t.mem.length+1}人が参加中`;openSheet('tq')}   /* v144：日にちは上の行にあるので、ここは人数だけ */
function okFlash(b,txt){const o=b.dataset.o||b.innerHTML;b.dataset.o=o;b.innerHTML=ICON.check+txt;b.classList.add('done');clearTimeout(b._t);b._t=setTimeout(()=>{b.innerHTML=o;b.classList.remove('done')},1600)}
$('tqCopy').onclick=e=>{hap('tap');okFlash(e.currentTarget,'コピーした');gtoast('リンクをコピーしました')};
$('tqSend').onclick=()=>{hap('tap');osShare(tqTrip?{title:`「${tqTrip.dest}」のTripに招待`,sub:tripUrl(tqTrip),kind:'link'}:{title:'LattagでFriendになる',sub:'lattag.app/u/'+ME_ID(),kind:'link'})};
$('tqSave').onclick=e=>{hap('tap');okFlash(e.currentTarget,'保存した');gtoast('QRを写真に保存しました')};

/* ---- QRで参加（v148：画面いっぱいのカメラ。わくにQRが入ると見つかる。ライト／写真から／パスワード） ---- */
let jnTO=0;const JOIN={id:'oka',dest:'沖縄',from:new Date(2026,11,3),to:new Date(2026,11,10),mem:['rena','kai'],tk:[{sys:'れながTripをつくりました'}]};
const jnHintT='QRをわくに入れる';
function jnFound(){clearTimeout(jnTO);if(!$('jnFound').hidden)return;$('jnCam').classList.add('ok');$('jnHint').textContent='みつけた';$('jnFound').hidden=false;$('jnGo').disabled=false;hap('sel')}
function jnPwOpen(){clearTimeout(jnTO);$('jnSheet').classList.add('pw');$('jnHint').textContent='パスワードを入れる';const i=$('jnPw');i.value='';i.focus({preventScroll:true})}
function jnPwClose(){$('jnSheet').classList.remove('pw');$('jnPw').blur();if($('jnFound').hidden)$('jnHint').textContent=jnHintT}
const jnNorm=v=>v.toUpperCase().replace(/[^A-Z0-9]/g,'');
function jnPwInput(){const i=$('jnPw'),raw=jnNorm(i.value).slice(0,7),v=raw.length>3?raw.slice(0,3)+'-'+raw.slice(3):raw;if(i.value!==v)i.value=v;
  if(raw.length<7)return;
  if(raw===jnNorm(tripCode(JOIN))){jnPwClose();jnFound();return}
  hap('warn');$('jnHint').textContent='見つかりません';const r=$('jnPwRow');r.classList.remove('no');void r.offsetWidth;r.classList.add('no')}
function openJoin(){clearTimeout(jnTO);$('jnCam').classList.remove('ok');$('jnSheet').classList.remove('pw','lit');$('jnHint').textContent=jnHintT;$('jnFound').hidden=true;$('jnGo').disabled=true;
  $('jnLight').setAttribute('aria-pressed','false');$('jnPw').value='';
  openSheet('jn');jnTO=setTimeout(()=>{if($('sh-jn').classList.contains('on')&&!$('jnSheet').classList.contains('pw'))jnFound()},1700)}
$('jnLight').onclick=()=>{const on=$('jnLight').getAttribute('aria-pressed')!=='true';$('jnLight').setAttribute('aria-pressed',String(on));$('jnSheet').classList.toggle('lit',on);hap('sel')};
$('jnPhoto').onclick=()=>{hap('tap');jnPwClose();jnFound()};   // 写真の中のQRを読む（実機：写真をえらぶ → Vision でQRをさがす）
$('jnPaste').onclick=()=>{hap('tap');jnPwOpen()};
$('jnPwX').onclick=e=>{e.preventDefault();hap('tap');jnPwClose()};
$('jnPw').addEventListener('input',jnPwInput);
$('jnPw').addEventListener('keydown',e=>{if(e.key==='Enter'){e.preventDefault();const r=jnNorm($('jnPw').value);if(r.length<7){hap('warn');const w=$('jnPwRow');w.classList.remove('no');void w.offsetWidth;w.classList.add('no')}}else if(e.key==='Escape'){e.stopPropagation();jnPwClose()}});
$('jnCam').addEventListener('click',()=>{if($('jnSheet').classList.contains('pw'))jnPwClose()});   // カメラを押すと、パスワードをやめてカメラにもどる
kbBuild('en','完了',$('jnKb'));
$('jnKb').addEventListener('pointerdown',e=>{const k=e.target.closest('[data-k]');e.preventDefault();if(!k)return;k.classList.add('dn');setTimeout(()=>k.classList.remove('dn'),110);
  const i=$('jnPw'),c=k.dataset.k;if(c==='del')i.value=i.value.slice(0,-1);else if(c==='enter'){i.dispatchEvent(new KeyboardEvent('keydown',{key:'Enter'}));return}else if(c.length===1)i.value+=c;else return;
  i.dispatchEvent(new Event('input',{bubbles:true}))});
window.__jn={code:()=>tripCode(JOIN)};
function joinTrip(t){TRIPS[t.id]=t;S.trip=t;setTrip(true)}
$('jnGo').onclick=()=>{if($('jnGo').disabled)return;hap('post');joinTrip(JOIN);closeSheets(true);go('trip');gtoast('「沖縄」に参加しました')};
$('trJoin').onclick=openJoin;$('teJoin').onclick=openJoin;

/* ---- Trip一覧 ---- */
function trRender(){const t=TRIPS.osa,n=tripDays(t),nd=tripNowDay(t);
  $('trCode').textContent=DCODE[t.dest]||'TRP';$('trH').textContent=t.dest;$('trF').textContent=md(t.from);$('trT').textContent=md(t.to);
  $('trSt').innerHTML=`<i></i>${tripStatus(t)}`;$('trDot').style.left=`${nd?((nd-.5)/n*100):0}%`;
  $('trA').innerHTML=['me',...t.mem].map(k=>avaH(k)).join('');$('trN').textContent=`${t.mem.length+1}人`;
  $('trC').innerHTML=`きょう <b>${TD.used}</b> / 23枚`;$('trQrI').innerHTML=qrSvg(tripUrl(t));
  $('trOpen').setAttribute('aria-label',`${t.dest}のTripをひらく`);
  const up=S.trip;$('trNext').hidden=!up;
  if(up)$('trNext').innerHTML=`<span class="tp-h">これから</span><button class="tp-up" id="trUp"><b class="cd">${DCODE[up.dest]||'TRP'}</b><span class="w"><b>${up.dest}</b><small>${md(up.from)} – ${md(up.to)} · ${tripStatus(up)}</small></span><span class="avs">${['me',...up.mem].map(k=>avaH(k,'s24')).join('')}</span>${ICON.chevR}</button>`;
  $('trPast').innerHTML=['cmp','kyo'].map(id=>{const p=TRIPS[id];return `<button class="tp-card" data-rc="${id}" aria-label="${p.dest}のRecapを見る"><img src="${PH[p.cover]}" alt=""><i class="sh" aria-hidden="true"></i>
    <span class="rc-pill">${ICON.play}Recap</span><span class="w"><b>${p.dest}</b><small>${md(p.from)} – ${md(p.to)} · ${p.mem.length+1}人 · ${p.n}枚</small></span></button>`}).join('')}
ENTER.trip=()=>trRender();
$('trPass').addEventListener('click',e=>{if(e.target.closest('#trQr')){hap('tap');openTq(TRIPS.osa);return}hap('tap');TRIP=TRIPS.osa;go('td')});
$('trOpen').addEventListener('keydown',e=>{if(e.key==='Enter'||e.key===' '){e.preventDefault();hap('tap');TRIP=TRIPS.osa;go('td')}});
$('trNext').addEventListener('click',e=>{if(!e.target.closest('#trUp'))return;hap('tap');TRIP=S.trip;go('td')});
$('trPast').addEventListener('click',e=>{const c=e.target.closest('[data-rc]');if(!c)return;hap('tap');openRecap(TRIPS[c.dataset.rc],0)});

/* ---- Tripの中：写真｜トーク ---- */
const TD={day:2,tab:'ph',all:false,used:14,by:['yoko','rena','me','kai','yoko','yoko','rena','me','kai','rena','yoko','me','kai','rena'],at:[],justShot:false,raf:0};   // at：このモックで撮ったコマ（時刻・場所・写真）
/* v147：コマを撮った時刻と場所（最初の14枚は 9:00 から今までに並べる。モックで撮ったコマは、撮った時の時刻と場所） */
function tdAt(t,k){if(TD.at[k])return TD.at[k];const P=PLC[t.dest]||['とちゅう'],span=Math.max(S.t-9*3600-6*60,15*60);
  return {t:9*3600+Math.round(span*(k+1)/15/60)*60,pl:P[(k*5+1)%P.length],ph:'abcdef'[(k*5+t.dest.length)%6]}}
/* v147（3回目）：きょうのフィルム＝現像中のプリントの山。1コマずつは並べない。
   ・現像の進み：撮った時 → あしたの9:00。v145 と同じ「気配」だけ（6×8 の色。形は出ない）。モックの「現像」ボタンで先を見られる
   ・誰が何枚：帯（メンバーと同じ色・同じ順）＋メンバーの「○枚」。のこり：レンズの下の「あと○枚」 */
function tdFrac(k){if(S.devPreview!=null)return clamp(S.devPreview,0,1);const a=tdAt(TRIP,k),total=(86400-a.t)+9*3600;return clamp((S.t-a.t)/total,0,1)}
function tdLat(k){return DV_LMAX*(1-Math.pow(1-tdFrac(k),1.5))}
function tdPaint(cv,t){const P=dvPrep(cv.dataset.ph,cv.width,cv.height,true);if(!P){setTimeout(()=>cv.isConnected&&tdPaint(cv,t),120);return}
  const x=cv.getContext('2d'),id=x.createImageData(cv.width,cv.height);dvPaint(id.data,P,t,LAT);x.putImageData(id,0,0)}
function tdCount(){const c={};TD.by.slice(0,TD.used).forEach(k=>c[k]=(c[k]||0)+1);return c}
function tdMine(){const o=[];for(let k=0;k<TD.used;k++)if(TD.by[k]==='me')o.push(k);return o}
const durH=s=>{s=Math.max(0,s);const h=Math.floor(s/3600),m=Math.floor(s/60)%60;return (h?`${h}<small>時間</small>${p2(m)}`:`${m}`)+'<small>分</small>'};   // 秒は出さない（v145：せかさない）
const tdPg=()=>clamp(((S.t-9*3600+86400)%86400)/86400,0,1);   // きょうの9:00 → あしたの9:00 の、どのあたりか
/* チケットの半券：旅のいま（ひらくまで／出発まで／ぜんぶひらいた） */
function tdStub(t){const nd=tripNowDay(t),until=Math.round((t.from-TODAY)/DAYMS),hd=$('tdHead');hd.classList.remove('nopg');
  if(nd){$('tdStubL').textContent='みんなの写真がひらくまで';$('tdCd').innerHTML=durH(toOpenTrip());$('tdStubR').textContent='あしたの';$('tdAt').textContent='9:00';$('tdPg').style.width=(tdPg()*100).toFixed(2)+'%'}
  else if(until>0){$('tdStubL').textContent='出発まで';$('tdCd').innerHTML=`${until}<small>日</small>`;$('tdStubR').textContent='はじまる日';$('tdAt').textContent=md(t.from);hd.classList.add('nopg')}
  else{$('tdStubL').textContent='旅のフィルム';$('tdCd').innerHTML=`${t.n||tripDays(t)*23}<small>枚</small>`;$('tdStubR').textContent='ぜんぶ';$('tdAt').textContent='ひらいた';$('tdPg').style.width='100%'}}
function pileH(t){const n=Math.min(3,TD.used),mine=tdMine().length;
  const lab=TD.used?`現像中の${TD.used}枚。${mine?`長押しで、あなたの${mine}枚の時刻と場所`:'あなたの写真は、まだない'}`:'まだ撮っていない';
  if(!n)return `<button class="tf-pile empty" id="tfPile" aria-label="${lab}"><span class="pp l0"><i class="dw"></i></span></button>`;
  const th=clamp(Math.ceil(TD.used/5)-1,0,4),day=md(dayInfo(t,TD.day).date);   // 山の厚み：撮るほど、うしろの紙がふえる（0〜4枚ぶん）
  return `<button class="tf-pile th${th}${TD.justShot?' drop':''}" id="tfPile" aria-label="${lab}">`+Array.from({length:n},(_,i)=>{const k=TD.used-n+i,l=n-1-i;   // うしろ（前に撮った）→ 手前（いちばん新しい）
      return `<span class="pp l${l}" data-k="${k}"><i class="dw"><canvas width="140" height="186" data-ph="${tdAt(t,k).ph}"></canvas><i class="chem"></i><i class="grain"></i><i class="gl"></i>${l?'':`<span class="st" aria-hidden="true">${stampOf(day)}</span>`}</i></span>`}).join('')+`</button>`}
function barH(t){const c=tdCount(),left=23-TD.used,order=['me',...t.mem],nm=k=>k==='me'?'あなた':fr(k)[1],who=order.filter(k=>c[k]);
  return `<div class="tf-bar" id="tfBar" role="img" aria-label="${who.map(k=>`${nm(k)}${c[k]}枚`).join('・')}${who.length?'・':''}あと${left}枚">`
    +who.map(k=>`<i data-k="${k}" style="--w:${TCOL[fr(k)[2]]||'#555'};flex-grow:${c[k]}"></i>`).join('')+(left?`<i class="rest" style="flex-grow:${left}"></i>`:'')+`</div>`}
const EMPTYBAR='<div class="tf-bar e" aria-hidden="true"><i class="rest" style="flex-grow:23"></i></div>';
function tdPilePaint(){$$('#tfPile canvas').forEach(cv=>tdPaint(cv,tdLat(+cv.closest('.pp').dataset.k)))}
/* 入った時だけ：いちばん上のプリントが「ここまでの夜」を 1.4秒で早送り ＋ ふわ…（現像中の画面と同じ） */
function tdPileIntro(){const cv=$('tfPile')&&$('tfPile').querySelector('.pp.l0 canvas');if(!cv)return;const goal=tdLat(+cv.closest('.pp').dataset.k),t0=performance.now();
  cancelAnimationFrame(TD.raf);tdPaint(cv,0);
  const step=now=>{const q=rmNow()?1:clamp((now-t0-260)/1400,0,1),e=1-Math.pow(1-q,3);tdPaint(cv,goal*e);if(q<1&&cur==='td'&&cv.isConnected)TD.raf=requestAnimationFrame(step)};TD.raf=requestAnimationFrame(step);
  setTimeout(()=>{if(cur==='td'&&TD.tab==='ph'&&$('tfPile'))hap('devin',{norip:1})},280)}
function tdRender(){const t=TRIP,n=tripDays(t);
  $('tdT').textContent=t.dest;$('tdCode').textContent=DCODE[t.dest]||'TRP';$('tdDest').textContent=t.dest;fitText($('tdDest'),46,28);$('tdRange').textContent=`${md(t.from)} → ${md(t.to)}`;
  $('tdSt').innerHTML=`<i></i>${tripStatus(t)}`;$('tdSt').classList.toggle('live',!!tripNowDay(t));tdStub(t);
  const L={open:'ひらいた',now:'きょう',next:'あした',later:'まだ'};
  $('tdDays').innerHTML=Array.from({length:n},(_,k)=>{const d=k+1,i=dayInfo(t,d);return `<button role="tab" data-d="${d}" class="${i.st}${d===TD.day?' on':''}" aria-selected="${d===TD.day}"><b>${d}日目</b><small><i class="dt" aria-hidden="true"></i>${md(i.date)} · ${L[i.st]}</small></button>`}).join('');
  const i=dayInfo(t,TD.day);let h='';
  if(i.st==='open'){const sh=tripShots(t,TD.day,18),cnt=TD.all?18:12;
    h=`<button class="td-rcb" data-rcday="${TD.day}"><span class="cv" aria-hidden="true">${sh.slice(0,3).map(s=>`<img src="${PH[s.ph]}" style="object-position:${s.pos}" alt="">`).join('')}</span><span class="w"><b>${TD.day}日目のRecap</b><small>みんなの18枚で、自動でつくった</small></span><i class="pl">${ICON.play}</i></button>`
      +`<div class="td-grid">${sh.slice(0,cnt).map((s,k)=>`<button class="g" data-i="${k}" aria-label="${fr(s.by)[1]}の写真 ${s.tm}"><img src="${PH[s.ph]}" style="object-position:${s.pos};transform:scale(${s.z})" alt="">${avaH(s.by,'s20')}<span class="tm">${s.tm}</span></button>`).join('')}</div>`
      +(TD.all?'':`<button class="td-more" id="tdAll">ぜんぶ見る（18枚）</button>`)}
  else if(i.st==='now'){h=`<div class="td-film">${pileH(t)}<div class="tf-info"><small class="tf-cap">${TD.used?'現像中':'まだ撮っていない'}</small><span class="tf-n"><b id="tfCount"${TD.justShot?' class="roll"':''}>${TD.used}</b><small>/ 23枚</small></span>${barH(t)}</div><div class="tf-peek" id="tfPeek" aria-live="polite"></div></div>`}
  else if(i.st==='next'){h=`<div class="td-wait"><b>あしたの9:00から撮れる</b><small>${md(i.date)} · ${TD.day===n?'最終日 · ':''}23枚をみんなで</small>${EMPTYBAR}</div>`}
  else{h=`<div class="td-wait"><b>${md(i.date)}から撮れる</b><small>この日は、23枚をみんなで撮る</small>${EMPTYBAR}</div>`}
  $('tdDay').innerHTML=h;
  /* 撮るのは Lattag のレンズ（ほかの画面の「撮る」と同じ形・同じ触感）。下に「あと○枚」。撮りきったらレンズに鍵 */
  const now=i.st==='now',cnt=now?tdCount():{},left=23-TD.used;
  $('s-td').classList.toggle('shoot',now);
  const lens=$('tdShoot');lens.classList.toggle('off',left<=0);lens.setAttribute('aria-label',left>0?`${t.dest}のフィルムで撮る（あと${left}枚）`:`${t.dest}のフィルムは、きょうは撮りきった`);
  $('tdShootCap').textContent=left>0?`あと${left}枚`:'きょうは撮りきった';
  if(now){tdPilePaint();setupPile()}
  TD.justShot=false;
  $('tdMemN').textContent=`${t.mem.length+1}人`;
  $('tdMem').innerHTML=['me',...t.mem].map(k=>{const n=k==='me'?'あなた':fr(k)[1],c=cnt[k]||0;
      return `<button class="m${now?' tint':''}" data-k="${k}" style="--w:${TCOL[fr(k)[2]]||'#555'}" aria-label="${n}のプロフィール${c?`（きょう${c}枚）`:''}"><span class="av">${avaH(k,'s44')}${c?`<i class="c" aria-hidden="true">${c}枚</i>`:''}</span><span class="nm">${n}</span></button>`}).join('')
    +`<button class="m add" id="tdInvite" aria-label="メンバーを追加"><span class="av"><i class="pl">${ICON.plus}</i></span><span class="nm">追加</span></button>`;
  tdTab(TD.tab,true)}
function tdScrolled(){$('s-td').classList.toggle('scrolled',$('tdScroll').scrollTop>72)}
/* 山を長押し：自分のプリントだけが1枚ずつすべり出る（Opal の長押しのように、だんだん速く・強く）。全部出たら「トッ」。
   出るのは撮った時刻と場所だけ。写真は 9:00 まで出さない。はなすと山にもどる。さっと押した時は、長押しを教えるだけ */
const PEEK={open:false,kb:false,t0:0,to:0};
function peekBuild(){const box=$('tfPeek');if(!box)return 0;const mine=tdMine(),n=mine.length,w=64;
  const avail=box.clientWidth||220,step=n>1?Math.min(72,(avail-w)/(n-1)):0;box.style.setProperty('--step',step+'px');
  box.innerHTML=mine.map((k,i)=>{const a=tdAt(TRIP,k);return `<span class="pk" style="--i:${i}"><i class="dw"><canvas width="112" height="150" data-ph="${a.ph}"></canvas><i class="grain"></i></i><span class="cp"><b class="tm">${hm(a.t)}</b><small>${a.pl||'場所なし'}</small></span></span>`}).join('');
  $$('#tfPeek canvas').forEach((cv,i)=>tdPaint(cv,tdLat(mine[i])));return n}
function peekShow(m){$$('#tfPeek .pk').forEach((p,i)=>p.classList.toggle('on',i<m));const f=$('tdDay').querySelector('.td-film');f&&f.classList.toggle('peeking',m>0)}
function peekClose(){clearTimeout(PEEK.to);PEEK.open=false;PEEK.kb=false;peekShow(0)}
function peekNudge(msg){const p=$('tfPile');if(p){p.classList.remove('nudge');void p.offsetWidth;p.classList.add('nudge')}gtoast(msg)}
function setupPile(){const p=$('tfPile');if(!p||p.classList.contains('empty'))return;
  setupHold(p,{dur:260+150*Math.max(1,tdMine().length),
    can:()=>{if(tdMine().length)return true;peekNudge('まだ、あなたの写真はない');return false},
    onStart:()=>{PEEK.t0=performance.now();clearTimeout(PEEK.to);PEEK.kb=false;peekBuild()},
    onProgress:q=>{const m=tdMine().length;peekShow(Math.min(m,Math.floor(q*(m+.7))))},
    onDone:()=>{peekShow(tdMine().length);PEEK.open=true;hap('peekMine',{norip:1})},
    onCancel:()=>{const quick=performance.now()-PEEK.t0<240;peekClose();if(quick)peekNudge('長押しで、あなたの写真をのぞける')}});
  p.addEventListener('keydown',e=>{if(e.key!=='Enter'&&e.key!==' ')return;e.preventDefault();if(!tdMine().length){hap('warn');peekNudge('まだ、あなたの写真はない');return}
    peekBuild();peekShow(tdMine().length);PEEK.open=true;PEEK.kb=true;hap('peekMine',{norip:1});clearTimeout(PEEK.to);PEEK.to=setTimeout(peekClose,2600)});
  p.addEventListener('contextmenu',e=>e.preventDefault())}
['pointerup','pointercancel'].forEach(ev=>document.addEventListener(ev,()=>{if(PEEK.open&&!PEEK.kb)peekClose()}));
window.__td={set(n,by){TD.used=clamp(n,0,23);if(by)TD.by=by.slice();while(TD.by.length<TD.used)TD.by.push(['yoko','rena','kai','me'][TD.by.length%4]);TD.at=[];if(cur==='td')tdRender()},
  state:()=>({used:TD.used,by:TD.by.slice(0,TD.used)})};
$('tdScroll').addEventListener('scroll',tdScrolled,{passive:true});
function tdTab(k,quiet){TD.tab=k;const talk=k==='talk';
  $$('#tdTabs [data-tab]').forEach(b=>{const on=b.dataset.tab===k;b.classList.toggle('on',on);b.setAttribute('aria-selected',on)});
  $('tdTabs').classList.toggle('r',talk);$('tdPh').hidden=talk;$('tdTalk').hidden=!talk;$('s-td').classList.toggle('talk',talk);
  if(talk){TRIP.seen=true;$('tkBadge').style.display='none';tkRender();if(!quiet)requestAnimationFrame(()=>{const s=$('tdScroll');s.scrollTop=s.scrollHeight})}
  else{const n=TRIP.seen?0:(TRIP.unread||0);$('tkBadge').textContent=n;$('tkBadge').style.display=n?'':'none'}}
ENTER.td=(o={})=>{if(o.keep){if(o.tab)TD.tab=o.tab;const y=$('tdScroll').scrollTop;tdRender();if(TD.tab==='talk')tdTab('talk');else $('tdScroll').scrollTop=y;tdScrolled();return}   // ビューア・Recap・プロフィールから戻った時は、見ていた日のまま
  if(o.trip)TRIP=o.trip;TD.day=tripNowDay(TRIP)||1;TD.all=false;TD.tab=o.tab||'ph';const shot=TD.justShot;peekClose();tdRender();$('tdScroll').scrollTop=0;if(TD.tab==='talk')tdTab('talk');tdScrolled();
  if(!shot&&TD.tab==='ph'&&tripNowDay(TRIP)===TD.day)tdPileIntro()};   // 撮って戻った時は「トン（フィルムに入った）」だけ。ふわ…は重ねない
$('tdTabs').addEventListener('click',e=>{const b=e.target.closest('[data-tab]');if(!b)return;
  if(b.dataset.tab===TD.tab){const sc=$('tdScroll');if(sc.scrollTop>4)sc.scrollTo({top:0,behavior:REDUCE?'auto':'smooth'});const t=$('tdTabs');t.classList.remove('pop');void t.offsetWidth;t.classList.add('pop');return}
  hap('sel');tdTab(b.dataset.tab)});
$('tdDays').addEventListener('click',e=>{const b=e.target.closest('button');if(!b)return;const d=+b.dataset.d;
  if(d===TD.day){b.classList.remove('nudge');void b.offsetWidth;b.classList.add('nudge');return}TD.day=d;TD.all=false;hap('sel');tdRender()});
$('tdDay').addEventListener('click',e=>{
  if(e.target.closest('#tdAll')){hap('tap');TD.all=true;tdRender();return}
  const g=e.target.closest('.td-grid .g');if(g){hap('tap');openTpv(tripShots(TRIP,TD.day,18),+g.dataset.i,`${TD.day}日目`);return}
  const r=e.target.closest('[data-rcday]');if(r){hap('tap');openRecap(TRIP,+r.dataset.rcday);return}});
/* レンズ：押すと「ふにっ」（ほかのレンズと同じ）→ レンズに飛びこむように撮影へ。撮りきった日は鍵 */
$('tdShoot').onclick=()=>{if(23-TD.used<=0){hap('warn');gtoast('きょうの23枚は、撮りきりました。あしたの9:00から、また撮れる');return}
  hap('lensDown');if(rmNow()){S.tripCam=TRIP;go('cam');return}const sc=$('s-td');sc.classList.add('dive');
  setTimeout(()=>{sc.classList.remove('dive');S.tripCam=TRIP;go('cam')},170)};
$('tdBack').onclick=()=>{hap('tap');go('trip')};
$('tdMore').onclick=()=>{$('tmT').textContent=`${TRIP.dest}のTrip`;$('tmS').textContent=`${md(TRIP.from)} – ${md(TRIP.to)} · ${TRIP.mem.length+1}人`;
  const mu=$('tmList').querySelector('[data-tm="mute"] b');mu&&(mu.textContent=TRIP.muted?'このTripの通知をオン':'このTripの通知をオフ');openSheet('tm')};
$('tdQr').onclick=()=>{openTq(TRIP)};
/* v147：メンバーの顔を押すと、その人のプロフィール（自分なら自分の）。もどると、このTripの同じ日にもどる */
$('tdMem').addEventListener('click',e=>{if(e.target.closest('#tdInvite')){openTq(TRIP);return}
  const m=e.target.closest('.m[data-k]');if(!m)return;hap('tap');const k=m.dataset.k;
  if(k==='me')go('pf',{back:'td'});else fpOpen(k)});
$('tmList').addEventListener('click',e=>{const b=e.target.closest('[data-tm]');if(!b)return;const k=b.dataset.tm;
  if(k==='invite'){openTq(TRIP)}
  else if(k==='recap'){closeSheets(true);openRecap(TRIP,1)}
  else if(k==='mute'){TRIP.muted=!TRIP.muted;hap('sel');closeSheets(true);b.querySelector('b').textContent=TRIP.muted?'このTripの通知をオン':'このTripの通知をオフ';gtoast(TRIP.muted?'このTripの通知をオフにしました':'このTripの通知をオンにしました')}
  else{closeSheets(true);confirmBox(`${TRIP.dest}のTripを抜けますか？`,'これまでの写真は、ほかのメンバーに残ります。また招待されれば参加できます。','抜ける',()=>{if(TRIP===S.trip){S.trip=null}else setTrip(false);go('trip');gtoast('Tripを抜けました')})}});

/* ---- トーク ---- */
const REPLY=['いいね！','それな','あした楽しみ','了解！','わかる','天才'];
function tkMsg(m,k,L){if(m.sys)return `<div class="tk-sys">${m.act?`<button data-act="${m.act}">${m.sys}${ICON.chevR}</button>`:`<span>${m.sys}</span>`}</div>`;
  const me=m.by==='me',prev=L&&L[k-1],next=L&&L[k+1],first=!prev||prev.by!==m.by||prev.sys,last=!next||next.by!==m.by||next.sys;   // 同じ人がつづく時は、名前は最初だけ・アイコンは最後だけ
  const av=me?'':last?avaH(m.by,'s28'):'<i class="ava-sp" aria-hidden="true"></i>';let body;
  if(m.ph)body=`<div class="tk-ph"><img src="${PH[m.ph]}" alt=""><i>${m.cap||''}</i></div>`;
  else if(m.stk)body=`<span class="tk-stk">#${m.stk}</span>`;
  else if(m.typing)body=`<p class="tk-typ" aria-label="入力中"><i></i><i></i><i></i></p>`;
  else body=`${m.re?`<span class="tk-re"><img src="${PH[m.re.ph]}" alt="">${fr(m.re.by)[1]}の写真</span>`:''}<p>${m.text.replace(/[<>&]/g,c=>({'<':'&lt;','>':'&gt;','&':'&amp;'})[c])}</p>`;
  return `<div class="tk-b ${me?'r':'l'}${first?'':' cont'}">${av}<div class="bw">${me||!first?'':`<small class="nm">${fr(m.by)[1]}</small>`}${body}</div></div>`}
function tkRender(){const L=TRIP.tk||(TRIP.tk=[]);$('tkList').innerHTML=L.length?L.map((m,k)=>tkMsg(m,k,L)).join(''):`<div class="tk-sys"><span>まだメッセージはありません</span></div>`;
  $('tkIn').placeholder=TK.re?`${fr(TK.re.by)[1]}の写真について`:'メッセージ'}
const TK={re:null,to:0};
function tkSend(o){const L=TRIP.tk||(TRIP.tk=[]);if(TK.re&&o.text){o.re=TK.re;TK.re=null}L.push({by:'me',...o});hap('tap');tkRender();
  const s=$('tdScroll');s.scrollTop=s.scrollHeight;clearTimeout(TK.to);
  const who=TRIP.mem[(L.length)%TRIP.mem.length];if(!who)return;
  TK.to=setTimeout(()=>{if(cur!=='td'||TD.tab!=='talk')return;L.push({by:who,typing:1});tkRender();s.scrollTop=s.scrollHeight;
    TK.to=setTimeout(()=>{const k=L.findIndex(m=>m.typing);if(k>=0)L.splice(k,1);L.push({by:who,text:REPLY[L.length%REPLY.length]});if(cur==='td'&&TD.tab==='talk'){tkRender();s.scrollTop=s.scrollHeight}},1300)},900)}
function tkSubmit(){const v=$('tkIn').value.trim();if(!v){hap('warn');return}$('tkIn').value='';$('tdTalk').classList.remove('typing');
  if(/^[#＃]/.test(v))tkSend({stk:v.replace(/^[#＃]+/,'').slice(0,12)});else tkSend({text:v})}
$('tkSend').onclick=tkSubmit;
$('tkIn').addEventListener('keydown',e=>{if(e.key==='Enter'&&!e.isComposing){e.preventDefault();tkSubmit()}});
$('tkQ').addEventListener('mousedown',e=>e.preventDefault());
$('tkQ').addEventListener('click',e=>{const b=e.target.closest('button');if(!b)return;tkSend({stk:b.textContent.replace('#','')})});
$('tkList').addEventListener('click',e=>{const a=e.target.closest('[data-act]');if(a){hap('tap');TD.day=1;tdTab('ph');tdRender();$('tdScroll').scrollTop=0;return}
  const p=e.target.closest('.tk-ph');if(p){hap('tap');const L=TRIP.tk.filter(m=>m.ph);openTpv(L.map(m=>({ph:m.ph,pos:'50% 50%',z:1,by:m.by,tm:'9:12',pl:'道頓堀',day:2})),0,'トーク')}});

/* ---- 写真ビューア（ストーリーとは別。左右タップでめくる・← →キー） ---- */
const TPV={list:[],i:0,label:''};
function openTpv(list,i,label){TPV.list=list;TPV.i=i;TPV.label=label;go('tpv')}
function tpvShow(){const s=TPV.list[TPV.i],n=TPV.list.length;if(!s)return;
  $('tpvImg').src=PH[s.ph];$('tpvImg').style.objectPosition=s.pos;$('tpvImg').style.transform=`scale(${s.z})`;
  $('tpvImg').alt=`${fr(s.by)[1]}が${s.tm}に撮った写真`;$('tpvT').textContent=`${TPV.label} · ${TPV.i+1} / ${n}`;
  $('tpvStamp').textContent=`'26 11 ${p2(TRIP.from.getDate()+(s.day||1)-1)}`;
  const av=$('tpvAv');av.className='ava s36 '+(s.by==='me'?'me':fr(s.by)[2]);av.innerHTML=s.by==='me'?`<img src="${PH.c}" alt="">`:fr(s.by)[3];
  $('tpvN').textContent=s.by==='me'?'あなた':fr(s.by)[1];$('tpvM').textContent=`${s.tm} · ${s.pl}`;
  $('tpvDots').innerHTML=n<=24?TPV.list.map((_,k)=>`<i class="${k===TPV.i?'on':''}"></i>`).join(''):''}
ENTER.tpv=()=>tpvShow();
function tpvGo(d){const ni=TPV.i+d;if(ni<0||ni>=TPV.list.length){hap('warn');const p=$('tpvPh');p.classList.remove('edge');void p.offsetWidth;p.classList.add('edge');return}
  TPV.i=ni;hap('sel');tpvShow()}
$$('#tpvPh [data-tz]').forEach(b=>b.onclick=()=>tpvGo(+b.dataset.tz));
addEventListener('keydown',e=>{if(cur!=='tpv')return;if(e.key==='ArrowRight')tpvGo(1);else if(e.key==='ArrowLeft')tpvGo(-1);else if(e.key==='Escape'){hap('tap');go('td',{keep:1})}});
$('tpvX').onclick=()=>{hap('tap');go('td',{keep:1})};
$('tpvSave').onclick=e=>{hap('tap');okFlash(e.currentTarget,'');gtoast('写真に保存しました')};
$('tpvTalk').onclick=()=>{const s=TPV.list[TPV.i];TK.re={ph:s.ph,by:s.by};hap('tap');go('td',{keep:1,tab:'talk'});setTimeout(()=>$('tkIn').focus({preventScroll:true}),80)};

/* ---- Recap：みんなの写真を自動でつなぐ（タイトル → 日 → 1枚ずつ → みんなの1日 → おわり）。タップで一時停止 ---- */
const RC={sc:[],i:0,t0:0,el:0,raf:0,paused:false,trip:null,day:0};
function buildRecap(t,day){const n=tripDays(t),days=day?[day]:Array.from({length:Math.min(n,3)},(_,k)=>k+1),sc=[];
  const all=days.flatMap(d=>tripShots(t,d,18));
  sc.push({k:'title',d:2200,all});
  days.forEach(d=>{const sh=tripShots(t,d,18);sc.push({k:'day',d:1300,day:d,date:new Date(+t.from+(d-1)*DAYMS)});
    sh.filter((_,k)=>k%3===0).slice(0,day?6:3).forEach(s=>sc.push({k:'ph',d:1100,s}))});
  sc.push({k:'grid',d:2300,all:all.slice(0,12)});sc.push({k:'end',d:0,all});return sc}
function rcScene(){const c=RC.sc[RC.i],t=RC.trip,st=$('rcStage');if(!c)return;let h='';
  if(c.k==='title')h=`<div class="rs title"><div class="bg">${c.all.slice(0,9).map(s=>`<img src="${PH[s.ph]}" style="object-position:${s.pos}" alt="">`).join('')}</div><div class="tx"><span class="lbl">LATTAG TRIP RECAP</span><b class="cd">${DCODE[t.dest]||'TRP'}</b><b class="ds">${t.dest}</b><small>${md(t.from)} – ${md(t.to)} · ${t.mem.length+1}人</small></div></div>`;
  else if(c.k==='day')h=`<div class="rs day"><b>DAY ${c.day}</b><small>${md(c.date)}</small></div>`;
  else if(c.k==='ph'){const s=c.s;h=`<div class="rs rph" style="--r:${RC.i%2?2.5:-2.5}deg"><div class="fr"><span class="im"><img src="${PH[s.ph]}" style="object-position:${s.pos}" alt=""></span><span class="stamp">${s.tm}</span></div><span class="by glass">${avaH(s.by,'s24')}${s.by==='me'?'あなた':fr(s.by)[1]} · ${s.pl}</span></div>`}
  else if(c.k==='grid')h=`<div class="rs grid"><div class="gw">${c.all.map((s,k)=>`<img src="${PH[s.ph]}" style="object-position:${s.pos};animation-delay:${k*70}ms" alt="">`).join('')}</div><b>みんなの${RC.day?RC.day+'日目':t.dest}</b></div>`;
  else h=`<div class="rs end"><span class="appicon big">${window.APPICON}</span><b>${t.dest}</b><small>${c.all.length}枚 · ${t.mem.length+1}人で撮った</small></div>`;
  st.innerHTML=h;$('s-rc').classList.toggle('ended',c.k==='end');$('s-rc').classList.toggle('lightbg',c.k==='day');$('rcTap').setAttribute('aria-label',c.k==='end'?'もう一度':'一時停止')}
function rcBars(p){$$('#rcBars i b').forEach((b,k)=>b.style.width=(k<RC.i?100:k===RC.i?p*100:0)+'%')}
function rcLoop(t){if(cur!=='rc'||RC.paused)return;const c=RC.sc[RC.i];if(!c||c.k==='end'){rcBars(1);return}
  const p=clamp((RC.el+(t-RC.t0))/c.d,0,1);rcBars(p);
  if(p>=1){RC.i++;RC.el=0;RC.t0=t;rcScene()}RC.raf=requestAnimationFrame(rcLoop)}
function openRecap(t,day){if(!day&&!t.cover&&![...Array(tripDays(t))].some((_,k)=>dayInfo(t,k+1).st==='open')||day&&dayInfo(t,day).st!=='open'){hap('warn');gtoast('Recapは、1日目の写真がひらく朝にできます');return}
  RC.trip=t;RC.day=day;RC.back=cur;go('rc')}
ENTER.rc=()=>{RC.sc=buildRecap(RC.trip,RC.day);RC.i=0;RC.el=0;RC.paused=false;$('s-rc').classList.remove('paused','ended');
  $('rcSub').textContent=`${RC.trip.dest} · ${RC.day?RC.day+'日目':'ぜんぶ'}`;
  $('rcBars').innerHTML=RC.sc.filter(c=>c.k!=='end').map(()=>'<i><b></b></i>').join('');rcScene();cancelAnimationFrame(RC.raf);RC.t0=performance.now();RC.raf=requestAnimationFrame(rcLoop)};
function rcPause(on){RC.paused=on;$('s-rc').classList.toggle('paused',on);$('rcTap').setAttribute('aria-label',on?'再生':'一時停止');
  if(on){cancelAnimationFrame(RC.raf);RC.el+=performance.now()-RC.t0}else{RC.t0=performance.now();RC.raf=requestAnimationFrame(rcLoop)}}
$('rcTap').onclick=()=>{const c=RC.sc[RC.i];if(c&&c.k==='end')return;hap('sel');rcPause(!RC.paused)};
$('rcX').onclick=()=>{cancelAnimationFrame(RC.raf);hap('tap');RC.back==='td'?go('td',{keep:1}):go(RC.back||'trip')};
$('rcAgain').onclick=()=>{hap('tap');ENTER.rc()};
$('rcSave').onclick=e=>{hap('tap');okFlash(e.currentTarget,'保存した');gtoast('Recapを保存しました（9:16・12秒）')};
$('rcStory').onclick=()=>{hap('tap');osShare({title:`${RC.trip.dest}のRecap`,sub:'9:16 · 12秒',kind:'story'})};
addEventListener('keydown',e=>{if(cur==='rc'&&(e.key===' '||e.key==='k')){e.preventDefault();$('rcTap').click()}});
window.__rc={skip:()=>{RC.i=RC.sc.length-1;RC.el=0;rcScene();rcBars(1)},state:()=>({i:RC.i,n:RC.sc.length,paused:RC.paused,k:(RC.sc[RC.i]||{}).k})};   // テスト・画面確認用

/* ---- Tripをつくる（フォームではなく、搭乗券ができていく体験） ---- */
const TC={step:0,dest:'',from:null,to:null,mem:new Set()};
(()=>{const rows=$$('#tcChips .row');DEST_ROWS.forEach((w,i)=>{rows[i].innerHTML=w.map(x=>`<button type="button" data-dest="${x}">${x}</button>`).join('')+w.map(x=>`<button type="button" data-dest="${x}" aria-hidden="true" tabindex="-1">${x}</button>`).join('')})})();
(()=>{let h='';for(let k=0;k<19;k++){const w=[1,2,1,3,1,1,2,1,3,2][k%10];h+=`<i style="width:${w}px;transition-delay:${k*28}ms"></i>`}$('tpBc').innerHTML=h})();
function tcPass(){const c=$('tcPass').querySelector('.code'),ds=$('tcPass').querySelector('.dest');
  c.textContent=TC.dest?(DCODE[TC.dest]||'TRP'):'———';c.classList.toggle('pv',!TC.dest);ds.textContent=TC.dest||'どこへ？';ds.classList.toggle('pv',!TC.dest);
  $('tpFrom').textContent=TC.from?md(TC.from):'--.--';$('tpTo').textContent=TC.from?md(TC.to||TC.from):'--.--';
  const days=TC.from?Math.round(((TC.to||TC.from)-TC.from)/DAYMS)+1:0,mem=[...TC.mem];
  $('tpAvs').innerHTML=avaH('me')+mem.map(k=>avaH(k)).join('');
  $('tpWho').textContent=(mem.length?`あなた＋${mem.length}人`:'あなた')+(days?` · ${days}日間`:'');$('tpSeats').textContent=1+mem.length;
  $$('#tcChips [data-dest]').forEach(b=>b.classList.toggle('on',b.dataset.dest===TC.dest))}
function tcCal(){let h=['日','月','火','水','木','金','土'].map(w=>`<span class="wd">${w}</span>`).join('');
  for(let k=0;k<35;k++){const d=new Date(2026,10,22+k),t=+d;let c=d<TODAY?'past':'';
    if(TC.from){const f=+TC.from,e=+(TC.to||TC.from);if(t===f)c+=' s';if(t===e)c+=' e';if(t>f&&t<e)c+=' in'}
    if(t===+TODAY)c+=' today';h+=`<button class="${c}" data-t="${t}"${d<TODAY?' aria-disabled="true"':''} aria-label="${d.getMonth()+1}月${d.getDate()}日">${d.getDate()===1?`<span class="m">${d.getMonth()+1}月</span>`:''}${d.getDate()}</button>`}
  $('tcCal').innerHTML=h}
function tcMem(){$('tcMem').innerHTML=(S.friends?FRS.map(([k,n,g,a])=>`<button class="row${TC.mem.has(k)?' on':''}" data-k="${k}" aria-pressed="${TC.mem.has(k)}"><span class="ava s36 ${g}">${a}</span><span class="nm">${n}<small>Friend</small></span><i class="ck">${ICON.check}</i></button>`).join(''):`<p class="tc-nofr">いっしょに行く人は、リンクかQRで追加できる。<br>発券したあとからでも追加できる。</p>`)+`<div class="inv2"><button data-inv="qr">${ICON.qr}QRで追加</button><button data-inv="link">${ICON.link}リンクで追加</button></div>`}
function tcValid(){$('tcNext').classList.toggle('dis',![!!TC.dest,!!TC.from,true][TC.step])}
function tcShow(i){TC.step=i;$$('#s-tc .tc-st').forEach(s=>{const k=+s.dataset.st;s.classList.toggle('on',k===i);s.classList.toggle('out',k<i)});
  $$('#tcDots i').forEach((d,k)=>d.classList.toggle('on',k<=i));$('tcX').innerHTML=i?ICON.chevL:ICON.close;$('tcX').setAttribute('aria-label',i?'もどる':'とじる');
  $('tcNext').style.display=i<3?'flex':'none';$('tcHold').style.display=i===3?'flex':'none';$('tcHold').style.setProperty('--p','0%');
  $('s-tc').dataset.st=i;if(i===1)tcCal();if(i===2)tcMem();tcValid();tcPass()}
ENTER.tc=(o={})=>{const s=$('s-tc');s.classList.remove('issued','torn','done','printing','feeding','rm');
  TC.dest=o.dest||'';TC.from=null;TC.to=null;TC.mem=new Set(S.friends?['yoko','rena']:[]);$('tcIn').value=TC.dest;$('tcHint').textContent='はじまりの日をえらぶ';tcShow(0)};
$('tcChips').addEventListener('mousedown',e=>e.preventDefault());
$('tcChips').addEventListener('pointerdown',()=>$('tcChips').classList.add('hold'));
['pointerup','pointercancel','pointerleave'].forEach(ev=>$('tcChips').addEventListener(ev,()=>$('tcChips').classList.remove('hold')));
$('tcChips').addEventListener('click',e=>{const b=e.target.closest('[data-dest]');if(!b)return;TC.dest=b.dataset.dest;$('tcIn').value=TC.dest;hap('sel');tcPass();tcValid()});
$('tcIn').addEventListener('input',()=>{TC.dest=$('tcIn').value.trim().slice(0,12);tcPass();tcValid()});
$('tcIn').addEventListener('keydown',e=>{if(e.key==='Enter'&&!e.isComposing){e.preventDefault();if(TC.dest){$('tcIn').blur();$('tcNext').click()}else hap('warn')}});
$('tcCal').addEventListener('click',e=>{const b=e.target.closest('button');if(!b)return;if(b.classList.contains('past')){hap('warn');return}const d=new Date(+b.dataset.t);
  if(!TC.from||TC.to){TC.from=d;TC.to=null}else if(d<TC.from){TC.from=d}else{TC.to=+d===+TC.from?null:d}
  hap('sel');tcCal();tcPass();tcValid();const days=Math.round(((TC.to||TC.from)-TC.from)/DAYMS)+1;
  $('tcHint').textContent=TC.to?`${days}日間 · 1日23枚をみんなで分けて撮る`:'おわりの日をえらぶ（日帰りなら、そのままつぎへ）'});
$('tcMem').addEventListener('click',e=>{const r=e.target.closest('.row');if(r){const k=r.dataset.k;TC.mem.has(k)?TC.mem.delete(k):TC.mem.add(k);hap('sel');r.classList.toggle('on');r.setAttribute('aria-pressed',TC.mem.has(k));tcPass();return}
  const v=e.target.closest('[data-inv]');if(v){hap('tap');const t={dest:TC.dest||'Trip',from:TC.from||TODAY,to:TC.to||TC.from||TODAY,mem:[...TC.mem]};
    if(v.dataset.inv==='qr')openTq(t);else osShare({title:`「${t.dest}」のTripに招待`,sub:tripUrl(t),kind:'link'})}});
$('tcNext').onclick=()=>{if($('tcNext').classList.contains('dis')){hap('warn');const n=$('tcNext');n.classList.remove('nudge');void n.offsetWidth;n.classList.add('nudge');return}hap('tap');tcShow(TC.step+1)};
$('tcX').onclick=()=>{hap('tap');if(TC.step>0&&!$('s-tc').classList.contains('done'))tcShow(TC.step-1);else go('trip')};
setupHold($('tcHold'),{dur:1500,onProgress:p=>$('tcHold').style.setProperty('--p',(p*100)+'%'),onCancel:()=>$('tcHold').style.setProperty('--p','0%'),onDone:()=>issue()});
const md2=d=>`${p2(d.getMonth()+1)}.${p2(d.getDate())}`;
function fillStub(t,ids){const c=tripCode(t);$(ids.c3).textContent=c.slice(0,3);$(ids.dn).textContent=t.dest;$(ids.dt).textContent=`${md2(t.from)} → ${md2(t.to)}`}
/* v144：発券＝①搭乗券が上へ ②半券が印刷されて出てくる（12段・ジジジ）③ISSUED ④ちぎれる（ビリッ）⑤半券が主役。振動はジジジとビリッの2つだけ */
async function issue(){const s=$('s-tc');const iss='ISSUED '+hm(S.t);$('tpIss').textContent=iss;$('qsIss').textContent=iss;
  const t={id:'new',dest:TC.dest,from:TC.from,to:TC.to||TC.from,mem:[...TC.mem],tk:[{sys:'Tripができました。ここで、みんなと話せます'}]};
  $('tcQr').innerHTML=qrSvg(tripUrl(t));$('tcCode').textContent=tripCode(t);fillStub(t,{c3:'qsC3',dn:'qsDn',dt:'qsDt'});
  $('tcWelP').textContent=`「${TC.dest}」のTripができました`;
  if(matchMedia('(prefers-reduced-motion: reduce)').matches){s.classList.add('rm','printing','feeding','issued','torn');hap('tear');await sleep(350);s.classList.add('done');joinTrip(t);return}
  s.classList.add('printing');await sleep(300);
  s.classList.add('feeding','issued');hap('print',{norip:1});
  await sleep(1150);hap('tear');s.classList.add('torn');
  await sleep(600);s.classList.add('done');joinTrip(t)}
$('tcQrB').onclick=e=>{hap('tap');okFlash(e.currentTarget,'保存した');gtoast('QRを写真に保存しました')};
$('tcLink').onclick=()=>{hap('tap');osShare({title:`「${TC.dest}」のTripに招待`,sub:tripUrl(S.trip),kind:'link'})};
$('tcSee').onclick=()=>{hap('tap');go('td',{trip:S.trip})};


/* ---------- v136：通知（左上のベル） ---------- */
Object.assign(S,{notifOn:false,ntFrom:'home'});
window.__S=S;
const NT={
  req:[{k:'riko',n:'りこ',g:'g-ri',a:'り',sub:'@riko_6982',st:0},{k:'nana',n:'なな',g:'g-na',a:'な',sub:'@nana_0417',st:0}],
  trip:[{k:'kyo',from:'れな',g:'g-re',a:'れ',code:'KYO',dest:'京都',dates:'12.27 – 12.29',st:0}],
  news:[],
  today:[{ic:'hash',t:'きのうの写真が3枚ひらけます',tm:'9:00'},{g:'g-yo',a:'よ',t:'ようこから #エモい',sub:'あなたの写真へのタグ',tm:'8:12',ph:'b'},{g:'g-re',a:'れ',t:'れなと、Friendになりました',tm:'7:40'}],
  week:[{g:'g-ka',a:'か',t:'かいが「大阪」に参加しました',tm:'火'},{ic:'ticket',t:'「沖縄」のTripがおわりました。写真は7日間見られます',tm:'月'}]
};
function ntBadge(){if(S.friends===false)return 0;return NT.req.filter(r=>!r.st).length+NT.trip.filter(r=>!r.st).length}
function ntSync(){const n=ntBadge();$$('.hdbell .badge').forEach(b=>{b.textContent=n;b.style.display=n?'grid':'none'})}
function ntItem(o){
  const lead=o.g?`<span class="ava s44 ${o.g}">${o.a}</span>`:o.ic==='hash'?`<i class="nt-ic app"><span class="appicon">${window.APPICON}</span></i>`:`<i class="nt-ic">${ICON[o.ic]}</i>`;
  const th=o.ph?`<i class="th"><img src="${PH[o.ph]}"></i>`:'';
  return `<div class="nt-row${o.fresh?' new':''}">${lead}<div class="tx"><p>${o.t}</p>${o.sub?`<small>${o.sub}</small>`:''}</div>${th}<span class="tm">${o.tm}</span></div>`}
function ntRender(){
  const L=$('ntList');if(!L)return;
  $('ntPerm').style.display=S.notifOn?'none':'';
  if(S.friends===false){
    L.innerHTML=`<div class="nt-empty"><b>まだ通知はありません</b><small>ここに来るもの</small><ul class="nt-will">
      <li><i>${ICON.personAdd}</i>Friend申請</li><li><i>${ICON.ticket}</i>Tripの招待</li><li><i>${ICON.clock}</i>9:00に写真がひらいたとき</li></ul></div>`;return}
  let h='';
  const reqs=NT.req.filter(r=>!r.st);
  if(reqs.length){h+=`<div class="nt-sec-req"><div class="nt-h">申請</div>`+reqs.map(r=>rqRow(r,'nt-row nt-req')).join('')+`</div>`}
  const trips=NT.trip.filter(r=>!r.st);
  if(trips.length){h+=`<div class="nt-h">Tripの招待</div>`+trips.map(r=>`<div class="nt-trip" data-k="${r.k}"><div class="lb">LATTAG TRIP</div><div class="cr"><span class="cd">${r.code}</span><span class="ds">${r.dest}</span></div><div class="fm"><span class="ava ${r.g}">${r.a}</span>${r.from}から · ${r.dates}</div><div class="bt"><button class="pill lime yes">参加する</button><button class="pill no">見送る</button></div></div>`).join('')}
  h+=`<div class="nt-h">今日</div>`+[...NT.news,...NT.today].map(ntItem).join('');
  h+=`<div class="nt-h">今週</div>`+NT.week.map(ntItem).join('');
  L.innerHTML=h;
}
ENTER.nt=()=>{ntRender();$('ntScroll').scrollTop=0};
$('ntBack').onclick=()=>{hap('tap');go(S.ntFrom&&S.ntFrom!=='nt'?S.ntFrom:'home')};
$('ntList').addEventListener('click',e=>{
  const av=e.target.closest('.nt-row .ava');if(av){const k=G2P(av);if(k){fpOpen(k);return}}   // v146
  const row=e.target.closest('.nt-req'),tr=e.target.closest('.nt-trip');
  if(row){const r=NT.req.find(x=>x.k===row.dataset.k);if(!r)return;
    if(e.target.closest('.ok')){r.st=1;fpBecome(r.k);hap('friend');row.querySelector('.tx').innerHTML=`<p>${r.n}と、Friendになりました</p>`;row.querySelectorAll('.ok,.x').forEach(b=>b.remove());row.classList.add('new');
      NT.news.unshift({g:r.g,a:r.a,t:`${r.n}と、Friendになりました`,tm:'いま',fresh:1});ntSync();setTimeout(ntRender,700)}
    else if(e.target.closest('.x')){r.st=2;hap('tap');row.classList.add('gone');ntSync();setTimeout(ntRender,320)}
    return}
  if(tr){const r=NT.trip.find(x=>x.k===tr.dataset.k);if(!r)return;
    if(e.target.closest('.yes')){r.st=1;hap('post');NT.news.unshift({g:r.g,a:r.a,t:`「${r.dest}」のTripに参加しました`,tm:'いま',fresh:1});
      if(typeof joinTrip==='function')joinTrip({id:'nt-'+r.k,dest:r.dest,from:new Date(2026,11,27),to:new Date(2026,11,29),mem:['rena'],tk:[{sys:`${r.from}のTripに参加しました`}]});tr.classList.add('gone');ntSync();setTimeout(ntRender,320)}
    else if(e.target.closest('.no')){r.st=2;hap('tap');tr.classList.add('gone');ntSync();setTimeout(ntRender,320)}}
});
$('ntOn').onclick=()=>{hap('tap');iaCtx='nt';$('iosAlert').classList.add('on')};
/* iOSの確認（通知）：はじめての設定から出した時は、次の段へ進むだけ（システムの画面なので、こちらの振動はつけない） */
$('iaDeny').onclick=()=>{$('iosAlert').classList.remove('on');if(iaCtx==='ob'){obAfterAlert(false);return}$('ntPermS').textContent='あとから、iPhoneの設定アプリでオンにできます'};
$('iaAllow').onclick=()=>{$('iosAlert').classList.remove('on');if(iaCtx==='ob'){obAfterAlert(true);return}S.notifOn=true;hap('post');$('ntPerm').classList.add('bye');setTimeout(()=>{$('ntPerm').style.display='none';$('ntPerm').classList.remove('bye')},320)};
ntSync();

/* ---------- v138：終わらない#（Friendがいない時のHome） ----------
   z ＝ どれだけ奥にいるか（1 で#が1段ぶん奥）。整数のとき、主役の#がピントの合う大きさで止まる。
   ・入ってきた時：少し手前から奥へ着地（1.1秒）。そのあと8秒ごとに1段だけ奥へ（1.3秒）
   ・横になぞる：240ptで1段。1/5段ごとにコツ（ピントリングの目盛り）。はなすと惰性→いちばん近い段で止まる
   ・長押し：0.12秒動かさなければ飛びこみ開始。1.4秒で招待カード。速さは毎秒2.4段まで（大きな明暗の入れかわりを毎秒3回未満に）
   ・「視差効果を減らす」がオンなら、勝手には動かない */
Object.assign(HP,{charge:{ja:'コツ、コツ、コツ…だんだん速く強く（絞りが閉じながら、#の奥へ飛びこんでいる）',
  sw:'CHHapticEngine transient（1/5段こえるごと。強さ 0.25→0.85・鋭さ 0.4→0.8）。間隔は速さで決まり、最後は0.08秒ほど',t:[],v:[0],a:.3}});
(()=>{
  const hero=$('nfHero'),art=$('nfArt'),lens=$('lens');if(!hero||!art||!lens)return;
  const zr=art.querySelector('.zr'),W=+art.dataset.w,FW=+art.dataset.fw,CY=+art.dataset.cy;
  const S1=FW/1332,DET=5,IDLE=8000,STEP=1300,INTRO=1100,DIVE=1400,DELAY=120,PX=240,VCAP=2.8;
  const RM=matchMedia('(prefers-reduced-motion: reduce)');
  const cap=$('lensHint'),capTxt=cap.textContent,flash=$('tgFlash');
  const st=window.__tag={z:0,mode:'off',vmax:0};
  let raf=0,last=0,anim=null,vel=0,det=0,idleTO=0,ptr=null,pendTO=0,hintTO=0,user=false,dv=null;
  const eio=x=>x<.5?4*x*x*x:1-Math.pow(-2*x+2,3)/2, eout=x=>1-Math.pow(1-x,3);
  const sc=()=>dev.getBoundingClientRect().width/393;
  const setP=p=>lens.style.setProperty('--p',p.toFixed(3));

  /* v139：絞り（羽根7枚の風車形）。p=0 で全開（羽根は絵の外）、p=1 で閉じきる。
     羽根 k は「開口部の辺 k」と「その辺の延長線」と「ひとつ前の辺の延長線」にはさまれた形で、7枚ですき間なく外側をおおう */
  const IR=(()=>{
    const svg=$('tgIris'),N=7,CX=W/2,R0=330,L=1400;
    const cols=['#121215','#0d0d10','#101013','#0b0b0e','#131316','#0e0e11','#0f0f12'];
    svg.innerHTML='<defs><radialGradient id="irSheen" gradientUnits="userSpaceOnUse" cx="70" cy="30" r="440"><stop offset="0" stop-color="#fff" stop-opacity=".09"/><stop offset=".55" stop-color="#fff" stop-opacity=".02"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></radialGradient>'
      +cols.map((c,k)=>`<linearGradient id="irG${k}" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#212125"/><stop offset=".35" stop-color="${c}"/><stop offset="1" stop-color="#060607"/></linearGradient>`).join('')+'</defs>'
      +cols.map((c,k)=>`<polygon class="blade" fill="url(#irG${k})"/>`).join('')
      +cols.map(()=>'<polygon class="sheen" fill="url(#irSheen)"/>').join('')
      +cols.map(()=>'<line class="sd" stroke="#000" stroke-opacity=".55" stroke-width="5"/>').join('')
      +cols.map(()=>'<line class="ed" stroke="#fff" stroke-opacity=".11" stroke-width="1"/>').join('')
      +'<polygon class="ap" fill="none" stroke="#fff" stroke-opacity=".16" stroke-width="1"/>';
    const q=s=>[...svg.querySelectorAll(s)],B=q('.blade'),SH=q('.sheen'),SD=q('.sd'),ED=q('.ed'),AP=svg.querySelector('.ap'),G=cols.map((_,k)=>svg.querySelector('#irG'+k));
    const s=window.__iris={p:0,r:R0,max:0};
    const f=n=>n.toFixed(2),ln=(el,x1,y1,x2,y2)=>{el.setAttribute('x1',f(x1));el.setAttribute('y1',f(y1));el.setAttribute('x2',f(x2));el.setAttribute('y2',f(y2))};
    let raf=0;
    function set(p){
      p=Math.max(0,Math.min(1,p));s.p=p;s.max=Math.max(s.max,p);
      const r=R0*(1-Math.pow(p,1.5));s.r=r;                       // 最初はゆっくり、最後に速く閉じる
      if(p<=0){svg.classList.add('open');return}
      svg.classList.remove('open');
      const th=-Math.PI/2+.66*p,V=[],D=[];                        // 閉じるにつれて38°ねじれる
      for(let k=0;k<N;k++){const a=th+2*Math.PI*k/N;V.push([CX+r*Math.cos(a),CY+r*Math.sin(a)])}
      for(let k=0;k<N;k++){const a=th+2*Math.PI*(k+.5)/N+Math.PI/2;D.push([Math.cos(a),Math.sin(a)])}   // 辺の向き（r=0でも決まる）
      for(let k=0;k<N;k++){
        const v=V[k],w=V[(k+1)%N],dk=D[k],dp=D[(k+N-1)%N];
        const pts=`${f(v[0])},${f(v[1])} ${f(w[0])},${f(w[1])} ${f(w[0]+dk[0]*L)},${f(w[1]+dk[1]*L)} ${f(v[0]+dp[0]*L)},${f(v[1]+dp[1]*L)}`;
        B[k].setAttribute('points',pts);SH[k].setAttribute('points',pts);
        const mx=(v[0]+w[0])/2,my=(v[1]+w[1])/2,nx=-dk[1],ny=dk[0];   // 羽根の内側のふちが少し明るく、外へいくほど暗い
        ln(G[k],mx,my,mx-nx*260,my-ny*260);
        ln(SD[k],w[0]-nx*3,w[1]-ny*3,w[0]+dk[0]*L-nx*3,w[1]+dk[1]*L-ny*3);   // 羽根の重なりの影
        ln(ED[k],w[0],w[1],w[0]+dk[0]*L,w[1]+dk[1]*L);                       // 羽根のふちの細い光
      }
      AP.setAttribute('points',V.map(v=>f(v[0])+','+f(v[1])).join(' '));
    }
    function run(fn,dur,then){cancelAnimationFrame(raf);const t0=performance.now();
      const step=t=>{const k=Math.min(1,(t-t0)/dur);set(fn(k));if(k<1)raf=requestAnimationFrame(step);else{raf=0;then&&then()}};
      raf=requestAnimationFrame(step)}
    const to=(p1,dur,ease)=>{const p0=s.p;run(k=>p0+(p1-p0)*ease(k),dur)};
    const blink=()=>run(k=>.5*Math.sin(Math.PI*k),460,()=>set(0));    // タップ：少しだけ閉じて戻る
    const stop=()=>{cancelAnimationFrame(raf);raf=0};
    set(0);
    return {set,to,blink,stop,s};
  })();

  /* 絵：外側の段を z に合わせて拡大するだけ。z が1ふえると、ちょうど1段おくの#が今の#と同じ大きさになる */
  function draw(){
    const zf=st.z-Math.floor(st.z),s0=S1*5*Math.pow(5,zf);
    zr.setAttribute('transform',`translate(${W/2} ${CY}) scale(${s0.toFixed(5)}) translate(-678 -745)`);
  }
  /* 目盛り（1/5段）をこえた時だけ振動。勝手に動いている間（入場・8秒ごと）は鳴らさない */
  function detent(){
    const d=Math.floor(st.z*DET+1e-6);if(d===det)return;det=d;
    if(st.mode==='dive'){const p=Math.min(1,(performance.now()-dv.t0)/DIVE);ios();
      try{if(canVib()&&navigator.vibrate)navigator.vibrate(Math.round(6+22*(.25+.6*p)))}catch(e){}return}
    if(user)hap('sel');
  }
  function run(){if(!raf){last=0;raf=requestAnimationFrame(loop)}}
  function loop(t){
    raf=0;const dt=last?Math.min(.05,(t-last)/1000):0;last=t;
    if(st.mode==='anim'){const k=Math.min(1,(t-anim.t0)/anim.dur);st.z=anim.fn(k);
      if(k>=1){const a=anim;anim=null;st.z=a.z1;draw();detent();a.then?a.then():rest();return}}
    else if(st.mode==='coast'){st.z+=vel*dt;vel*=Math.pow(.02,dt);
      if(Math.abs(vel)<.35){settle(vel>=0?Math.ceil(st.z-.15):Math.floor(st.z+.15));return}}
    else if(st.mode==='dive'){const p=Math.min(1,(t-dv.t0)/DIVE),v=RM.matches?0:.25+2.15*p;
      st.z+=v*dt;st.vmax=Math.max(st.vmax,v);setP(p);IR.set(p);if(p>=1){draw();detent();finish();return}}
    else return;
    draw();detent();raf=requestAnimationFrame(loop);
  }
  function animate(z1,dur,ease,then,fn){const z0=st.z,t0=performance.now();
    anim={z1,dur,then,t0,fn:fn||(k=>z0+(z1-z0)*ease(k))};st.mode='anim';run()}
  function settle(z1,then){animate(z1,Math.min(700,260+420*Math.abs(z1-st.z)),eout,then)}
  function rest(){st.mode='rest';user=false;clearTimeout(idleTO);if(RM.matches)return;
    idleTO=setTimeout(function next(){if(st.mode!=='rest')return;
      if($$('.sheetwrap.on').length||document.hidden){idleTO=setTimeout(next,IDLE);return}
      animate(Math.round(st.z)+1,STEP,eio)},IDLE)}
  function start(){st.vmax=0;
    if(RM.matches){st.z=0;det=0;draw();rest();return}
    st.z=-.55;det=Math.floor(st.z*DET);draw();animate(0,INTRO,eout)}
  function stop(){st.mode='off';cancelAnimationFrame(raf);raf=0;clearTimeout(idleTO);clearTimeout(pendTO);ptr=null;
    lens.classList.remove('charging');setP(0);IR.stop();IR.set(0);hero.classList.remove('scrub')}
  window.__tagSync=()=>{const vis=dev.classList.contains('no-friends')&&cur==='home'&&(!dev.dataset.nfv||dev.dataset.nfv==='0');
    if(vis&&st.mode==='off')start();else if(!vis&&st.mode!=='off')stop()};

  function hint(){hap('tap');cap.textContent='長押ししてね';cap.classList.add('hint');clearTimeout(hintTO);
    hintTO=setTimeout(()=>{cap.textContent=capTxt;cap.classList.remove('hint')},1600);
    IR.blink();                                   // 絞りが少しだけ閉じて戻る（押せば閉じる、と見せる）
    if(RM.matches){rest();return}
    settle(Math.round(st.z))}
  function openCard(quiet){window.__icOpens=(window.__icOpens||0)+1;const c=$('icCard');icFill();c.classList.add('dev');
    openSheet('ic',quiet);requestAnimationFrame(()=>requestAnimationFrame(()=>c.classList.remove('dev')))}
  /* 閉じきった瞬間に「カシャッ」（振動）→ 0.07秒そのまま → 一瞬で開くのと同時に白く光り、カードが浮かぶ */
  function finish(){lens.classList.remove('charging');setP(0);user=false;IR.set(1);hap('chargeDone');
    setTimeout(()=>{flash.classList.remove('on');void flash.offsetWidth;flash.classList.add('on');IR.to(0,240,eout);openCard(true)},70);
    settle(Math.ceil(st.z-.02))}
  function endDive(cancel){lens.classList.remove('charging');setP(0);if(cancel)hap('chargeCancel');user=false;
    IR.to(0,380,eout);settle(Math.ceil(st.z-.08))}       // 途中ではなすと、羽根がバネのように開く

  hero.addEventListener('pointerdown',e=>{
    if(st.mode==='off'||e.button>0||$('sh-ic').classList.contains('on'))return;
    const b=e.target.closest('button');if(b&&b!==lens)return;   // QR・IDは、それぞれのボタン
    if(e.pointerType==='mouse')e.preventDefault();
    cancelAnimationFrame(raf);raf=0;clearTimeout(idleTO);anim=null;st.mode='touch';IR.stop();IR.s.max=IR.s.p;
    ptr={id:e.pointerId,x0:e.clientX,y0:e.clientY,t0:performance.now(),z0:st.z,kind:'pending',hist:[]};
    pendTO=setTimeout(()=>{if(!ptr||ptr.kind!=='pending')return;ptr.kind='dive';ptr.t0=performance.now();
      st.mode='dive';dv={t0:ptr.t0};st.vmax=0;lens.classList.add('charging');hap('lensDown');logH(HP.charge.ja,HP.charge.sw);run()},DELAY)});
  hero.addEventListener('pointermove',e=>{
    if(!ptr||e.pointerId!==ptr.id)return;
    const s=sc(),dx=(e.clientX-ptr.x0)/s,dy=(e.clientY-ptr.y0)/s;
    if(ptr.kind==='pending'){
      if(Math.abs(dx)>8&&Math.abs(dx)>=Math.abs(dy)){clearTimeout(pendTO);ptr.kind='scrub';ptr.x0=e.clientX;ptr.z0=st.z;
        st.mode='scrub';user=true;hero.classList.add('scrub');try{hero.setPointerCapture(e.pointerId)}catch(_){}}
      else if(Math.abs(dy)>8){clearTimeout(pendTO);ptr=null;settle(Math.round(st.z))}
      return}
    if(ptr.kind==='scrub'){st.z=ptr.z0+dx/PX;draw();detent();
      const now=performance.now();ptr.hist.push([now,st.z]);while(ptr.hist.length>2&&now-ptr.hist[0][0]>90)ptr.hist.shift();return}
    if(ptr.kind==='dive'&&Math.hypot(dx,dy)>36){ptr=null;endDive(true)}
  });
  const release=(e,leaving)=>{
    if(!ptr||e.pointerId!==ptr.id)return;
    const p=ptr;ptr=null;clearTimeout(pendTO);hero.classList.remove('scrub');
    if(p.kind==='pending'){leaving?settle(Math.round(st.z)):hint();return}
    if(p.kind==='scrub'){const h=p.hist,now=performance.now();let v=0;
      if(h.length>=2&&now-h[h.length-1][0]<60){const a=h[0],z=h[h.length-1];v=(z[1]-a[1])/Math.max(.016,(z[0]-a[0])/1000)}
      vel=Math.max(-VCAP,Math.min(VCAP,v));st.mode='coast';run();return}
    if(p.kind==='dive'){const held=performance.now()-p.t0;endDive(!leaving&&held<250?false:true);if(!leaving&&held<250)hint()}
  };
  hero.addEventListener('pointerup',e=>release(e,false));
  hero.addEventListener('pointercancel',e=>release(e,true));
  hero.addEventListener('pointerleave',e=>{if(ptr&&ptr.kind!=='scrub')release(e,true)});
  hero.addEventListener('contextmenu',e=>e.preventDefault());
  lens.addEventListener('click',e=>{if(e.detail===0&&st.mode!=='off'&&!$('sh-ic').classList.contains('on'))openCard(false)});   // キーボード・VoiceOverでは長押しなしで開く
  draw();
})();
/* v148：招待カードは、ひらくたびに自分のプロフィールから写す（写真・名前・@ID・タグ3つ）。プロフィールを変えればカードも変わる */
function icFill(){const c=$('icCard');if(!c)return;const a=$('pfAva').querySelector('img');
  c.querySelector('.ic-ph img').src=a&&a.src?a.src:PH.c;$('icStamp').textContent=$('pfStamp').textContent;
  c.querySelector('.nm').textContent=$('pfName').textContent;c.querySelector('.id').textContent=$('pfId').textContent;
  c.querySelector('.ic-tags').replaceChildren(...[...document.querySelectorAll('#s-pf .pf-tags .tg')].slice(0,3).map(t=>{const x=document.createElement('span');x.className=t.className;x.textContent=t.textContent;return x}))}
$('icChange').onclick=$('icPh').onclick=()=>{hap('tap');$('pfEdit').onclick()};   // 写真を変える = プロフィールの写真を変える（同じシート）
$('icLine').onclick=()=>{hap('tap');closeSheets(true);gtoast('LINEにわたしました')};
$('icStory').onclick=()=>{osShare({title:'ストーリーにのせる',sub:'招待カード · 9:16',kind:'story'})};
$('icCopy').onclick=()=>{hap('tap');gtoast('リンクをコピーしました')};

/* ---------- v136：FRIENDSシートの申請も通知と同じデータで出す ---------- */
function frPending(){return S.friends===false?[]:NT.req.filter(r=>!r.st)}
function frRender(){const box=$('frReq');if(!box)return;const list=frPending();if(typeof flRender==='function')flRender();
  box.innerHTML=list.length?`<div class="fh-sec">リクエスト</div>`+list.map(r=>rqRow(r,'req')).join(''):'';
  const n=$('frReqN');if(n){n.textContent=list.length;n.style.display=list.length?'':'none'}}
$('frReq').addEventListener('click',e=>{const row=e.target.closest('.req');if(!row)return;const r=NT.req.find(x=>x.k===row.dataset.k);if(!r)return;
  if(e.target.closest('.ava,.nm')){fpOpen(r.k,{from:'fr'});return}   // v146：アイコン・名前 → その人のプロフィール
  if(e.target.closest('.ok')){r.st=1;fpBecome(r.k);hap('friend');NT.news.unshift({g:r.g,a:r.a,t:`${r.n}と、Friendになりました`,tm:'いま',fresh:1})}
  else if(e.target.closest('.x')){r.st=2;hap('tap')}else return;
  ntSync();frRender();if(cur==='nt')ntRender()});
$('frSegQ').addEventListener('click',()=>$('frQ').focus({preventScroll:true}));
frRender();
const NT0=JSON.stringify({req:NT.req,trip:NT.trip});
function ntReset(){const o=JSON.parse(NT0);NT.req=o.req;NT.trip=o.trip;NT.news=[];S.notifOn=false;
  $('ntPerm').style.display='';$('ntPermS').innerHTML='9:00に写真がひらいたときと、<br>申請が来たときに知らせます';ntSync();frRender();if(cur==='nt')ntRender()}
$('bReset').addEventListener('click',ntReset);

/* ---------- v137：投稿の中身（ダブルタップのタグ・メニュー） ---------- */
function quickTag(p){const q=p.querySelector('.rx .q');if(!q)return;const ph=p.querySelector('.ph');
  const pop=document.createElement('span');pop.className='pop';pop.textContent=q.textContent;ph.appendChild(pop);setTimeout(()=>pop.remove(),1050);
  if(!q.classList.contains('sel')){p.querySelectorAll('.rx .q').forEach(x=>x.classList.remove('sel'));q.classList.add('sel');p.querySelector('.rx-note').classList.add('on')}
  hap('react')}
let pmPost=null;
$$('.post .more').forEach(b=>b.onclick=e=>{e.stopPropagation();pmPost=b.closest('.post');const nm=pmPost.querySelector('.nm b').textContent,av=pmPost.querySelector('.post-h .ava');
  $('pmAv').className=av.className;$('pmAv').textContent=av.textContent;$('pmN').textContent=`${nm}の投稿`;$('pmS').textContent=pmPost.querySelector('.nm small').textContent;
  $('pmMuteS').textContent=`${nm}の投稿をかくします。${nm}には知らされません`;$('pmMain').hidden=false;$('pmWhy').hidden=true;openSheet('pm')});
function hidePost(msg){if(!pmPost)return;const p=pmPost;const bar=document.createElement('div');bar.className='post-hid';bar.innerHTML=`<span>${msg}</span><button>もどす</button>`;
  p.style.display='none';p.after(bar);bar.querySelector('button').onclick=()=>{hap('tap');bar.remove();p.style.display=''}}
$('pmMain').addEventListener('click',e=>{const b=e.target.closest('[data-pm]');if(!b||!pmPost)return;const nm=pmPost.querySelector('.nm b').textContent;
  if(b.dataset.pm==='mute'){hap('tap');closeSheets(true);hidePost(`${nm}の投稿をかくしました`)}
  else if(b.dataset.pm==='report'){hap('sel');$('pmMain').hidden=true;$('pmWhy').hidden=false}
  else if(b.dataset.pm==='block'){closeSheets(true);cfmAct=null;$('cfmT').textContent=`${nm}をブロックしますか？`;$('cfmP').textContent='Friendから外れて、おたがいの写真が見えなくなります。あとから設定で解除できます。';$('cfmYes').textContent='ブロック';$('cfm').classList.add('on');hap('warn')}});
$('pmWhy').addEventListener('click',e=>{const b=e.target.closest('[data-why]');if(!b)return;hap('tap');closeSheets(true);hidePost('報告した投稿をかくしました');gtoast('報告しました。確認して対応します')});
let cfmAct=null,cfmNoAct=null;
function confirmBox(t,p,yes,act,no){$('cfmT').textContent=t;$('cfmP').textContent=p;$('cfmYes').textContent=yes;cfmAct=act;cfmNoAct=no||null;$('cfm').classList.add('on');hap('warn')}
$('cfmNo').onclick=()=>{hap('tap');$('cfm').classList.remove('on');const n=cfmNoAct;cfmNoAct=null;cfmAct=null;n&&n()};
$('cfmYes').onclick=()=>{cfmNoAct=null;if(cfmAct){const a=cfmAct;cfmAct=null;$('cfm').classList.remove('on');hap('tap');a();return}const nm=pmPost?pmPost.querySelector('.nm b').textContent:'';$('cfm').classList.remove('on');hap('tap');
  if(pmPost){pmPost.style.transition='opacity .3s,transform .3s';pmPost.style.opacity=0;pmPost.style.transform='scale(.97)';setTimeout(()=>{pmPost.style.display='none'},320)}
  gtoast(`${nm}をブロックしました`)};

/* ---------- v137：Profile（設定・日ごとのシート） ---------- */
$('pfGear').onclick=()=>openSheet('st');
$('pfQr').onclick=()=>openMyQr();
$('frQrB').onclick=()=>openMyQr();
$('hpMail').onclick=()=>osShare({title:'お問い合わせ',sub:'help@lattag.app',kind:'link'});
let peK='c';
$('pfEdit').onclick=()=>{$('peName').value=document.querySelector('.pf-head h1').textContent;$('peId').value=ME_ID();peK=($('peImg').dataset.ph||'c');openSheet('pe')};
$('pfAva').onclick=()=>$('pfEdit').onclick();
{const _e=ENTER.pf;ENTER.pf=(...a)=>{_e&&_e(...a);requestAnimationFrame(pfFit)}}
$('peAva').onclick=()=>{const K=['c','d','f','a'];peK=K[(K.indexOf(peK)+1)%K.length];$('peImg').src=PH[peK];hap('sel')};
$('peId').addEventListener('input',()=>{const v=cleanId($('peId').value);if(v!==$('peId').value)$('peId').value=v});
$('peSave').onclick=()=>{const n=$('peName').value.trim(),id=cleanId($('peId').value),prevK=($('pfAva').querySelector('img').dataset.ph||'c');
  if(!n||id.length<3){hap('warn');const f=!n?$('peName'):$('peId');f.closest('.pe-f').classList.remove('bad');void f.offsetWidth;f.closest('.pe-f').classList.add('bad');return}
  document.querySelector('.pf-head h1').textContent=n;document.querySelector('.pf-head small').textContent=`@${id}`;pfFit();$('s-pf').querySelector('.top3 .ttl').textContent='@'+id;
  $$('img[data-ph="c"]').forEach(im=>{if(im.closest('.pf-head,.me-av,#sh-pe'))im.src=PH[peK]});$('pfAva').querySelector('img').dataset.ph=peK;$('pfBig').textContent=n;closeSheets(true);
  if(peK!==prevK){hap('chekiSet');setTimeout(()=>heroDevelop($('pfAva'),peK),320);gtoast('写真がチェキになりました')}else{hap('tap');gtoast('プロフィールを保存しました')}};   // v149：写真を変えた時だけ、膜の下から現像
$('pfScan').onclick=()=>{hap('tap');openJoin()};
/* =========================================================
   v160：プロフィールを画面いっぱいに（自分・友だち・申請した人）
   ========================================================= */
const CV={v:'a',dev:false};
const ME_CV={cover:'a',emo:'🌙'};
const CV_EMOS=['','🌙','🫧','🍋','📷','🎧','🌷'];
/* 友だちのカバーと絵文字（モックの見本）。カバーはアイコンと同じく、Friend でなくても見える */
const CV_COVER={yoko:'f',rena:'d',kai:'c',mio:null,saki:'e',yu:'b',riko:'a',nana:'e'};
const CV_EMO={yoko:'🍰',rena:'🌙',kai:'🚲',mio:'🏀',saki:'🐈',yu:'📷',riko:'💃',nana:'🎬'};
const CV_ST={yoko:[62,14],rena:[38,7],kai:[71,10],mio:[9,0],saki:[44,12]};
const cvRM=()=>matchMedia('(prefers-reduced-motion: reduce)').matches;
function cvSince(t){const m=String(t||'').match(/(\d{4})年(\d+)月/);if(!m)return t?'SINCE '+t:'';return 'SINCE '+['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'][+m[2]-1]+' '+m[1]}
function cvStats(arr){return arr.map(([n,l,u])=>`<span><b>${n}${u?`<i>${u}</i>`:''}</b><small>${l}</small></span>`).join('')}
function cvPhoto(p,key,ini,g){const ph=$(p+'CvPh'),im=$(p+'CvImg');ph.className='cv-ph'+(key?'':' none')+(g?' '+g:'');
  if(key){im.src=PH[key];im.dataset.ph=key}else{im.removeAttribute('src');delete im.dataset.ph}$(p+'CvIni').textContent=key?'':ini}
function cvAvatar(p,key,ini,g){const a=$(p+'CvAvI');a.className='cv-avi'+(g?' '+g:'');a.innerHTML=key?`<img src="${PH[key]}" alt="">`:'';if(!key)a.textContent=ini}
function cvDevelop(p){const cv=$(p+'Cv');if(!cv||cvRM())return;cv.classList.remove('dev');void cv.offsetWidth;cv.classList.add('dev');hap('devin');
  clearTimeout(cv._t);cv._t=setTimeout(()=>{cv.classList.remove('dev');hap('chekiSet')},1750)}
function cvMeAva(){const im=$('pfAva').querySelector('img');return (im&&im.dataset.ph)||'c'}
function cvRenderMe(){const name=document.querySelector('.pf-head h1').textContent.trim(),av=cvMeAva();
  cvPhoto('pf',CV.v==='b'?av:ME_CV.cover,name.slice(0,1),'');cvAvatar('pf',av,name.slice(0,1),'');
  $('pfCvName').textContent=name;$('pfCvEmo').textContent=ME_CV.emo;$('pfCvAt').textContent='@'+ME_ID();$('pfCvSince').textContent='SINCE NOV 2026';
  $('pfCvStamp').textContent=$('pfStamp').textContent;$('pfCvChgT').textContent=CV.v==='b'?'アイコン':'カバー';
  $('pfCvStats').innerHTML=cvStats([[$('pfShots').textContent,'SHOTS'],[$('pfKept').textContent,'KEPT'],[412,'WAITED','h']]);
  $('pfCvTags').innerHTML=$$('.pf-head .pf-tags .tg').map(t=>`<span class="tg">${t.textContent}</span>`).join('');
  fitText($('pfCvName').parentNode,CV.v==='b'?62:44,CV.v==='b'?36:24)}
function cvRenderFp(){const k=FP.k,p=PEOPLE[k];if(!p)return;const mode=fpMode(p),cover=CV.v==='b'?p.ava:(CV_COVER[k]===undefined?p.ava:CV_COVER[k]);
  cvPhoto('fp',cover,p.a,p.g);cvAvatar('fp',p.ava,p.a,p.g);
  $('fpCvName').textContent=p.n;$('fpCvEmo').textContent=CV_EMO[k]||'';$('fpCvAt').textContent='@'+p.id;$('fpCvSince').textContent=cvSince(p.since||p.join);
  $('fpCvStamp').textContent=p.ava?stampOf(p.avaD||'11.01'):'';
  const st=CV_ST[k]||[0,0];$('fpCvStats').innerHTML=mode==='friend'?cvStats([[st[0],'SHOTS'],[st[1],'KEPT'],[fpTrips(k).length,'TRIPS']]):'';
  $('fpCvTags').innerHTML=p.tags.map(([t])=>`<span class="tg">${t}</span>`).join('');
  const h=$('fpHero').className,av=$('fpCvAv');av.classList.toggle('new',/\bnew\b/.test(h));av.classList.toggle('pend',/\bpend\b/.test(h));
  av.setAttribute('aria-label',$('fpRing').getAttribute('aria-label')||p.n);
  fitText($('fpCvName').parentNode,CV.v==='b'?62:44,CV.v==='b'?36:24);$('s-fp').classList.remove('cv-past')}
{const _r=fpRender;fpRender=function(...a){const r=_r.apply(this,a);cvRenderFp();if(CV.v==='c')cvDevelop('fp');return r}}
{const _e=ENTER.pf;ENTER.pf=(...a)=>{_e&&_e(...a);cvRenderMe();$('s-pf').classList.remove('cv-past');if(CV.v==='c')cvDevelop('pf')}}
function cvScroll(scr,sc){const y=sc.scrollTop,cv=scr.querySelector('.cv');if(!cv)return;scr.classList.toggle('cv-past',y>cv.offsetHeight-150);
  if(cvRM())return;const ph=cv.querySelector('.cv-ph');ph.style.transform=y<0?`scale(${(1-y/380).toFixed(3)})`:`translateY(${(y*.42).toFixed(1)}px)`}
$('s-pf').querySelector('.pfs').addEventListener('scroll',e=>cvScroll($('s-pf'),e.target),{passive:true});
$('fpScroll').addEventListener('scroll',e=>cvScroll($('s-fp'),e.target),{passive:true});
$('fpCvAv').onclick=()=>{const r=$('fpRing');if(!r.disabled)r.click()};
/* 編集：カバー（のせた写真から）と、名前のとなりの絵文字。保存で反映。カバーが変わったら現像 */
let peCv='a',peEmo='🌙';
function peCvDraw(){$('peCvs').innerHTML=['a','b','c','d','e','f'].map(k=>`<button role="radio" data-k="${k}" aria-checked="${k===peCv}" aria-label="カバーにする写真"><img src="${PH[k]}" alt=""></button>`).join('');
  $('peEmos').innerHTML=CV_EMOS.map(e=>`<button role="radio" class="${e?'':'n'}" data-e="${e}" aria-checked="${e===peEmo}" aria-label="${e||'なし'}">${e||'なし'}</button>`).join('')}
$('peCvs').addEventListener('click',e=>{const b=e.target.closest('[data-k]');if(!b)return;peCv=b.dataset.k;hap('sel');peCvDraw()});
$('peEmos').addEventListener('click',e=>{const b=e.target.closest('[data-e]');if(!b)return;peEmo=b.dataset.e;hap('sel');peCvDraw()});
{const _o=$('pfEdit').onclick;$('pfEdit').onclick=(...a)=>{peCv=ME_CV.cover;peEmo=ME_CV.emo;peCvDraw();return _o(...a)}}
{const _s=$('peSave').onclick;$('peSave').onclick=(...a)=>{const ch=peCv!==ME_CV.cover;ME_CV.cover=peCv;ME_CV.emo=peEmo;const r=_s(...a);cvRenderMe();
  if(ch&&CV.v!=='b'){$('s-pf').querySelector('.pfs').scrollTop=0;setTimeout(()=>cvDevelop('pf'),300)}return r}}
$('pfCvChg').onclick=()=>{hap('tap');$('pfEdit').onclick()};
$('pfCvAv').onclick=()=>{hap('tap');$('pfEdit').onclick()};
function cvSet(v){CV.v=v;$('s-pf').dataset.cv=v;$('s-fp').dataset.cv=v;$$('.dock [data-cv]').forEach(x=>x.classList.toggle('on',x.dataset.cv===v))}
$$('.dock [data-cv]').forEach(b=>b.addEventListener('click',()=>{cvSet(b.dataset.cv);hap('sel');
  if(cur==='fp'){cvRenderFp();$('fpScroll').scrollTop=0;if(CV.v==='c')cvDevelop('fp')}
  else if(cur==='pf'){cvRenderMe();$('s-pf').querySelector('.pfs').scrollTop=0;if(CV.v==='c')cvDevelop('pf')}else go('pf')}));
$$('.dock [data-cvgo]').forEach(b=>b.addEventListener('click',()=>{const k=b.dataset.cvgo;hap('tap');if(k==='pf'){go('pf')}else fpOpen(k)}));
cvSet('a');cvRenderMe();

/* ---- v161：アイコンの丸 ---- */
const RING={v:'type'};
(function(){const n=18,pts=[];for(let i=0;i<144;i++){const t=i/144*Math.PI*2,r=.93+.07*Math.cos(n*t);pts.push(`${(50+50*r*Math.cos(t)).toFixed(2)}% ${(50+50*r*Math.sin(t)).toFixed(2)}%`)}
  document.documentElement.style.setProperty('--scal',`polygon(${pts.join(',')})`)})();
function cvRingText(p,txt){const t=$(p+'RingT');if(!t)return;const k=Math.max(1,Math.floor(56/txt.length));const s=txt.repeat(k);
  t.innerHTML=s.split('•').map(x=>x.replace(/&/g,'&amp;').replace(/</g,'&lt;')).join('<tspan class="d">•</tspan>')}
function cvGlow(p,key,g){const e=$(p+'CvGlow');if(!e)return;e.className='cv-glow'+(g?' '+g:'');e.innerHTML=key?`<img src="${PH[key]}" alt="">`:''}
{const _m=cvRenderMe;cvRenderMe=function(...a){const r=_m.apply(this,a);cvGlow('pf',cvMeAva(),'');cvRingText('pf',`@${ME_ID().toUpperCase()} • LATTAG • 9:00 • `);return r}}
{const _f=cvRenderFp;cvRenderFp=function(...a){const r=_f.apply(this,a);const k=FP.k,p=PEOPLE[k];if(p){cvGlow('fp',p.ava,p.g);
  const y=(String(p.since||p.join||'').match(/\d{4}/)||['2026'])[0];cvRingText('fp',`@${p.id.toUpperCase()} • SINCE ${y} • `)}return r}}
function ringSet(v){RING.v=v;$('s-pf').dataset.ring=v;$('s-fp').dataset.ring=v;$$('.dock [data-ring]').forEach(x=>x.classList.toggle('on',x.dataset.ring===v))}
$$('.dock [data-ring]').forEach(b=>b.addEventListener('click',()=>{ringSet(b.dataset.ring);hap('sel');if(CV.v!=='a')cvSet('a');
  if(cur==='fp'){cvRenderFp();$('fpScroll').scrollTop=0}else if(cur==='pf'){cvRenderMe();$('s-pf').querySelector('.pfs').scrollTop=0}else go('pf')}));
ringSet('type');cvRenderMe();

/* ---- v162：Home の見出しの文字 ---- */
$$('.dock [data-nt]').forEach(b=>b.addEventListener('click',()=>{HNT.v=b.dataset.nt;$('ncVf').dataset.nt=HNT.v;$$('.dock [data-nt]').forEach(x=>x.classList.toggle('on',x===b));hap('sel');
  PL.v='c';$$('.dock [data-pile]').forEach(x=>x.classList.toggle('on',x.dataset.pile==='c'));NC.sent=[];NC.from=false;nfvSet('c');setFriends(false);go('home');plBuild()}));
   // v149：SCAN＝QR の読み取り（v148 の画面）
$('stHap').addEventListener('change',e=>{S.hapOff=!e.target.checked;if(!S.hapOff)hap('sel');else logH('振動をオフにしました','')});
$$('#sh-st [data-st]').forEach(b=>b.onclick=()=>{const k=b.dataset.st;hap('tap');
  if(k==='nt'){closeSheets(true);go('nt')}else if(k==='loc'){openSheet('loc',true)}else if(k==='block'){gtoast('ブロックした人はいません')}else{openSheet('hp',true)}});
$('calPrev').onclick=()=>{hap('warn');gtoast('Lattagをはじめたのは11月です')};
$('calNext').onclick=()=>{hap('warn');gtoast('12月はまだ来ていません')};
const KEPT={},DELD={};let dayPick=null,dayD=0;   // DELD：日ごとに消した写真（v143）
function openDay(d){dayD=d;
  const wd=['日','月','火','水','木','金','土'][new Date(2026,10,dayD).getDay()];const keys=['a','b','c','d','e','f'];
  const ph=[keys[(dayD*5)%6],keys[(dayD*5+2)%6],keys[(dayD*5+4)%6]],tm=['9:48','15:20','21:06'];
  $('dayT').textContent=`11月${dayD}日（${wd}）`;$('dayS').textContent=KEPT[dayD]!=null?'1年のこす1枚をえらんだ日':`あと${Math.max(0,dayD-19)}日で消えます`;
  $('dayDel').hidden=true;const gone=DELD[dayD]||new Set();
  $('dayRow').innerHTML=ph.map((k,i)=>gone.has(i)?'':`<button class="dc${KEPT[dayD]===i?' on':''}" data-i="${i}" aria-label="${tm[i]}の写真"><img src="${PH[k]}" alt=""><span class="tm">${tm[i]}</span><span class="dst">'26 11 ${String(dayD).padStart(2,'0')}</span><i class="ck">${ICON.check}</i></button>`).join('');
  if(dayD<20){const k=KEPT[dayD]!=null?KEPT[dayD]:dayD%3;$('dayRow').innerHTML=`<div class="dc on solo"><img src="${PH[ph[k]]}" alt=""><span class="tm">${tm[k]}</span><span class="dst">'26 11 ${String(dayD).padStart(2,'0')}</span></div>`;
    $('dayS').textContent='1年のこす1枚だけが、のこっています';$('dayNote').textContent='ほかの写真は、7日たったので消えました';$('dayKeep').disabled=true;$('dayKeep').textContent='えらべるのは、7日以内の日だけ';dayPick=null;openSheet('day');return}
  dayPick=KEPT[dayD]!=null?KEPT[dayD]:null;$('dayKeep').disabled=dayPick==null;$('dayKeep').textContent=KEPT[dayD]!=null?'この1枚に決めています':'この1枚を1年のこす';
  $('dayNote').textContent=KEPT[dayD]!=null?'ちがう1枚にかえることもできます':'1年のこす1枚を、えらんでください';openSheet('day')}
$('cal').addEventListener('click',e=>{const c=e.target.closest('.d.p');if(c)openDay(+c.querySelector('span').textContent)});
/* v148：Memories（この14日）。写真のある日 → カレンダーと同じシート／きょう → 現像中の画面／［ぜんぶ見る］→ 月のシート */
$('pfMem').addEventListener('click',e=>{const c=e.target.closest('.d');if(!c)return;
  if(c.classList.contains('today')){hap('tap');$('bDev').click();return}
  if(c.classList.contains('p'))openDay(+c.dataset.d)});
$('pfMemAll').onclick=()=>openSheet('mem');
$('dayRow').addEventListener('click',e=>{const c=e.target.closest('.dc');if(!c||c.classList.contains('solo'))return;dayPick=+c.dataset.i;$$('#dayRow .dc').forEach(x=>x.classList.toggle('on',x===c));hap('sel');$('dayDel').hidden=false;
  $('dayKeep').disabled=false;$('dayKeep').textContent=KEPT[dayD]===dayPick?'この1枚に決めています':'この1枚を1年のこす'});
$('dayDel').onclick=()=>{if(dayPick==null)return;const i=dayPick,d=dayD;
  confirmBox('この写真を消しますか？','この日の写真から消えます。もとにもどせません。','消す',()=>{(DELD[d]=DELD[d]||new Set()).add(i);if(KEPT[d]===i)delete KEPT[d];
    const c=$('dayRow').querySelector(`.dc[data-i="${i}"]`);c&&c.remove();dayPick=null;$('dayDel').hidden=true;$('dayKeep').disabled=true;$('dayKeep').textContent='この1枚を1年のこす';
    if(!$('dayRow').querySelector('.dc')){$('dayNote').textContent='この日の写真は、ぜんぶ消しました'}gtoast('写真を消しました')})};
$('dayKeep').onclick=()=>{if(dayPick==null)return;KEPT[dayD]=dayPick;$('pfKept').textContent=9+Object.keys(KEPT).length;hap('keep');closeSheets(true);
  const cell=[...$$('#cal .d.p')].find(c=>+c.querySelector('span').textContent===dayD);cell&&cell.classList.add('kept');const m=$('pfMem').querySelector(`.d[data-d="${dayD}"]`);m&&m.classList.add('kept');gtoast(`11月${dayD}日の1枚を、1年のこします`)};
/* ---------- v144：連絡先から追加（BeRealのように）。モックは完成形。実機は「電話番号の照らしあわせ」を決めるまで、招待だけ ---------- */
const CT={from:null,allowed:false,req:new Set(),
  on:[{k:'ri',n:'りこ',id:'riko_6982',g:'g-ri',c:'連絡先：りこ'},{k:'mi',n:'みお',id:'mio_0303',g:'g-mi',c:'連絡先：みお（部活）'},{k:'sa',n:'さき',id:'saki_6611',g:'g-sa',c:'連絡先：さき'}],
  inv:[{n:'あやか',g:'g-ka'},{n:'ゆうな',g:'g-yu'},{n:'はると',g:'g-re'},{n:'りな',g:'g-mi'},{n:'こはる',g:'g-sa'}]};
function ctState(v){$('sh-ct').querySelector('.ctsheet').dataset.ct=v}
function openContacts(from){CT.from=from;if(CT.allowed){ctRender();ctState('res')}else ctState('intro');openSheet('ct')}
function ctRender(){const L=$('ctList');
  L.innerHTML=`<div class="ct-sec"><span>Lattagにいる</span><span>${CT.on.length}人</span></div>`
   +CT.on.map(p=>{const r=CT.req.has(p.k);return `<div class="ct-row ct-on" data-k="${p.k}"><span class="ava ${p.g}">${p.n[0]}</span><span class="t"><b>${p.n}</b><small>@${p.id} · ${p.c}</small></span><button class="pill ${r?'ghost':'lime'}" aria-pressed="${r}">${r?'申請ずみ':'追加'}</button></div>`}).join('')
   +`<div class="ct-sec"><span>招待する</span><span>${CT.inv.length}人</span></div>`
   +CT.inv.map(p=>`<div class="ct-row ct-inv" data-n="${p.n}"><span class="ava">${p.n[0]}</span><span class="t"><b>${p.n}</b><small>まだLattagにいない</small></span><button class="pill ghost">招待</button></div>`).join('')}
$('nfContacts').onclick=()=>{hap('tap');openContacts('home')};
$('frContacts').onclick=()=>{hap('tap');openContacts('fr')};
$('ctOpen').onclick=()=>{hap('tap');$('ctAlert').classList.add('on')};
function ctBack(){if(CT.from==='fr')openSheet('fr',true)}   /* Friendのシートから来たら、そこへもどる */
$('ctLater').onclick=()=>{closeSheets();ctBack()};
$$('#ctAlert [data-ca]').forEach(b=>b.onclick=()=>{$('ctAlert').classList.remove('on');if(b.dataset.ca==='no'){ctState('no');return}
  CT.allowed=true;ctRender();ctState('res')});
$('ctList').addEventListener('click',e=>{const b=e.target.closest('.pill');if(!b)return;const row=b.closest('.ct-row');
  if(row.classList.contains('ct-on')){const k=row.dataset.k;
    if(CT.req.has(k)){CT.req.delete(k);b.textContent='追加';b.classList.replace('ghost','lime');b.setAttribute('aria-pressed','false');hap('sel')}
    else{CT.req.add(k);b.textContent='申請ずみ';b.classList.replace('lime','ghost');b.setAttribute('aria-pressed','true');hap('req')}
    return}
  hap('tap');osShare({title:`${row.dataset.n}をLattagに招待`,sub:'Lattagで、Friendになろう。lattag.app/u/'+ME_ID(),kind:'link'})});
$('ctDone').onclick=()=>{hap('tap');closeSheets(true);if(CT.from==='ob')obFromContacts();else{if(CT.req.size)gtoast(`${CT.req.size}人に申請しました`);ctBack()}};
$('ctId').onclick=()=>{hap('tap');closeSheets(true);if(CT.from==='ob')return;go('fr');setTimeout(()=>{const q=$('frQ');q&&q.focus()},400)};
$('ctQr').onclick=()=>{hap('tap');openMyQr()};
$('ctSet').onclick=()=>{hap('tap');gtoast('iPhoneの設定がひらきます')};
/* =========================================================
   v146：Friend のプロフィール・ピン
   ・入口：投稿のアイコン・名前／ストーリーの上／Friends の一覧・リクエスト・知りあいかも・通知／自分の Profile の「Friends」
   ・ピンの舞台：3枚のプリント。まん中が前、左右は小さく後ろ（ななめにしない）。開くと1枚ずつ出てきて、v145 の現像エンジンで濃くなる
   ・まん中を押すと、その場所から大きく開く。開いた先で横になぞると次のピン。とじると舞台がついてくる
   ・数は出さない：フォロー・フォロワー・Friend の数・ピンの数
   ========================================================= */
const FP={k:null,back:null,anim:false};
const SEEN=new Set(),pinKey=(k,it)=>`${k}|${it.ph}|${it.d}`;   // 見たピン。現像は「はじめて見る」合図なので、新しいピンだけ濃くなる
const fpMode=p=>p&&p.rel==='friend'?'friend':'stranger';
const PCW=170,PCH=227;                                            // プリントの写真（canvas は 1x：現像が終わったら <img> にもどす）
const stampOf=d=>`'26 ${d.replace('.',' ')}`;
const tgText=it=>(it.tg||[]).map(t=>'#'+t).join(' ');
function capHTML(it){if(!it)return '';if(it.add)return '<span>のせた写真から、えらべます</span>';return `<span class="d">${it.d}</span><span class="t">${tgText(it)}</span>`}

/* ---- v148：ピンは BeReal のように「3枚の列」。items=[{ph,d,w,tg}|{add:1}]。押すと大きく見る／「＋」はえらぶ。
   o.anim＝全部を1枚ずつ／o.fresh＝その1枚だけ（はじめて見るピンは、膜の下から濃くなる：v146 と同じ） ---- */
function stageMake(el,items,o={}){cancelAnimationFrame(el._raf);const anim=!rmNow()&&(o.anim||o.fresh!=null);
  el._st={items,c:o.c||0,o};let first=true;
  el.innerHTML=items.map((it,i)=>{const on=anim&&(o.anim||o.fresh===i),dl=o.fresh===i?(o.delay||0):i*90,dv=on&&!it.add&&!(o.seen&&o.seen(it));
    if(it.add){const f=first;first=false;return `<button class="pc add${f?' first':''}" data-i="${i}" aria-label="ピンを足す"><span class="pw"><span class="pl">${ICON.plus}</span></span></button>`}
    return `<button class="pc${on?' in':''}${on&&!dv?' seen':''}" data-i="${i}" aria-label="${it.d}の写真を大きく見る"${on?` style="animation-delay:${dl}ms;--d:${dl}ms"`:''}><span class="pw"><img src="${PH[it.ph]}" alt="">${dv?`<canvas width="${PCW}" height="${PCH}" data-ph="${it.ph}" aria-hidden="true"></canvas>`:''}<i class="veil" aria-hidden="true"></i><span class="stamp">${stampOf(it.d)}</span></span></button>`}).join('');
  if(o.cap)o.cap.innerHTML='';
  if(anim)pcDevelop(el)}
function stageSet(el,c){const st=el._st;if(!st)return;const n=st.items.filter(x=>!x.add).length;st.c=n?clamp(c,0,n-1):0}
function stageBind(el){
  el.addEventListener('click',e=>{const b=e.target.closest('.pc');if(!b||!el._st)return;const i=+b.dataset.i,st=el._st,it=st.items[i];
    if(it.add){st.o.onAdd&&st.o.onAdd();return}
    st.c=i;st.o.onOpen&&st.o.onOpen(i,b)})}
/* 現像：v145 と同じ式（暗い所 → 色 → 明るい所）。1枚 1.3秒。うす灰緑の膜は 0.5秒でうすくなる */
function pcDevelop(el){const L=[...el.querySelectorAll('.pc.in canvas')].map(cv=>{const P=dvPrep(cv.dataset.ph,cv.width,cv.height,false);if(!P){cv.remove();return null}
    const x=cv.getContext('2d'),id=x.createImageData(cv.width,cv.height);dvPaint(id.data,P,0);x.putImageData(id,0,0);
    return{cv,x,id,P,d:parseFloat(cv.closest('.pc').style.animationDelay)||0}}).filter(Boolean);
  if(!L.length)return;const t0=performance.now(),DUR=1300;
  const loop=now=>{let live=0;for(const o of L){if(o.done)continue;const t=clamp((now-t0-o.d-200)/DUR,0,1);
      if(t>0){dvPaint(o.id.data,o.P,t);o.x.putImageData(o.id,0,0)}
      if(t>=1){o.done=1;o.cv.classList.add('gone');setTimeout(()=>o.cv.remove(),280)}else live++}
    if(live)el._raf=requestAnimationFrame(loop)};
  el._raf=requestAnimationFrame(loop)}

/* ---- v147：プロフィールのチェキ。はじめて見る写真だけ、膜の下から濃くなる（ピンと同じ考え方） ---- */
const SEEN_AVA=new Set();
function heroDevelop(btn,ph){cancelAnimationFrame(btn._raf);btn.querySelectorAll('canvas').forEach(c=>c.remove());const veil=btn.querySelector('.veil');
  veil.classList.remove('in');if(!ph||rmNow())return;
  const cv=document.createElement('canvas');cv.width=256;cv.height=341;cv.setAttribute('aria-hidden','true');btn.insertBefore(cv,veil);
  const P=dvPrep(ph,cv.width,cv.height,false);if(!P){cv.remove();return}
  void veil.offsetWidth;veil.classList.add('in');
  const x=cv.getContext('2d'),id=x.createImageData(cv.width,cv.height);dvPaint(id.data,P,0);x.putImageData(id,0,0);
  const t0=performance.now(),DUR=1500;
  const loop=now=>{const t=clamp((now-t0-150)/DUR,0,1);if(t>0){dvPaint(id.data,P,t);x.putImageData(id,0,0)}
    if(t<1)btn._raf=requestAnimationFrame(loop);else{cv.classList.add('gone');setTimeout(()=>cv.remove(),280)}};
  btn._raf=requestAnimationFrame(loop)}

/* ---- Friend のプロフィール ---- */
function fpOpen(k,o={}){if(!PEOPLE[k])return;if(cur==='story')cancelAnimationFrame(sv.raf);
  if(cur!=='fp')FP.back={scr:cur,seg:o.from==='fr'?($('frSheet').dataset.seg||'req'):null};
  FP.k=k;FP.anim=true;go('fp')}
function fpGoBack(){const b=FP.back||{scr:'home'};FP.back=null;const to=b.scr&&SCR[b.scr]&&b.scr!=='fp'?b.scr:'home';go(to,to==='td'?{keep:true}:{});if(b.seg){S.frSegNext=b.seg;openSheet('fr',true)}}
ENTER.fp=()=>fpRender();
function fpTrips(k){return Object.values(TRIPS).filter(t=>t.mem&&t.mem.includes(k)).sort((a,b)=>b.from-a.from)}
function fpRender(){const k=FP.k,p=PEOPLE[k];if(!p)return;const mode=fpMode(p),scr=$('s-fp');scr.dataset.mode=mode;scr.dataset.rel=p.rel;
  const av=$('fpAva');av.className='ava '+p.g;av.textContent=p.a;avaFill(av);
  $('fpName').textContent=p.n;fitText($('fpName'),30,20);$('fpId').textContent='@'+p.id;$('fpTtl').textContent='@'+p.id;
  $('fpStamp').textContent=p.ava?stampOf(p.avaD||'11.01'):'';
  const ak=`${k}|${p.ava}`,dv=FP.anim&&p.ava&&!SEEN_AVA.has(ak);if(p.ava)SEEN_AVA.add(ak);heroDevelop($('fpRing'),dv?p.ava:null);
  $('fpTags').innerHTML=p.tags.map(([t,c])=>`<span class="tg ${c}">${t}</span>`).join('');
  $('fpRel').innerHTML=mode==='friend'?`<span class="fb">${ICON.people}Friend</span><span>${p.since}から</span>`:`<span>${p.sub||''}</span>`;
  /* アイコンのまわり：きのうのせた人は黄緑の輪（押すとストーリー）。まだの人は点線 */
  const ring=$('fpRing'),has=mode==='friend'&&FR[k]&&!(S.time==='night'&&S.t<9*3600),st=has?(posted(k)?'new':'pend'):'';
  $('fpHero').className='hcard'+(st?' '+st:'');ring.disabled=!st;ring.setAttribute('aria-label',st?`${p.n}のきのうの写真を見る`:`${p.n}の写真`);
  $('fpAct').hidden=mode==='friend';fpReqBtn();
  const pins=mode==='friend'?p.pins:[];
  stageMake($('fpStage'),pins,{anim:FP.anim,seen:it=>SEEN.has(pinKey(k,it)),cap:$('fpCap'),onOpen:(i,b)=>pvOpen($('fpStage'),i,b,false)});FP.anim=false;
  pins.forEach(it=>SEEN.add(pinKey(k,it)));
  $('fpStage').hidden=$('fpCap').hidden=!pins.length;$('fpEmpty').hidden=!(mode==='friend'&&!pins.length);$('fpLock').hidden=mode==='friend';
  const tr=mode==='friend'?fpTrips(k):[];$('fpTripsBox').hidden=!tr.length;
  $('fpTrips').innerHTML=tr.map(t=>{const now=tripNowDay(t)>0;return `<button class="mp${now?' now':''}" data-t="${t.id}" aria-label="${t.dest}のTrip"><span class="cd">${DCODE[t.dest]||'TRP'}</span>${now?'<i class="lv">いま</i>':''}<span class="w"><b class="ds">${t.dest}</b><span class="dt">${md(t.from)} – ${md(t.to)}</span></span></button>`}).join('');
  $('fpScroll').scrollTop=0;scr.classList.remove('fp-scrolled')}
function fpReqBtn(){const p=PEOPLE[FP.k];if(!p)return;const b=$('fpReq');b.textContent=p.rel==='in'?'承認':p.rel==='out'?'申請ずみ':'申請';
  b.classList.toggle('lime',p.rel!=='out');b.classList.toggle('ghost',p.rel==='out');b.setAttribute('aria-pressed',p.rel==='out')}
/* 申請は1か所で持つ：知りあいかもの行とプロフィールの［申請］が、同じ状態を見る */
function fpAsk(k){const p=PEOPLE[k];if(!p||p.rel==='friend'||p.rel==='in')return;
  if(p.rel==='out'){p.rel='none';hap('sel')}else{p.rel='out';hap('req')}
  $$(`#sh-fr .req.sg[data-k="${k}"]`).forEach(r=>{r.classList.toggle('done',p.rel==='out');const b=r.querySelector('.ok');if(b)b.textContent=p.rel==='out'?'申請ずみ':'申請'});
  if(FP.k===k)fpReqBtn()}
function fpAccept(k){const r=NT.req.find(x=>x.k===k&&!x.st);if(r){r.st=1;NT.news.unshift({g:r.g,a:r.a,t:`${r.n}と、Friendになりました`,tm:'いま',fresh:1})}
  fpBecome(k);hap('friend');ntSync();frRender();pfFrRender();if(cur==='nt')ntRender();
  if(FP.k===k&&cur==='fp'){FP.anim=true;fpRender()}}   // Friend になった瞬間に、ピンが1枚ずつ出てきて濃くなる
$('fpReq').onclick=()=>{const k=FP.k,p=PEOPLE[k];if(!p)return;if(p.rel==='in'){fpAccept(k);return}fpAsk(k)};
$('fpBack').onclick=()=>{hap('tap');fpGoBack()};
$('fpRing').onclick=()=>{const k=FP.k;if($('fpRing').disabled||!FR[k])return;hap('tap');openStory(k)};
$('fpScroll').addEventListener('scroll',e=>{const y=e.target.scrollTop,sc=$('s-fp');sc.classList.toggle('fp-under',y>8);sc.classList.toggle('fp-scrolled',y>idThr('fpId'))},{passive:true});
$('fpTrips').addEventListener('click',e=>{const b=e.target.closest('.mp');if(!b)return;const t=TRIPS[b.dataset.t];if(!t)return;hap('tap');
  if(Math.round((t.to-TODAY)/DAYMS)<0)openRecap(t,0);else{TRIP=t;go('td')}});
stageBind($('fpStage'));
/* 「…」：Friend をやめる／報告／ブロック */
$('fpMore').onclick=()=>{const p=PEOPLE[FP.k];if(!p)return;const av=$('fpmAv');av.className='ava s36 '+p.g;av.textContent=p.a;avaFill(av);
  $('fpmN').textContent=p.n;$('fpmS').textContent='@'+p.id;$('fpmUnfr').hidden=p.rel!=='friend';$('fpmMain').hidden=false;$('fpmWhy').hidden=true;openSheet('fpm')};
$('fpmMain').addEventListener('click',e=>{const b=e.target.closest('[data-fpm]');if(!b)return;const k=FP.k,p=PEOPLE[k];if(!p)return;
  if(b.dataset.fpm==='report'){hap('sel');$('fpmMain').hidden=true;$('fpmWhy').hidden=false;return}
  closeSheets(true);
  if(b.dataset.fpm==='unfr')confirmBox(`${p.n}とのFriendをやめますか？`,'おたがいの写真とピンが見えなくなります。相手には知らされません。','やめる',()=>{p.rel='none';p.sub='Friendではありません';fpRender();flRender();pfFrRender();gtoast(`${p.n}とのFriendをやめました`)});
  else confirmBox(`${p.n}をブロックしますか？`,'Friendから外れて、おたがいの写真が見えなくなります。あとから設定で解除できます。','ブロック',()=>{p.rel='none';p.sub='ブロック中';flRender();pfFrRender();gtoast(`${p.n}をブロックしました`);fpGoBack()})});
$('fpmWhy').addEventListener('click',e=>{const b=e.target.closest('[data-why]');if(!b)return;hap('tap');closeSheets(true);gtoast('報告しました。確認して対応します')});

/* ---- 入口 ---- */
$('feed').addEventListener('click',e=>{const h=e.target.closest('.post-h .ava,.post-h .nm b');if(!h)return;const p=h.closest('.post');if(p&&PEOPLE[p.dataset.f])fpOpen(p.dataset.f)});
$$('#feed .post').forEach(p=>{const a=p.querySelector('.post-h .ava'),k=p.dataset.f;if(a&&PEOPLE[k]){a.setAttribute('role','button');a.tabIndex=0;a.setAttribute('aria-label',`${PEOPLE[k].n}のプロフィール`);
  a.addEventListener('keydown',e=>{if(e.key==='Enter'||e.key===' '){e.preventDefault();fpOpen(k)}})}});
['svAv','svName'].forEach(id=>$(id).addEventListener('click',e=>{e.stopPropagation();if(sv.f==='me'){cancelAnimationFrame(sv.raf);go('pf');return}if(PEOPLE[sv.f])fpOpen(sv.f)}));
$$('#sh-fr .req.sg').forEach(r=>r.addEventListener('click',e=>{if(e.target.closest('.ava,.nm'))fpOpen(r.dataset.k,{from:'fr'})}));
function flRender(){const L=$('frList');if(!L)return;const ks=S.friends===false?[]:Object.keys(PEOPLE).filter(k=>PEOPLE[k].rel==='friend');
  L.innerHTML=ks.length?ks.map(k=>{const p=PEOPLE[k];return `<button class="fl-row" data-k="${k}" aria-label="${p.n}のプロフィール"><span class="ava s44 ${p.g}">${p.a}</span><span class="t"><b>${p.n}</b><small>${p.tags.map(t=>'#'+t[0]).join(' ')}</small></span>${ICON.chevR}</button>`}).join('')
    :`<p class="fl-none">Friendになった人が、ここにならびます</p>`}
$('frList').addEventListener('click',e=>{const r=e.target.closest('.fl-row');if(r)fpOpen(r.dataset.k,{from:'fr'})});
$$('.dock [data-fp]').forEach(b=>b.addEventListener('click',()=>fpOpen(b.dataset.fp)));

/* ---- 自分の Profile：Friends の入口（数なし）とピン ---- */
const MYPINS=[{ph:'f',d:'11.25',w:'11h41m',tg:['帰り道']},{ph:'e',d:'11.12',w:'14h47m',tg:['散歩']}];
const MYPOSTS=[{ph:'f',d:'11.25',w:'11h41m',tg:['帰り道']},{ph:'a',d:'11.24',w:'13h02m',tg:['朝']},{ph:'b',d:'11.23',w:'15h20m',tg:['放課後']},
  {ph:'c',d:'11.22',w:'12h48m',tg:['空']},{ph:'d',d:'11.21',w:'10h36m',tg:['散歩']},{ph:'e',d:'11.12',w:'14h47m',tg:['散歩']}];
const MYPINS0=JSON.stringify(MYPINS);
const pinOld=it=>{const [m,d]=it.d.split('.').map(Number);return Math.round((TODAY-new Date(2026,m-1,d))/DAYMS)>7};
function pfFrRender(){const ks=S.friends===false?[]:Object.keys(PEOPLE).filter(k=>PEOPLE[k].rel==='friend').slice(0,3);
  $('pfFrAvs').innerHTML=ks.map(k=>`<span class="ava ${PEOPLE[k].g}" aria-hidden="true">${PEOPLE[k].a}</span>`).join('');$('pfFriends').parentNode.hidden=!ks.length}
function pfStageRender(o={}){const items=[...MYPINS.map(x=>({...x})),...Array.from({length:Math.max(0,3-MYPINS.length)},()=>({add:1}))];
  $('pfPinHint').style.display=MYPINS.length?'none':'';   // 1枚もない時だけ、ひとこと
  stageMake($('pfStage'),items,{c:o.c||0,fresh:o.fresh,delay:o.delay,cap:$('pfCap'),onOpen:(i,b)=>pvOpen($('pfStage'),i,b,true),onAdd:pinPickerOpen})}
stageBind($('pfStage'));
$('pfFriends').onclick=()=>{S.frSegNext='fr';openSheet('fr')};
{const _e=ENTER.pf;ENTER.pf=(...a)=>{_e&&_e(...a);pfFrRender()}}
/* v147：Tripのメンバーから自分のプロフィールを開いた時は、もどるでTripへ（ほかから開いた時は、いままでどおりHome） */
{const _e=ENTER.pf;ENTER.pf=(o={},...a)=>{S.pfBack=o&&o.back||null;_e&&_e(o,...a)}}
{const bk=document.querySelector('#s-pf .top3 [data-go]');bk&&bk.addEventListener('click',e=>{if(!S.pfBack)return;e.stopPropagation();e.preventDefault();
  const to=S.pfBack;S.pfBack=null;hap('tap');go(to,{keep:true})})}
function pinPickerOpen(){if(MYPINS.length>=3)return;const has=x=>MYPINS.some(q=>q.d===x.d&&q.ph===x.ph);
  $('pinGrid').innerHTML=[...MYPINS.map(x=>({...x,on:1})),...MYPOSTS.filter(x=>!has(x))].map(x=>`<button class="pk${x.on?' on':''}" data-d="${x.d}" data-ph="${x.ph}"${x.on?' aria-disabled="true"':''} aria-label="${x.d}の写真${x.on?'（ピンしている）':'をピンする'}"><img src="${PH[x.ph]}" alt=""><span class="d">${x.d}</span>${x.on?`<i class="ck">${ICON.check}</i>`:''}</button>`).join('');
  openSheet('pin')}
$('pinGrid').addEventListener('click',e=>{const b=e.target.closest('.pk');if(!b)return;if(b.classList.contains('on')){hap('sel');return}
  if(MYPINS.length>=3)return;const x=MYPOSTS.find(q=>q.d===b.dataset.d&&q.ph===b.dataset.ph);if(!x)return;
  b.classList.add('picked');closeSheets(true);MYPINS.push({...x});const i=MYPINS.length-1;
  pfStageRender({c:i,fresh:i,delay:280});setTimeout(()=>hap('pin'),rmNow()?0:720)});   // カチッ：プリントが舞台に着いた時

/* ---- ピンを大きく見る（その場所からズーム）---- */
const PV={stage:null,list:[],i:0,mine:false,src:null,busy:0};
function pvFill(){const it=PV.list[PV.i];if(!it)return;$('pvImg').src=PH[it.ph];$('pvStamp').textContent=stampOf(it.d);$('pvTags').textContent=tgText(it);
  $('pvCap').textContent=`${it.d} · ${it.w} 待った`;
  $('pvDots').innerHTML=PV.list.length>1?PV.list.map((_,k)=>`<i class="${k===PV.i?'on':''}"></i>`).join(''):'';
  $('pvUnpin').style.display=PV.mine?'':'none'}
function pvFly(card,from){const a=from.getBoundingClientRect(),b=card.getBoundingClientRect();
  return `translate(${(a.left-b.left)/SC}px,${(a.top-b.top)/SC}px) scale(${a.width/b.width})`}
function pvOpen(stage,i,src,mine){const st=stage._st;if(!st)return;PV.stage=stage;PV.mine=mine;PV.list=st.items.filter(x=>!x.add);PV.i=i;PV.src=src;pvFill();
  const pv=$('pv'),card=$('pvCard');pv.classList.remove('closing');card.style.opacity='';pv.classList.add('on');pv.setAttribute('aria-hidden','false');
  if(src&&!rmNow()){card.style.transition='none';card.style.transform=pvFly(card,src);void card.offsetWidth;card.style.transition='';card.style.transform='';src.classList.add('lift')}
  setTimeout(()=>{if(pv.classList.contains('on'))$('pvX').focus({preventScroll:true})},60)}
function pvClose(o={}){const pv=$('pv'),card=$('pvCard');if(!pv.classList.contains('on')||pv.classList.contains('closing'))return;
  const st=PV.stage;let tgt=null;if(PV.src)PV.src.classList.remove('lift');
  if(st&&!o.gone){stageSet(st,PV.i);tgt=st.querySelector(`.pc[data-i="${PV.i}"]`)}
  pv.classList.add('closing');
  if(tgt&&!rmNow()){tgt.classList.add('lift');card.style.transform=pvFly(card,tgt)}else card.style.opacity='0';
  setTimeout(()=>{pv.classList.remove('on','closing');pv.setAttribute('aria-hidden','true');card.style.transition='none';card.style.transform='';card.style.opacity='';void card.offsetWidth;card.style.transition='';
    tgt&&tgt.classList.remove('lift');if(tgt&&cur!=='home')tgt.focus({preventScroll:true})},rmNow()?120:470)}
function pvReset(){const pv=$('pv');if(!pv)return;$$('.pins3 .pc.lift').forEach(b=>b.classList.remove('lift'));if(!pv.classList.contains('on'))return;pv.classList.remove('on','closing');pv.setAttribute('aria-hidden','true');
  const card=$('pvCard');card.style.transition='none';card.style.transform='';card.style.opacity='';void card.offsetWidth;card.style.transition='';$$('.pins3 .pc.lift').forEach(b=>b.classList.remove('lift'))}
function pvStep(d){const n=PV.list.length,ni=PV.i+d,card=$('pvCard');
  if(ni<0||ni>=n){if(!rmNow())card.animate([{transform:'none'},{transform:`translateX(${-d*12}px)`},{transform:'none'}],{duration:260,easing:'ease-out'});return}
  PV.i=ni;hap('sel');if(rmNow()){pvFill();return}
  card.animate([{transform:'none',opacity:1},{transform:`translateX(${-d*34}px) scale(.97)`,opacity:0}],{duration:130,easing:'ease-in'}).onfinish=()=>{pvFill();
    card.animate([{transform:`translateX(${d*34}px) scale(.97)`,opacity:0},{transform:'none',opacity:1}],{duration:280,easing:'cubic-bezier(.16,1,.3,1)'})}}
$('pvX').onclick=()=>{hap('tap');pvClose()};
(()=>{const pv=$('pv');let x0=null,y0=0;
  pv.addEventListener('pointerdown',e=>{if(e.target.closest('button'))return;x0=e.clientX;y0=e.clientY});
  pv.addEventListener('pointerup',e=>{if(x0==null)return;const dx=(e.clientX-x0)/SC,dy=(e.clientY-y0)/SC;x0=null;
    if(Math.abs(dx)>40&&Math.abs(dx)>Math.abs(dy)){pvStep(dx<0?1:-1);return}
    if(dy>70&&dy>Math.abs(dx)){hap('tap');pvClose();return}
    if(Math.abs(dx)<6&&Math.abs(dy)<6&&!e.target.closest('#pvCard'))pvClose()});   // 外を押すと、とじる
  pv.addEventListener('pointercancel',()=>{x0=null})})();
document.addEventListener('keydown',e=>{if(!$('pv').classList.contains('on'))return;if(e.key==='Escape')pvClose();else if(e.key==='ArrowRight')pvStep(1);else if(e.key==='ArrowLeft')pvStep(-1)});
/* ピンを外す：7日をすぎた写真は、外すと消えるので先に聞く（その日にえらんだ1枚は、カレンダーにのこる） */
$('pvUnpin').onclick=()=>{if(!PV.mine)return;const it=PV.list[PV.i];if(!it)return;
  const doIt=()=>{const j=MYPINS.findIndex(q=>q.d===it.d&&q.ph===it.ph);if(j>=0)MYPINS.splice(j,1);pvClose({gone:1});pfStageRender({c:Math.max(0,j-1)});gtoast('ピンを外しました')};
  if(pinOld(it))confirmBox('ピンを外しますか？','7日をすぎているので、外すと消えます。\nカレンダーの1枚はのこります。','外す',doIt);
  else{hap('tap');doIt()}};
function openMyPin(i){const st=$('pfStage');if(!st._st)return;stageSet(st,i);const b=st.querySelector(`.pc[data-i="${i}"]`);pvOpen(st,i,b,true)}
function fpReset(n){SEEN.clear();SEEN_AVA.clear();const o=JSON.parse(PEOPLE0);Object.keys(o).forEach(k=>Object.assign(PEOPLE[k],o[k]));MYPINS.splice(0,MYPINS.length,...JSON.parse(MYPINS0));
  if(typeof n==='number'){const more=MYPOSTS.filter(x=>!MYPINS.some(q=>q.d===x.d&&q.ph===x.ph));MYPINS.splice(0,MYPINS.length,...[...MYPINS,...more].slice(0,clamp(n,0,3)).map(x=>({...x})))}
  $$('#sh-fr .req.sg').forEach(r=>{r.classList.remove('done');r.style.display='';const b=r.querySelector('.ok');if(b)b.textContent='申請'});
  pfStageRender();pfFrRender();flRender()}
$('bReset').addEventListener('click',fpReset);
pfStageRender();pfFrRender();flRender();
window.__fp={open:k=>fpOpen(k),person:k=>PEOPLE[k],pvStep,openMyPin,reset:fpReset,
  state:()=>{const p=PEOPLE[FP.k],st=$('fpStage')._st;return{k:FP.k,mode:p?fpMode(p):null,rel:p?p.rel:null,center:st?st.c:null,myPins:MYPINS.map(x=>x.d),pv:$('pv').classList.contains('on')?PV.i:null}}};


/* =========================================================
   v150 バズの仕かけ：予告（Sealed）・写ってるよ・9:00にみんなでひらく
   ========================================================= */
SCR.tz='s-tz';
$$('#s-tz .appicon').forEach(e=>e.innerHTML=APPICON);
/* 予告：あしたの9:00までの時間（夜はきょうの9:00まで） */
function tzRemain(){return S.t>=9*3600?86400-S.t+9*3600:9*3600-S.t}
ENTER.tz=()=>{const night=S.time==='night'&&S.t<9*3600;let it=[];try{it=devItems()}catch(e){}
  const tg=(it[0]&&it[0].tags&&it[0].tags.length)?it[0].tags:['帰り道','エモい'];
  $('tzTags').textContent=tg.map(t=>'#'+t).join(' ');
  const w=tzRemain(),H=Math.floor(w/3600),M=Math.floor(w/60)%60;$('tzCd').textContent=`${H}H ${p2(M)}M`;
  $('tzDay').textContent='SEALED · '+(night?'11.25':'11.26')};
$$('#tzSeg button').forEach(b=>b.onclick=()=>{if(b.classList.contains('on'))return;$$('#tzSeg button').forEach(x=>x.classList.remove('on'));b.classList.add('on');hap('sel');
  $$('#tz916 > div').forEach((d,k)=>d.style.opacity=k===+b.dataset.s?1:0)});
/* プリントを押しても、ゆれるだけ。9:00までは、だれにも見えない */
$$('#tz916 .tz-pr').forEach(p=>p.onclick=()=>{p.classList.remove('wob');void p.offsetWidth;p.classList.add('wob');hap('warn');gtoast('9:00まで、だれにも見えません')});
$('tzGo').onclick=()=>{const k=+(document.querySelector('#tzSeg .on')||{dataset:{s:0}}).dataset.s;
  osShare({title:'ストーリーで予告',sub:'9:16 · '+['Sealed','Guess'][k],kind:'photo',done:()=>{S.teased=true;gtoast('あしたの9:00に、答え合わせ');go('dev')}})};
/* 予告の入口は、フィルムに1枚でもある時だけ */
{const e0=ENTER.dev;ENTER.dev=o=>{e0&&e0(o);let n=0;try{n=devItems().length}catch(e){}$('devTz').hidden=!n}}
/* シェアカード：予告していた1枚には「ANSWER」 */
{const pp=document.querySelector('#c916 .cs-film .pp');pp&&pp.insertAdjacentHTML('beforeend','<span class="ans-b">ANSWER</span>');
 const e0=ENTER.share;ENTER.share=o=>{e0&&e0(o);$('c916').classList.toggle('ans',!!S.teased)}}

/* 写ってるよ：写っている人に先に届く。ひらくには、その人も1枚撮る。Friendに出すのは、ふたりがOKしてから */
const INV={inv:{h:'Invite',sub:'ぼかした写真を1枚そえて、Friendを追加',bt:'たつきからLattagの招待です。1枚撮ると、あしたの9:00にこの写真をいっしょに見られます。',lt:'たつきのきのう · Lattag',url:'lattag.app/i/k8x2'},
  tag:{h:'Tagged',sub:'写っている人に、いちばん先に届く',bt:'たつきの1枚に、あなたが写ってる。見られるのは、あなたがLattagで1枚撮ったあと。',lt:'あなたが写ってる1枚 · Lattag',url:'lattag.app/t/k8x2'}};
let invM='inv';
function invMode(m){invM=m;const d=INV[m];$('s-inv').classList.toggle('tagm',m==='tag');
  $('invH').textContent=d.h;$('invSub').textContent=d.sub;$('invBt').textContent=d.bt;$('invLt').textContent=d.lt;$('invUrl').textContent=d.url;
  $$('#invSeg button').forEach(b=>{const on=b.dataset.m===m;b.classList.toggle('on',on);b.setAttribute('aria-selected',on)})}
$$('#tKeys .k').forEach(k=>k.insertAdjacentHTML('afterbegin',ICON.key));
$$('#invSeg button').forEach(b=>b.onclick=()=>{if(b.dataset.m===invM){b.classList.remove('pop');void b.offsetWidth;b.classList.add('pop');return}hap('sel');invMode(b.dataset.m)});
$('invGo').onclick=()=>{osShare({title:invM==='tag'?'写っている人に送る':'Lattagに招待',sub:INV[invM].url,kind:'link',done:()=>go('home')})};
{const e0=ENTER.inv;ENTER.inv=o=>{e0&&e0(o);invMode(o&&o.tag?'tag':'inv')}}
$('bTagged').onclick=()=>go('inv',{tag:1});

/* 9:00：Friendが1人ずつ「ひらいた」。数は出さない。顔があかるくなるだけ */
let gmT=[];
{const e0=ENTER.gm;ENTER.gm=o=>{e0&&e0(o);gmT.forEach(clearTimeout);gmT=[];
  const av=$$('#gmWho .ava'),tx=$('gmWhoT'),nm=['ようこ','れな','かい'];av.forEach(a=>a.classList.remove('lit'));tx.classList.remove('on');tx.textContent='';
  if(!S.friends)return;
  av.forEach((a,i)=>gmT.push(setTimeout(()=>{if(cur!=='gm')return;a.classList.add('lit');tx.textContent=nm.slice(0,i+1).join('・')+'がひらいた';tx.classList.add('on');hap('sel',{norip:1})},1300+i*700)))}}


/* =========================================================
   v151 Recap 2026：12.31 9:00 にひらく。ひらいた写真と、のこした1枚だけでつくる。
   ほかの人とくらべない（順位・%・連続記録は出さない）
   ========================================================= */
SCR.yr='s-yr';
const YRD={hours:1804,tags:['エモい','帰り道','放課後'],long:{h:31,m:8,d:"'26 11 19"},type:'AFTER<br>SCHOOL',typeT:'AFTER SCHOOL',peak:16,
  hist:[1,0,0,0,0,0,1,3,4,2,1,1,4,3,2,5,12,9,7,6,4,3,2,1],kept:['c','a','e','b','f','d'],strip:['a','b','c','d','e','f','a']};
S.yrOpen=true;
const YR={i:0,n:7,dur:[4400,5200,4600,5000,4800,4800,0],t0:0,el:0,paused:false,raf:0,holdTO:0,held:false,cnt:0};
$$('#s-yr .appicon').forEach(e=>e.innerHTML=APPICON);
$$('#s-yr img[data-yrph]').forEach(im=>im.src=PH[im.dataset.yrph]);
$('yrBars').innerHTML=[...Array(YR.n)].map(()=>'<i><b></b></i>').join('');
$('yrStrip').innerHTML=YRD.strip.map((k,i)=>`<i style="--k:${i}"><img src="${PH[k]}" alt=""></i>`).join('');
$('yrTags').innerHTML=YRD.tags.map((t,i)=>`<div class="yr-tg" style="--k:${i}"><span class="n">${p2(i+1)}</span><b>#${t}</b></div>`).join('');
$('yrHist').innerHTML=YRD.hist.map((v,i)=>`<i class="${i===YRD.peak?'pk':''}" data-h="${v}"></i>`).join('');
$('yrKept').innerHTML=YRD.kept.map((k,i)=>`<i style="--k:${i}"><img src="${PH[k]}" alt=""></i>`).join('');
$('yrCardPh').innerHTML=YRD.kept.slice(0,3).map(k=>`<i><img src="${PH[k]}" alt=""></i>`).join('');
$('yrLong').textContent=`${YRD.long.h}H ${p2(YRD.long.m)}M`;$('yrLongD').textContent=YRD.long.d;
$('yrType').innerHTML=YRD.type;$('yrPeak').textContent=`いちばん撮ったのは、${YRD.peak}時台`;
$('yrDays').textContent=`${Math.round(YRD.hours/24)}日ぶん`;
$('ycH').textContent=YRD.hours.toLocaleString('en-US')+'H';$('ycT').textContent='#'+YRD.tags[0];$('ycY').textContent=YRD.typeT;
const yrFmt=n=>Math.round(n).toLocaleString('en-US');
function yrCount(){cancelAnimationFrame(YR.cnt);const el=$('yrHours'),t0=performance.now(),d=REDUCE?1:1700;
  const st=t=>{const p=clamp((t-t0-250)/d,0,1),e=1-Math.pow(1-p,4);el.textContent=yrFmt(YRD.hours*e);
    if(p<1&&YR.i===1&&cur==='yr')YR.cnt=requestAnimationFrame(st);else{el.textContent=yrFmt(YRD.hours);if(YR.i===1&&cur==='yr')hap('soft',{norip:1})}};
  YR.cnt=requestAnimationFrame(st);
  $$('#yrStrip i').forEach((f,k)=>{f.classList.remove('dv');setTimeout(()=>{if(YR.i===1)f.classList.add('dv')},1200+k*260)})}
function yrShow(i){i=clamp(i,0,YR.n-1);YR.i=i;YR.el=0;YR.t0=performance.now();
  $$('#s-yr .yr-s').forEach(x=>x.classList.remove('on'));const sl=$$('#s-yr .yr-s')[i];void sl.offsetWidth;sl.classList.add('on');
  $$('#yrBars b').forEach((b,k)=>b.style.width=k<i?'100%':'0%');if(i===YR.n-1)$$('#yrBars b')[i].style.width='100%';
  $('s-yr').classList.toggle('ended',i===YR.n-1);
  if(i===1)yrCount();else $('yrHours').textContent='0';
  const hs=$$('#yrHist i'),mx=Math.max(...YRD.hist);hs.forEach(h=>h.style.height='0');
  if(i===4)setTimeout(()=>hs.forEach(h=>h.style.height=(6+114*(+h.dataset.h)/mx)+'px'),450);
  if(i===YR.n-1)hap('soft',{norip:1})}
function yrTick(t){if(cur!=='yr'){YR.raf=0;return}
  if(YR.i<YR.n-1){const e=YR.el+(YR.paused?0:t-YR.t0),p=Math.min(1,e/YR.dur[YR.i]);const b=$$('#yrBars b')[YR.i];b&&(b.style.width=p*100+'%');if(p>=1)yrShow(YR.i+1)}
  YR.raf=requestAnimationFrame(yrTick)}
ENTER.yr=()=>{hap('enter');yrShow(0);YR.paused=false;if(!YR.raf)YR.raf=requestAnimationFrame(yrTick)};
/* 左右タップで前後。長押しで止まる（ストーリーと同じ） */
const yrTap=$('yrTap');
yrTap.addEventListener('pointerdown',e=>{YR.held=false;clearTimeout(YR.holdTO);YR.holdTO=setTimeout(()=>{YR.held=true;YR.el+=performance.now()-YR.t0;YR.paused=true},220)});
['pointerup','pointercancel','pointerleave'].forEach(ev=>yrTap.addEventListener(ev,e=>{clearTimeout(YR.holdTO);
  if(YR.held){YR.held=false;YR.paused=false;YR.t0=performance.now();return}
  if(ev!=='pointerup')return;const b=e.target.closest('b');if(!b)return;const d=+b.dataset.d;
  if(d<0&&YR.i===0){hap('warn');return}hap('sel');yrShow(YR.i+d)}));
$('yrAgain').onclick=()=>{hap('tap');yrShow(0)};
$('yrGo').onclick=()=>{osShare({title:'ストーリーにのせる',sub:'9:16 · Recap 2026',kind:'photo',done:()=>go('pf')})};
$('yrSave').onclick=e=>{hap('tap');okFlash(e.currentTarget,'');gtoast('画像を保存しました')};
/* プロフィールの入口：12.31 9:00 まではとじている（押してもゆれるだけ） */
function pfYrRender(){const b=$('pfYr'),o=!!S.yrOpen;b.classList.toggle('open',o);$('pfYrS').textContent=o?'ひらきました':'12.31 9:00 にひらく';$('pfYrI').innerHTML=o?ICON.play:ICON.lock;
  $$('#pfYrK i').forEach((x,k)=>x.style.setProperty('--ph',o?`url(${PH[YRD.kept[k]]})`:''));
  $$('[data-yr]').forEach(x=>x.classList.toggle('on',(x.dataset.yr==='1')===o))}
$('pfYr').onclick=()=>{const b=$('pfYr');if(!S.yrOpen){b.classList.remove('wob');void b.offsetWidth;b.classList.add('wob');hap('warn');gtoast('12.31の9:00に、ひらきます');return}hap('tap');go('yr')};
$$('[data-yr]').forEach(x=>x.onclick=()=>{S.yrOpen=x.dataset.yr==='1';pfYrRender();go('pf')});
pfYrRender();


/* =========================================================
   v152：申請でも、だれから来たか顔でわかる。申請した人を押すと、自分のプロフィールと同じ形で見られる
   ========================================================= */
function rqMut(p){const m=(p&&p.mut||[]).filter(k=>PEOPLE[k]&&PEOPLE[k].rel==='friend');if(!m.length)return '';
  const nm=m.slice(0,2).map(k=>PEOPLE[k].n).join('・');
  return `<span class="rq-av" aria-hidden="true">${m.slice(0,3).map(k=>`<span class="ava ${PEOPLE[k].g}">${PEOPLE[k].a}</span>`).join('')}</span><span class="tx2">${nm}${m.length>2?' ほか':''}とFriend</span>`}
function rqRow(r,cls){const p=PEOPLE[r.k]||{},mu=rqMut(p);
  return `<div class="${cls} rq" data-k="${r.k}"><span class="ava ${r.g}" role="button" aria-label="${r.n}のプロフィール">${r.a}</span>`
   +`<div class="rq-t nm tx"><b>${r.n}</b><small>@${p.id||''}</small>${mu?`<span class="rq-m">${mu}</span>`:''}</div>`
   +`<button class="pill lime ok">承認</button><button class="x" aria-label="けす">${ICON.close}</button></div>`}
/* 行のボタン以外のどこを押しても、その人のプロフィールへ */
['ntList','frReq'].forEach(id=>{const L=$(id);if(!L)return;L.addEventListener('click',e=>{const row=e.target.closest('.rq');if(!row||e.target.closest('.ok,.x'))return;
  e.stopPropagation();hap('tap');fpOpen(row.dataset.k,id==='frReq'?{from:'fr'}:{})},true)});
/* 相手のプロフィール：自分のと同じ形（ななめのチェキ・テープ・タグのシール・大きな名前・SINCE） */
function fpExtra(){const k=FP.k,p=PEOPLE[k];if(!p)return;const big=$('fpBig');big.textContent=p.n;
  const mon={'1':'Jan','2':'Feb','3':'Mar','4':'Apr','5':'May','6':'Jun','7':'Jul','8':'Aug','9':'Sep','10':'Oct','11':'Nov','12':'Dec'};
  const j=p.join||(p.since?`${mon[(p.since.match(/年(\d+)月/)||[])[1]]||'Nov'} 2026`:'2026');$('fpSince').textContent=j;
  const inq=p.rel==='in',mu=rqMut(p);
  $('fpMut').innerHTML=mu;$('fpMut').hidden=!mu||p.rel==='friend';
  if(inq)$('fpRel').innerHTML=`<span class="fb in">${ICON.personAdd}あなたに申請しています</span>`;
  $('fpNo').hidden=!inq}
{const _r=fpRender;fpRender=function(...a){_r(...a);fpExtra()}}
$('fpNo').onclick=()=>{const k=FP.k,p=PEOPLE[k];if(!p||p.rel!=='in')return;const r=NT.req.find(x=>x.k===k&&!x.st);if(r)r.st=2;
  p.rel='none';p.sub='Friendではありません';hap('tap');ntSync();frRender();if(cur==='nt')ntRender();fpRender();gtoast('けしました。相手には知らされません')};
frRender();


/* =========================================================
   v153 Friendがいない時の Home：A 9:00の席 ／ B ひとりでも9:00 ／ C 撮って誘う
   ========================================================= */
const NFV={CAM:1,seats:[null,null,null],sugg:[['yu','ゆい','@yui_0612'],['mio','みお','@mio_0303'],['saki','さき','@saki_6611']]};
$$('.nfv img[data-ph]').forEach(im=>im.src=PH[im.dataset.ph]);$('ncAi').innerHTML=window.APPICON||'';$('ncAi2').innerHTML=window.APPICON||'';$$('#sh-ncst img[data-ph]').forEach(im=>im.src=PH[im.dataset.ph]);
function nfvCards(){$$('.nfv-cards').forEach(box=>{if(box.classList.contains('nc-list')){box.innerHTML=NFV.sugg.map(([k,n,id])=>{const p=PEOPLE[k]||{g:'g-yu',a:n[0]},on=NFV.seats.some(x=>x&&x.k===k);
    return `<div class="nc-row" data-k="${k}"><span class="ava ${p.g}">${p.a}</span><span class="t"><b>${n}</b><small>${id} · 連絡先にいます</small></span><button class="pill ${on?'ghost':'lime'} nfv-req"${on?' style="background:var(--s3)"':''}>${on?'申請ずみ':'追加'}</button><button class="x" aria-label="けす">${ICON.close}</button></div>`}).join('');return}
  box.innerHTML=NFV.sugg.map(([k,n,id])=>{const p=PEOPLE[k]||{g:'g-yu',a:n[0]},on=NFV.seats.some(x=>x&&x.k===k);
  return `<div class="nf-card" data-k="${k}"><button class="x" aria-label="けす">${ICON.close}</button><span class="ava ${p.g}" style="width:58px;height:58px;font-size:23px">${p.a}</span><b>${n}</b><small>${id}<br>連絡先にいます</small><button class="pill ${on?'ghost':'lime'} nfv-req"${on?' style="background:var(--s3)"':''}>${on?'申請ずみ':'申請'}</button></div>`}).join('')
  +`<button class="nf-card contacts nfv-more"><span class="ci">${ICON.search}</span><b>ほかにもさがす</b><small>IDで見つける</small></button>`})}
function naRender(){const sat=NFV.seats.filter(x=>x&&x.k).length,any=NFV.seats.some(Boolean);
  const ac=dev.dataset.nfv==='ac';
  $$('.na-seat').forEach((b,i)=>{const x=NFV.seats[i],cam=ac&&i===NFV.CAM&&!x;b.className='na-seat'+(x?(x.k?' sat':' wait'+(x.tag?' tag':'')):cam?' cam':'');
    b.innerHTML=x&&x.k?`<span class="ava ${PEOPLE[x.k].g}">${PEOPLE[x.k].a}</span>`:x?'':cam?ICON.camera:`${ICON.plus}`;
    b.setAttribute('aria-label',x&&x.k?`${PEOPLE[x.k].n}がすわった席`:x?'招待中の席':cam?'Friendを撮って招待':'あいている席。押すと招待')});
  $('naTable').style.setProperty('--gl',(.10+sat*.07).toFixed(2));   // すわる人がふえるほど、まんなかが明るくなる（数は出さない）
  $('naQ').innerHTML=NFV.seats.every(x=>x&&x.k)?'あしたの9:00、<br>いっしょにひらく':any?'あしたの9:00、<br>席があたたまってきた':'あしたの9:00、<br>だれと見る？'}
function nfvFree(){const o=dev.dataset.nfv==='ac'?[0,2,NFV.CAM]:[0,1,2];const f=o.find(i=>!NFV.seats[i]);return f===undefined?-1:f}
function nfvInvite(i){osShare({title:'招待リンクを送る',sub:'lattag.app/@'+ME_ID()+' · あしたの9:00に、いっしょにひらこう',kind:'link',done:()=>{
  const j=typeof i==='number'&&!NFV.seats[i]?i:nfvFree();if(j>=0){NFV.seats[j]={k:null};naRender()}hap('post')}})}
$$('.na-seat').forEach(b=>b.onclick=()=>{const i=+b.dataset.i,x=NFV.seats[i];if(b.classList.contains('cam')){hap('shutter');NFV.seats[i]={k:null,tag:1};setTimeout(()=>go('inv',{tag:1}),380);return}if(x&&x.k){hap('tap');return}if(x){hap('warn');gtoast('相手がひらくのを待っています');return}hap('tap');nfvInvite(i)});
$('naGo').onclick=()=>{hap('tap');nfvInvite()};
document.addEventListener('click',e=>{
  const r=e.target.closest('.nfv-req');if(r){const c=r.closest('[data-k]'),k=c.dataset.k;if(NFV.seats.some(x=>x&&x.k===k))return;
    let j=nfvFree();if(j<0)j=NFV.seats.findIndex(x=>x&&!x.k);if(j>=0)NFV.seats[j]={k};
    hap('req');nfvCards();naRender();gtoast(`${(PEOPLE[k]||{}).n||''}に申請しました`);return}
  const x=e.target.closest('.nfv [data-k] .x');if(x){hap('sel');x.closest('[data-k]').style.display='none';return}
  if(e.target.closest('.nfv-more')){hap('tap');openSheet('fr');$('frQ').focus({preventScroll:true});return}
  if(e.target.closest('.nfv-ct')){hap('tap');openContacts('home');return}
  const q=e.target.closest('[data-nfx]');if(q){hap('tap');if(q.dataset.nfx==='story'){openSheet('ncst');return}if(q.dataset.nfx==='link'){nfvInvite();return}if(q.dataset.nfx==='qr')openMyQr();else{openSheet('fr');$('frQ').focus({preventScroll:true})}}});
/* B：自分の1枚が 9:00 にひらくまで */
function nbRender(){const has=S.shots>0,ck=$('nbCk');ck.classList.toggle('empty',!has);$('nbShot').hidden=has;
  const r=S.t>=9*3600?86400-S.t+9*3600:9*3600-S.t,H=Math.floor(r/3600),M=Math.floor(r%3600/60);
  $('nbCd').textContent=has?`${H}:${p2(M)}`:'—';$('nbCd').style.opacity=has?1:.35}
$('nbShot').onclick=()=>$('mineGo').click();
$('nbGo').onclick=()=>{hap('tap');openContacts('home')};
$('nbLink').onclick=()=>{hap('tap');nfvInvite()};
/* C：撮って誘う（撮ったあとは「写ってるよ」の招待へ） */
/* C（v155 最終）：撮る → 写ってるよ招待 → 送ったら Home が「あしたの9:00、ふたりでひらく」になる */
const NC={sent:[],from:false};
function ncLeft(){const r=S.t>=9*3600?86400-S.t+9*3600:9*3600-S.t;return `あと ${Math.floor(r/3600)}:${p2(Math.floor(r%3600/60))}`}
function ncRender(){const has=NC.sent.length>0;$('ncUrl').textContent='lattag.app/@'+ME_ID();$('ncPre').hidden=has;$('ncPost').hidden=!has;
  if(!has)return;const st=`'26 ${p2(new Date().getMonth()+1)} ${p2(new Date().getDate())}`;
  $('ncPair').innerHTML=NC.sent.slice(-3).map((x,i,a)=>{const p=a.length===1?'p0':i===a.length-1?'p0':i===0?'p1':'p2';
    return `<div class="nc-pr ${p}"><span class="w"><img src="${PH[x.ph]}" alt=""><i class="milk"></i></span><span class="stamp">${st}</span><span class="who">写って<br>るよ</span></div>`}).join('');
  $('ncPh').innerHTML=NC.sent.length>1?'あしたの9:00、<br>みんなでひらく':'あしたの9:00、<br>ふたりでひらく'}
function ncShoot(){const vf=$('ncVf');if(vf.classList.contains('snap'))return;hap('shutter');vf.classList.add('snap');NC.from=true;['ncGo','ncMore'].forEach(id=>{const b=$(id);b.classList.remove('fire');void b.offsetWidth;b.classList.add('fire');setTimeout(()=>b.classList.remove('fire'),520)});
  setTimeout(()=>{vf.classList.remove('snap');go('inv',{tag:1})},620)}
$('ncGo').onclick=ncShoot;
$('ncStGo').onclick=()=>{hap('tap');closeSheets(true);osShare({title:'ストーリーに共有',sub:'あしたの9:00、いっしょにひらこう · lattag.app/@'+ME_ID(),kind:'story',done:()=>hap('post')})};
$('ncMore').onclick=()=>{$('ncPre').hidden=false;$('ncPost').hidden=true;ncShoot()};
$('ncAgain').onclick=()=>{hap('tap');osShare({title:'写っている人に送る',sub:INV.tag.url,kind:'link',done:()=>hap('post')})};
/* 写ってるよの［リンクを送る］が終わったら、Home の C を「撮ったあと」にする */
$('invGo').onclick=()=>{const tag=invM==='tag',fromNc=NC.from&&S.friends===false;
  osShare({title:tag?'写っている人に送る':'Lattagに招待',sub:INV[invM].url,kind:'link',done:()=>{
    if(tag&&fromNc){const ph=((document.querySelector('#ipick .on img')||{}).dataset||{}).ph||'b';NC.sent.push({ph});NC.from=false;hap('post')}go('home')}})};
{const e0=ENTER.inv;ENTER.inv=o=>{e0&&e0(o);if(!(o&&o.tag))NC.from=false}}
function nfvSet(v){dev.dataset.nfv=v;typeof naRender==='function'&&$('naTable')&&naRender();$$('[data-nfv]').forEach(b=>b.classList.toggle('on',b.dataset.nfv===v));window.__tagSync&&window.__tagSync()}
$$('.dock [data-nfv]').forEach(b=>b.addEventListener('click',()=>{nfvSet(b.dataset.nfv);setFriends(false);go('home')}));
{const _e=ENTER.home;ENTER.home=(...a)=>{_e&&_e(...a);if(S.friends===false){nbRender();naRender();ncRender();plBuild()}}}
/* ---- v159 チェキが画面いっぱい（A 散らばる／B 流れる壁／C 奥から来る） ---- */
const HNT={v:'a'};const PL={v:'c',z:60,caps:['放課後','夜のコンビニ','帰り道','テスト前','ケーキ','部活','海いきたい','文化祭','花火','いつもの','雨','おそろい'],phs:['b','e','a','f','c','d']};
const PL_FIG='<svg viewBox="0 0 80 80" fill="none" stroke="currentColor" stroke-width="2.4" stroke-dasharray="4 5" stroke-linecap="round" aria-hidden="true"><circle cx="40" cy="28" r="14"/><path d="M14 74c2-15 12.5-24 26-24s24 9 26 24"/></svg>';
const PL_LK='<svg class="pk-lk" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="5" y="10.5" width="14" height="10" rx="2.4"/><path d="M8 10.5V8a4 4 0 0 1 8 0v2.5"/></svg>';
function plDate(off){const d=new Date(Date.now()+off*864e5);return `'${String(d.getFullYear()).slice(2)} ${p2(d.getMonth()+1)} ${p2(d.getDate())}`}
function plCard(k,n,st){
  if(k==='e')return `<div class="pk e hero" role="button" tabindex="0" aria-label="撮って招待" style="${st}"><span class="w"><span class="pk-fig">${PL_FIG}</span><span class="pk-st">${plDate(1)}</span></span><span class="tape">9:00</span><b class="cap">${HNT.v==='b'?'9:00、だれと見る？':HNT.v==='c'?'<i class="caret"></i>':'だれ？'}</b></div>`;
  const ph=PH[PL.phs[n%PL.phs.length]];
  if(k==='s')return `<div class="pk s" style="${st}"><span class="w"><img src="${ph}" alt=""><i class="milk"></i>${PL_LK}<span class="pk-st">${plDate(1)}</span></span><span class="tape">9:00</span><b class="cap"></b></div>`;
  return `<div class="pk o" style="${st}"><span class="w"><img src="${ph}" alt=""><span class="pk-st">${plDate(-1-(n%9))}</span></span><b class="cap">${PL.caps[n%PL.caps.length]}</b></div>`}
const PL_A=[['o',-34,0,138,-13],['s',104,-38,124,7],['o',238,-8,150,-5],['o',318,150,128,15],['s',-48,176,134,9],['o',64,108,118,-8],
  ['o',214,152,122,6],['o',6,318,128,-16],['s',268,322,132,-9],['o',150,344,118,11],['o',330,420,116,19],['s',-30,440,124,7],
  ['o',190,430,126,-4],['o',90,470,112,13],['e',124,166,148,-3]];
function plBuild(){const pile=$('ncVf'),stage=$('plStage');if(!pile||!stage)return;pile.dataset.pile=PL.v;pile.classList.remove('snap');
  let h='';
  if(PL.v==='a'){
    h=PL_A.map(([k,x,y,w,r],i)=>{const cx=x+w/2,cy=y+w*.75,fx=Math.round((cx-196)*2.4),fy=Math.round((cy-250)*2.4);
      return plCard(k,i,`left:${x}px;top:${y}px;width:${w}px;--r:${r}deg;--i:${i};--fx:${fx}px;--fy:${fy}px;z-index:${k==='e'?50:i+1}`)}).join('');
  }else if(PL.v==='b'){
    const C=[['o','s','o','o','s','o'],['o','o','s','o','o','s'],['s','o','o','o','s','o']];let n=0;
    h='<div class="pl-wall">'+C.map((col,ci)=>{const one=col.map((k,ri)=>plCard(k,n++,`--r:${((ri+ci)%2?1:-1)*(2+(ri*3+ci)%4)}deg`)).join('');
      return `<div class="col c${ci}"><div class="strip">${one}${one}</div></div>`}).join('')+'</div>'+plCard('e',0,'');
  }else{
    const N=16;let t='';
    for(let i=0;i<N;i++){const a=(i*(360/N)+(i%2?9:-7))*Math.PI/180,R=130+(i%3)*38,px=Math.round(Math.cos(a)*R),py=Math.round(Math.sin(a)*R*.86),r=((i*37)%31)-15,zz=-1200+((i*7)%N)*105;
      t+=plCard(i%4===1?'s':'o',i,`--px:${px}px;--py:${py}px;--r:${r}deg;--zz:${zz}px;--d:${(((i*5)%N)*11/N).toFixed(2)}`)}
    h=`<div class="pl-tun" id="plTun">${t}</div>`+plCard('e',0,'');
  }
  stage.innerHTML=h;
  stage.querySelectorAll('.pk').forEach(plGrab)}
function plGrab(el){let id=null,sx=0,sy=0,ox=0,oy=0,sc=1;el._moved=false;
  el.addEventListener('pointerdown',e=>{if(PL.v!=='a')return;id=e.pointerId;el._moved=false;sx=e.clientX;sy=e.clientY;ox=el.offsetLeft;oy=el.offsetTop;
    const p=$('ncVf');sc=(p.getBoundingClientRect().width/p.offsetWidth)||1;el.style.zIndex=++PL.z;el.classList.add('up');try{el.setPointerCapture(id)}catch(_){}});
  el.addEventListener('pointermove',e=>{if(e.pointerId!==id)return;const dx=(e.clientX-sx)/sc,dy=(e.clientY-sy)/sc;
    if(!el._moved&&Math.hypot(dx,dy)>6){el._moved=true;hap('sel')}if(el._moved){el.style.left=ox+dx+'px';el.style.top=oy+dy+'px'}});
  const end=e=>{if(e.pointerId!==id)return;id=null;el.classList.remove('up');if(el._moved)hap('soft')};
  el.addEventListener('pointerup',end);el.addEventListener('pointercancel',end);
  if(el.classList.contains('hero')){el.addEventListener('click',()=>{if(el._moved){el._moved=false;return}ncShoot()});
    el.addEventListener('keydown',e=>{if(e.key==='Enter'||e.key===' '){e.preventDefault();ncShoot()}})}}
$('ncVf').addEventListener('pointermove',e=>{if(PL.v!=='c')return;const t=$('plTun');if(!t)return;const b=$('ncVf').getBoundingClientRect();if(!b.width)return;
  const x=(e.clientX-b.left)/b.width,y=(e.clientY-b.top)/b.height;t.style.perspectiveOrigin=`${(35+x*30).toFixed(1)}% ${(40+y*24).toFixed(1)}%`});
$$('.dock [data-pile]').forEach(b=>b.addEventListener('click',()=>{PL.v=b.dataset.pile;$$('.dock [data-pile]').forEach(x=>x.classList.toggle('on',x===b));
  NC.sent=[];NC.from=false;nfvSet('c');setFriends(false);go('home');plBuild()}));
plBuild();

$('bReset').addEventListener('click',()=>{NFV.seats=[null,null,null];NC.sent=[];NC.from=false;nfvCards();naRender();nfvSet('c');ncRender()});
nfvSet('c');nfvCards();naRender();nbRender();ncRender();

/* ---------- はじまり ---------- */
fit();setTimeout(fit,300);setTime('day');go('home');
window.__lt={go,setTime,S,hap};
})();
