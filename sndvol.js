/* 게임 화면에서도 배경음·효과음 음량을 고칠 수 있게 합니다(주사위 원정대·요트 로그라이크).
   위쪽 소리 줄(헤더)이 숨는 화면에서는, 그 줄의 ♪ 단추가 여는 '배경 음악' 창(배경음·효과음 조절바)을
   게임 안의 음량 단추([data-volbtn])나 왼쪽 아래의 작은 '음량' 단추로 엽니다. 값은 같은 곳(yd-bgmvol·yd-vol)에 저장됩니다. */
(function(){
"use strict";
function $(id){return document.getElementById(id);}
var was=false,fab=null;
function pop(){return $("bgmPop");}
function shown(e){if(!e)return false;var r=e.getBoundingClientRect();return r.width>0&&r.height>0&&getComputedStyle(e).visibility!=="hidden";}
/* 창 맨 위에 '소리 전체' 켜고 끄기 줄을 하나 더합니다(위쪽 줄이 숨으면 켤 곳이 없어서) */
function addMaster(p){
  if(!p||$("sndAllBtn"))return;
  var row=document.createElement("div");row.className="bgmrow";
  row.innerHTML='<b>소리 전체</b><button id="sndAllBtn" class="btn small" type="button"></button>';
  p.insertBefore(row,p.firstChild);
  $("sndAllBtn").onclick=function(){var s=$("soundBtn");if(s)s.click();setTimeout(syncMaster,30);};
}
function syncMaster(){var b=$("sndAllBtn"),s=$("soundBtn");if(!b||!s)return;var on=s.getAttribute("aria-pressed")==="true";b.textContent=on?"켜짐":"꺼짐";b.classList.toggle("ghost",!on);b.setAttribute("aria-pressed",on?"true":"false");}
function place(p,a){
  var r=a.getBoundingClientRect(),w=p.offsetWidth||270,h=p.offsetHeight||200;
  p.style.left=Math.max(8,Math.min(innerWidth-w-8,r.right-w))+"px";
  var top=r.bottom+8;if(top+h>innerHeight-8&&r.top-8-h>=8)top=r.top-8-h;
  p.style.top=Math.max(8,Math.min(top,innerHeight-h-8))+"px";
}
function open(a){
  var b=$("bgmBtn"),p=pop();if(!b)return;
  if(p&&!p.hidden){p.hidden=true;return;}
  b.click();                                  /* 원래 ♪ 단추와 같은 창을 엽니다 */
  p=pop();if(!p||p.hidden)return;
  addMaster(p);syncMaster();place(p,a);
}
window.addEventListener("pointerdown",function(e){var p=pop();was=!!(p&&!p.hidden&&e.target&&e.target.closest&&e.target.closest("[data-volbtn]"));},true);
document.addEventListener("click",function(e){
  var a=e.target&&e.target.closest&&e.target.closest("[data-volbtn]");if(!a)return;
  e.preventDefault();e.stopPropagation();
  if(was){was=false;var p=pop();if(p)p.hidden=true;return;}
  open(a);
},true);
/* 위쪽 소리 줄이 숨었고, 게임 안 음량 단추도 안 보일 때만 왼쪽 아래 '음량' 단추를 보입니다 */
function tick(){
  var hd=document.querySelector("#app>header"),need=false;
  if($("bgmBtn")&&!shown(hd)){
    need=true;var vb=document.querySelectorAll("[data-volbtn]");
    for(var i=0;i<vb.length;i++)if(vb[i]!==fab&&shown(vb[i])){need=false;break;}
  }
  if(need&&!fab){
    fab=document.createElement("button");fab.type="button";fab.id="volFab";fab.setAttribute("data-volbtn","");fab.setAttribute("aria-label","배경음·효과음 음량");fab.title="배경음·효과음 음량";
    fab.innerHTML='<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" aria-hidden="true"><path d="M4 7h10M18 7h2M4 17h4M12 17h8"/><circle cx="16" cy="7" r="2.2"/><circle cx="10" cy="17" r="2.2"/></svg><span>음량</span>';
    fab.style.cssText="position:fixed;left:12px;bottom:calc(14px + env(safe-area-inset-bottom,0px));z-index:80;display:inline-flex;align-items:center;gap:5px;padding:8px 12px;border-radius:999px;border:1px solid var(--line2,rgba(0,0,0,.2));background:var(--panel,#fffaf0);color:var(--ink,#222);font-family:inherit;font-weight:700;font-size:13px;line-height:1;box-shadow:0 4px 14px rgba(0,0,0,.28);cursor:pointer";
    document.body.appendChild(fab);
  }
  if(fab)fab.style.display=need?"inline-flex":"none";
  var p=pop();if(p&&!p.hidden)syncMaster();
}
setInterval(tick,600);
if(document.readyState==="loading")document.addEventListener("DOMContentLoaded",tick);else tick();
})();
