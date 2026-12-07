import UIKit
import WebKit
import CoreMotion

final class ViewController: UIViewController, WKScriptMessageHandler {
    private var webView: WKWebView!
    private let altimeter = CMAltimeter()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        let contentController = WKUserContentController()
        contentController.add(self, name: "nativeBridge")
        let config = WKWebViewConfiguration()
        config.userContentController = contentController

        webView = WKWebView(frame: view.bounds, configuration: config)
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(webView)

        // H5 界面直接内嵌在代码里，不依赖 Bundle 资源
        webView.loadHTMLString(Self.pageHTML, baseURL: nil)
    }

    deinit {
        altimeter.stopRelativeAltitudeUpdates()
        altimeter.stopAbsoluteAltitudeUpdates()
    }

    // MARK: - JS 调 Native
    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard message.name == "nativeBridge", let cmd = message.body as? String else { return }
        switch cmd {
        case "start": startSensors()
        case "stop":  stopSensors()
        default: break
        }
    }

    private func startSensors() {
        let relOK = CMAltimeter.isRelativeAltitudeAvailable()
        let absOK = CMAltimeter.isAbsoluteAltitudeAvailable()
        emit(["type": "status", "relative": relOK, "absolute": absOK])

        if relOK {
            altimeter.startRelativeAltitudeUpdates(to: .main) { [weak self] data, error in
                guard let d = data, error == nil else { return }
                self?.emit([
                    "type": "relative",
                    "pressureKPa": d.pressure.doubleValue,
                    "pressureHPa": d.pressure.doubleValue * 10,
                    "relativeAltitude": d.relativeAltitude,
                    "timestamp": d.timestamp
                ])
            }
        }

        if absOK {
            altimeter.startAbsoluteAltitudeUpdates(to: .main) { [weak self] data, error in
                guard let d = data, error == nil else { return }
                self?.emit([
                    "type": "absolute",
                    "absoluteAltitude": d.altitude,
                    "accuracy": d.accuracy,
                    "timestamp": d.timestamp
                ])
            }
        }
    }

    private func stopSensors() {
        altimeter.stopRelativeAltitudeUpdates()
        altimeter.stopAbsoluteAltitudeUpdates()
    }

    // MARK: - Native 调 JS
    private func emit(_ object: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: object),
              let json = String(data: data, encoding: .utf8) else { return }
        webView.evaluateJavaScript("window.__onSensor && window.__onSensor(\(json))",
                                   completionHandler: nil)
    }

    // MARK: - 内嵌 H5
    private static let pageHTML = """
<!doctype html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<title>气压 / 海拔</title>
<style>
:root{
  --bg:#f2f2f7; --card:#fff; --text:#1c1c1e; --sub:#6e6e73;
  --blue:#007aff; --green:#34c759; --red:#ff3b30; --orange:#ff9500;
  --line:#e5e5ea; --shadow:0 2px 12px rgba(0,0,0,.06);
}
@media (prefers-color-scheme: dark){
  :root{ --bg:#000; --card:#1c1c1e; --text:#fff; --sub:#98989f;
    --blue:#0a84ff; --line:#3a3a3c; --shadow:none; }
}
*{box-sizing:border-box;-webkit-tap-highlight-color:transparent}
body{margin:0;font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;
  background:var(--bg);color:var(--text);padding:calc(env(safe-area-inset-top) + 18px) 18px 40px}
h1{font-size:20px;margin:0;font-weight:700;letter-spacing:-.3px}
.sub{color:var(--sub);font-size:12px;margin:4px 0 16px}
.card{background:var(--card);border-radius:16px;padding:18px;margin-bottom:14px;box-shadow:var(--shadow)}
.hero{text-align:center;padding:24px 18px 20px}
.hero .k{font-size:13px;color:var(--sub);letter-spacing:.5px}
.hero .val{font-size:64px;font-weight:700;letter-spacing:-3px;line-height:1.1;margin:6px 0 2px;
  font-variant-numeric:tabular-nums}
.hero .unit{font-size:18px;color:var(--sub);font-weight:500;letter-spacing:0}
.trend{display:inline-block;font-size:13px;font-weight:600;margin-top:8px;padding:4px 12px;border-radius:20px}
.trend.up{color:var(--red);background:rgba(255,59,48,.1)}
.trend.down{color:var(--green);background:rgba(52,199,89,.1)}
.trend.flat{color:var(--sub);background:rgba(142,142,147,.1)}
.grid{display:grid;grid-template-columns:1fr 1fr;gap:12px}
.stat{background:var(--card);border-radius:14px;padding:14px;box-shadow:var(--shadow)}
.stat .k{font-size:12px;color:var(--sub)}
.stat .v{font-size:26px;font-weight:650;margin-top:4px;font-variant-numeric:tabular-nums}
.stat .u{font-size:13px;color:var(--sub);font-weight:400}
.row{display:flex;justify-content:space-between;align-items:center;font-size:14px;padding:9px 0;border-bottom:1px solid var(--line)}
.row:last-child{border-bottom:0}
.row .lbl{color:var(--sub)}
.row .val{font-variant-numeric:tabular-nums;font-weight:500}
.seg{display:flex;background:var(--line);border-radius:10px;padding:3px;margin-bottom:12px}
.seg button{flex:1;border:0;background:transparent;color:var(--sub);padding:9px;border-radius:8px;font-size:14px;font-weight:600}
.seg button.on{background:var(--card);color:var(--blue);box-shadow:0 1px 4px rgba(0,0,0,.1)}
button.act{border:0;border-radius:12px;padding:14px;font-size:16px;font-weight:600;
  background:var(--blue);color:#fff;width:100%;margin-top:8px}
button.act.gray{background:var(--line);color:var(--text)}
button.act:disabled{opacity:.45}
canvas{width:100%;height:150px;display:block}
#status{font-size:12px;color:var(--sub);text-align:center;margin-top:10px;min-height:18px}
.badge{display:inline-block;width:8px;height:8px;border-radius:50%;background:var(--sub);margin-right:6px}
.badge.live{background:var(--green);box-shadow:0 0 0 3px rgba(52,199,89,.2)}
</style>
</head>
<body>

<h1>气压 / 海拔</h1>
<div class="sub"><span class="badge" id="dot"></span><span id="src">iPhone 气压传感器 · 离线可用</span></div>

<div class="card">
  <div class="seg">
    <button id="u1" class="on" onclick="setUnit('hPa')">hPa</button>
    <button id="u2" onclick="setUnit('kPa')">kPa</button>
    <button id="u3" onclick="setUnit('mmHg')">mmHg</button>
  </div>
  <div class="hero">
    <div class="k">当前气压</div>
    <div class="val"><span id="pMain">--</span><span class="unit" id="pUnit"> hPa</span></div>
    <div class="trend flat" id="trend">等待数据</div>
  </div>
</div>

<div class="grid">
  <div class="stat"><div class="k">相对高度</div><div class="v"><span id="rel">--</span> <span class="u">m</span></div></div>
  <div class="stat"><div class="k">绝对海拔</div><div class="v"><span id="abs">--</span> <span class="u">m</span></div></div>
</div>

<div class="card" style="margin-top:14px">
  <div class="k" style="font-size:13px;color:var(--sub);margin-bottom:8px">气压趋势（最近 <span id="cnt">0</span> 个采样）</div>
  <canvas id="chart"></canvas>
</div>

<div class="card">
  <div class="row"><span class="lbl">绝对海拔精度</span><span class="val" id="acc">-- m</span></div>
  <div class="row"><span class="lbl">采样次数</span><span class="val" id="samples">0</span></div>
  <div class="row"><span class="lbl">最后更新</span><span class="val" id="last">--</span></div>
</div>

<button class="act" id="startBtn" onclick="call('start')">开始采样</button>
<button class="act gray" onclick="call('stop')">停止</button>
<button class="act gray" onclick="resetBase()">重置相对高度基准</button>
<button class="act gray" onclick="exportCSV()">导出记录 (CSV)</button>
<div id="status">点击「开始采样」授权运动与方向访问</div>

<script>
var unit='hPa', history=[], lastP=null, baseRel=null, samples=0;
var $ = function(id){return document.getElementById(id)};
function call(cmd){
  var h=window.webkit && window.webkit.messageHandlers.nativeBridge;
  if(!h){$('status').textContent='桥接不可用（需在 App 内打开）';return;}
  h.postMessage(cmd);
  if(cmd==='start'){$('dot').className='badge live';$('status').textContent='采样中…';}
  if(cmd==='stop'){$('dot').className='badge';$('status').textContent='已停止';}
}
function setUnit(u){
  unit=u;
  ['u1','u2','u3'].forEach(function(id){$(id).className=''});
  $({'hPa':'u1','kPa':'u2','mmHg':'u3'}[u]).className='on';
  $('pUnit').textContent=' '+u;
  if(lastP!==null) showPressure(lastP);
}
function conv(p){ // p in hPa
  if(unit==='kPa') return p/10;
  if(unit==='mmHg') return p*0.750062;
  return p;
}
function showPressure(p){
  $('pMain').textContent=conv(p).toFixed(unit==='kPa'?3:2);
}
function updateTrend(p){
  if(lastP===null){$('trend').className='trend flat';$('trend').textContent='首个读数';return;}
  var d=p-lastP;
  if(Math.abs(d)<0.3){$('trend').className='trend flat';$('trend').textContent='→ 平稳';}
  else if(d>0){$('trend').className='trend up';$('trend').textContent='↑ 上升 '+d.toFixed(1)+' hPa';}
  else{$('trend').className='trend down';$('trend').textContent='↓ 下降 '+Math.abs(d).toFixed(1)+' hPa';}
}
function draw(){
  var c=$('chart'),ctx=c.getContext('2d');
  var w=c.clientWidth*2,h=c.clientHeight*2;c.width=w;c.height=h;
  ctx.scale(2,2);ctx.clearRect(0,0,c.clientWidth,c.clientHeight);
  if(history.length<2){ctx.fillStyle=getComputedStyle(document.body).getPropertyValue('--sub');
    ctx.font='13px sans-serif';ctx.textAlign='center';
    ctx.fillText('采样 2 次以上后显示曲线',c.clientWidth/2,c.clientHeight/2);return;}
  var vals=history.map(function(x){return conv(x.p)});
  var min=Math.min.apply(null,vals),max=Math.max.apply(null,vals);
  var pad=(max-min)*0.2||1;min-=pad;max+=pad;
  var W=c.clientWidth,H=c.clientHeight,mx=8,my=14;
  ctx.strokeStyle=getComputedStyle(document.body).getPropertyValue('--line');ctx.lineWidth=1;
  for(var i=0;i<3;i++){var y=my+(H-2*my)*i/2;ctx.beginPath();ctx.moveTo(mx,y);ctx.lineTo(W-mx,y);ctx.stroke();}
  ctx.beginPath();
  vals.forEach(function(v,i){
    var x=mx+(W-2*mx)*i/(vals.length-1);
    var y=my+(H-2*my)*(1-(v-min)/(max-min));
    if(i===0)ctx.moveTo(x,y);else ctx.lineTo(x,y);
  });
  ctx.strokeStyle=getComputedStyle(document.body).getPropertyValue('--blue');ctx.lineWidth=2.5;ctx.stroke();
  var last=vals[vals.length-1];
  var ly=my+(H-2*my)*(1-(last-min)/(max-min));
  ctx.beginPath();ctx.arc(W-mx,ly,4,0,Math.PI*2);ctx.fillStyle=getComputedStyle(document.body).getPropertyValue('--blue');ctx.fill();
}
function resetBase(){baseRel=null;$('status').textContent='相对高度基准已重置';}
function exportCSV(){
  if(!history.length){$('status').textContent='暂无记录可导出';return;}
  var rows=['index,hPa,kPa,mmHg,relative_m,absolute_m,timestamp'];
  history.forEach(function(x,i){
    rows.push([i,x.p.toFixed(2),(x.p/10).toFixed(3),(x.p*0.750062).toFixed(2),
      x.rel!==null?x.rel.toFixed(2):'',x.abs!==null?x.abs.toFixed(2):'',x.ts].join(','));
  });
  var blob=new Blob([rows.join('
')],{type:'text/csv'});
  var a=document.createElement('a');a.href=URL.createObjectURL(blob);
  a.download='barometer_'+new Date().toISOString().slice(0,10)+'.csv';a.click();
  $('status').textContent='已导出 '+history.length+' 条记录';
}
window.__onSensor=function(d){
  if(d.type==='status'){
    $('status').textContent='气压：'+(d.relative?'可用':'不可用')+'　海拔：'+(d.absolute?'可用':'不可用');
    if(d.relative)$('src').textContent='iPhone 气压传感器 · 离线可用';
    return;
  }
  if(d.type==='relative'){
    showPressure(d.pressureHPa);
    updateTrend(d.pressureHPa);
    if(baseRel===null)baseRel=d.relativeAltitude;
    $('rel').textContent=(d.relativeAltitude-baseRel).toFixed(2);
    lastP=d.pressureHPa;
    samples++;
    history.push({p:d.pressureHPa,rel:d.relativeAltitude-baseRel,abs:null,ts:d.timestamp});
    if(history.length>120)history.shift();
    $('cnt').textContent=history.length;
    $('samples').textContent=samples;
    $('last').textContent=new Date(d.timestamp*1000).toLocaleTimeString('zh-CN');
    draw();
  } else if(d.type==='absolute'){
    $('abs').textContent=d.absoluteAltitude.toFixed(2);
    $('acc').textContent=d.accuracy.toFixed(1)+' m';
    if(history.length)history[history.length-1].abs=d.absoluteAltitude;
  }
};
draw();
</script>
</body>
</html>
"""
}
