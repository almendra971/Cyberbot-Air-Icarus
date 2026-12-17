HTML = """<!DOCTYPE html>
<html lang="es"><head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
<title>ICARUS</title>
<style>
*{box-sizing:border-box;-webkit-tap-highlight-color:transparent;-webkit-touch-callout:none;user-select:none;touch-action:manipulation}
body{margin:0;padding:14px;font-family:system-ui,sans-serif;background:#f2f2f2;color:#222;max-width:480px;margin:auto}
h1{font-size:18px;margin:0 0 10px;text-align:center;letter-spacing:4px}
button{font-size:22px;border:1px solid #888;border-radius:10px;background:#fff;height:62px;width:100%;touch-action:none}
button.p{background:#cde}
.top{display:flex;gap:10px;margin-bottom:12px}
.top button{height:48px;font-size:16px}
#play.on{background:#2e9e4f;color:#fff;border-color:#2e9e4f}
#ind.on{background:#333;color:#fff}
.pad{display:grid;grid-template-columns:1fr 1fr 1fr;gap:10px;margin:14px 0}
.pad .u{grid-column:2}.pad .l{grid-column:1;grid-row:2}.pad .r{grid-column:3;grid-row:2}.pad .d{grid-column:2;grid-row:3}
.sl{margin:10px 0}.sl label{display:block;font-size:15px;margin-bottom:4px}
input[type=range]{width:100%;height:34px}
.sol{display:flex;gap:10px;margin-top:14px}
#s75{background:#262626;color:#fff}#s100{background:#d92222;color:#fff}
#st{text-align:center;font-size:13px;color:#666;margin-top:12px;min-height:18px}
.off button.mv,.off #s75,.off #s100,.off #gol,.off #fal{opacity:.35}
.cnt{display:flex;gap:10px;margin-top:30px}
.cnt button{height:44px;font-size:16px}
#gol{background:#2e9e4f;color:#fff;border-color:#2e9e4f}#fal{background:#f2bf1a;border-color:#c99a00}
#disp{text-align:center;font-size:13px;color:#444;margin-top:14px}
#res{display:none;text-align:center;font-size:17px;font-weight:bold;margin-top:12px;padding:10px;background:#fff;border:1px solid #888;border-radius:10px}
</style></head><body class="off" id="body">
<h1>ICARUS</h1>
<div class="top">
<button id="play">Play</button>
<button id="ind">Individual</button>
</div>

<div class="sl"><label id="la">Vel 50%</label>
<input type="range" id="sa" min="25" max="100" step="1" value="50"></div>
<div class="sl" id="wb" style="display:none"><label id="lb">B 50%</label>
<input type="range" id="sb" min="25" max="100" step="1" value="50"></div>

<div class="pad">
<button class="mv u" data-c="s">&#9650;</button>
<button class="mv l" data-c="d">&#9664;</button>
<button class="mv r" data-c="a">&#9654;</button>
<button class="mv d" data-c="w">&#9660;</button>
</div>

<div class="sol">
<button id="s75">75%</button>
<button id="s100">100%</button>
</div>

<div class="cnt">
<button id="gol">Goles: 0</button>
<button id="fal">Faltas: 0</button>
</div>
<div id="disp">Disparos: 0</div>
<div id="res"></div>
<div id="st">Pulsa Play</div>

<script>
var VMIN=25,a=50,b=50,ind=false,on=false,ends=[];
function $(i){return document.getElementById(i)}
function msg(t){$('st').textContent=t}
function send(c){fetch('/c?'+c).catch(function(){msg('Sin conexion')})}
function clamp(v){return Math.max(VMIN,Math.min(100,Math.round(v)))}

function refresh(){
  $('sa').value=a;$('sb').value=b;
  if(ind){$('la').textContent='A '+a+'%';$('lb').textContent='B '+b+'%'}
  else if(a===b){$('la').textContent='Vel '+a+'%'}
  else{$('la').textContent=a+'/'+b+'%'}
}
// Velocidad general: conserva la diferencia entre motores
function setVel(c,v){
  if(c==='B'){b=clamp(v)}
  else if(ind){a=clamp(v)}
  else{
    var d=b-a,lo=VMIN-Math.min(0,d),hi=100-Math.max(0,d);
    v=Math.max(lo,Math.min(hi,Math.round(v)));a=v;b=v+d;
  }
  refresh();
}
$('sa').addEventListener('input',function(){setVel('A',+this.value)});
$('sb').addEventListener('input',function(){setVel('B',+this.value)});

$('ind').addEventListener('click',function(){
  ind=!ind;this.classList.toggle('on',ind);
  $('wb').style.display=ind?'block':'none';
  refresh();msg(ind?'Individual':'Vel general');
});

$('play').addEventListener('click',function(){
  on=!on;this.textContent=on?'Stop':'Play';this.classList.toggle('on',on);
  $('body').classList.toggle('off',!on);
  if(on){resetConteo();$('res').style.display='none'}
  else{
    ends.forEach(function(f){f()});send('x');send('o');
    $('res').textContent='Goles: '+gol+'  |  Faltas: '+fal;   // conteo final al pulsar Stop
    $('res').style.display='block';
  }
  msg(on?'Play: ON':'Play: OFF');
});

// Mantener presionado = repite cada 250 ms (la Pico se detiene sola a 1.5 s sin mensajes)
function hold(el,cmd,stopCmd,onStart){
  var iv=null;
  function go(){if(!on){end();return}send(typeof cmd==='function'?cmd():cmd)}
  function start(e){e.preventDefault();if(!on||iv)return;el.classList.add('p');if(onStart)onStart();go();iv=setInterval(go,250)}
  function end(){if(!iv)return;clearInterval(iv);iv=null;el.classList.remove('p');send(stopCmd)}
  ends.push(end);
  el.addEventListener('pointerdown',start);
  ['pointerup','pointercancel','pointerleave'].forEach(function(t){el.addEventListener(t,end)});
  el.addEventListener('contextmenu',function(e){e.preventDefault()});
}
var mv=document.querySelectorAll('.mv');
for(var i=0;i<mv.length;i++){
  (function(el){hold(el,function(){return el.dataset.c+','+a+','+b},'x')})(mv[i]);
}
// Goles, faltas y disparos (solo cuentan con Play encendido; se reinician con Play)
var gol=0,fal=0,n75=0,n100=0,ult=0;
var P75=5.5,P100=8;    // W, potencia electrica ESTIMADA por nivel (ajustar con mediciones)
function textoDisparos(){
  if(!ult){$('disp').textContent='Disparos: 0';return}
  $('disp').textContent='Disparos: '+(n75+n100)+' (75 %: '+n75+', 100 %: '+n100+') | Ultimo: '+ult+' % | Pot. est.: '+(ult>=100?P100:P75).toFixed(1)+' W';
}
function disparo(p){if(p>=100)n100++;else n75++;ult=p;textoDisparos()}
function resetConteo(){
  gol=fal=n75=n100=ult=0;
  $('gol').textContent='Goles: 0';$('fal').textContent='Faltas: 0';textoDisparos();
}
$('gol').addEventListener('click',function(){if(!on)return;gol++;this.textContent='Goles: '+gol;send('g')});
$('fal').addEventListener('click',function(){if(!on)return;fal++;this.textContent='Faltas: '+fal;send('f')});

hold($('s75'),'e,75','o',function(){disparo(75)});
hold($('s100'),'e,100','o',function(){disparo(100)});
refresh();
</script></body></html>
"""
