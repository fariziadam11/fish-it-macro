; <COMPILER: v1.1.37.02a2>
#Requires AutoHotkey v2.0
#SingleInstance Force
try DllCall("user32\SetThreadDpiAwarenessContext", "Ptr", -4, "Ptr")
CoordMode "Mouse", "Screen"
CoordMode "Pixel", "Screen"
CoordMode "ToolTip", "Screen"
SetMouseDelay -1
SetKeyDelay -1, -1
SetWinDelay -1
APP_VERSION := "8.2.0"
UPDATE_REPO := "fariziadam11/fish-it-macro"
cfg := {releaseDelay:70, chargeTimeout:2500, chargeRetryMs:500, chargeMaxRetries:4, chargeMinMs:200,
biteTimeout:30000, biteMinWait:10000, reelTimeout:30000,
idleTimeout:10000, clickInterval:10, clickHoldMs:3, reelScanInterval:30,
watchdogMs:60000, recoveryPollMs:150, recoveryStableSamples:3,
recoveryMinBackoff:1000, recoveryMaxBackoff:15000, rodKeyMs:10000}
appDataRoot := EnvGet("LOCALAPPDATA")
if appDataRoot = ""
appDataRoot := A_AppData
profileDir := appDataRoot "\FishItPixelV8"
settingsPath := profileDir "\settings.ini"
logPath := A_Temp "\FishIt-Pixel-v8.1.log"
try DirCreate profileDir
profile := false
pending := false
running := false
oneCycle := false
calibrating := false
held := false
delivery := "Event"
game := 0
cx := 0, cy := 0, cw := 0, ch := 0, dpi := 96
runW := 0, runH := 0, runDpi := 0
aimX := 0, aimY := 0
phase := "OFF", phaseSince := 0, stable := 0, cycleCount := 0
chargeCapSeen := false, chargeRetries := 0, chargeRetryAt := 0
lastSearch := 0
recoveryCount := 0, recoveryStreak := 0, recoveryEarliest := 0, recoveryReadAfter := 0
recoveryTarget := ""
slowestBite := 0, biteRetry := false, nextRodKey := 0
opts := {vary:false, missRate:5, overrideDelay:false, releaseDelay:70, clickMs:10, watchdogSec:60, recastMs:0, keepPanel:true}
castPlan := [], plannedEarly := false, plannedSlot := false
castCount := 0, earlyAttempts := 0, selectedCount := 0
startQueued := false, queueSingle := false, queueCal := false
panel := 0, ui := {}, panelVisible := false
lastNotice := "Ready. Focus Roblox and press F8."
logQueue := [], logRevision := 0, shownLogRevision := -1
lastPanelCheck := 0
panelMode := "Standby"
trade := {on:false, btn:false, acc:false, key:"", cool:0, seen:0, declined:0}
if A_Args.Length && A_Args[1]="/selftest"
SelfTest()
CheckUpdate()
MigrateProfiles()
LoadOptions()
OnExit Cleanup
BuildPanel()
WriteLog("Dashboard V" APP_VERSION " ready")
SetTimer RefreshPanelSafe,300
LoadTrade()
SetTimer TradeWatch,250
F1::ShowPanel()
F2::ChangeDelivery()
F3::Adjust(-10)
F4::Adjust(10)
F5::Start(true, true)
F6::Diagnostics()
F7::Start(true)
F8::Start(false)
F9::Stop("Emergency stop")
F10::OpenLog()
F11::ResetCalibration()
F12::ShowProbe()
^F8::ToggleTrade()
^F9::LearnDecline()
^+F9::LearnAccept()
IsRoblox(hwnd) {
if !hwnd
return false
try {
target := "ahk_id " hwnd
return InStr(StrLower(WinGetProcessName(target)), "roblox")
|| InStr(StrLower(WinGetTitle(target)), "roblox")
} catch {
return false
}
}
GetRect() {
global game, cx, cy, cw, ch, dpi
try {
WinGetClientPos &cx, &cy, &cw, &ch, "ahk_id " game
dpi := 96
try dpi := DllCall("user32\GetDpiForWindow", "Ptr", game, "UInt")
return cw >= 480 && ch >= 360 && cw <= 10000 && ch <= 6000
} catch {
return false
}
}
FocusGame() {
global game
game := WinExist("A")
if !IsRoblox(game) || !GetRect() {
Notice("Focus the Roblox game window first.")
return false
}
return true
}
ProfilePath() {
global profileDir, cw, ch, dpi
return profileDir "\" cw "x" ch "-dpi" dpi ".ini"
}
ReadDelay() {
try {
return Max(0, Min(300, Integer(IniRead(ProfilePath(), "Settings", "DelayMs", "70"))))
} catch {
return 70
}
}
ReadBox(path, section) {
return {x:Number(IniRead(path,section,"X")), y:Number(IniRead(path,section,"Y")),
w:Number(IniRead(path,section,"W")), h:Number(IniRead(path,section,"H"))}
}
ValidBox(b) {
global cw, ch
return b.x > b.w/2 && b.x < cw-b.w/2 && b.y > ch*.65 && b.y < ch
&& b.w >= 8 && b.h >= 5 && b.w < cw*.35 && b.h < ch*.15
}
ValidCharge(p) {
global cw, ch
return p.x > cw*.20 && p.x < cw*.85 && p.cap > ch*.10 && p.cap < ch*.80
&& p.w >= 3 && p.w < ch*.08 && p.scale >= .25 && p.scale <= 5
&& p.cap+168*p.scale < ch
}
LoadProfile() {
path := ProfilePath()
try {
if Integer(IniRead(path, "Settings", "Version", "0")) != 7
return false
a := ReadBox(path,"AUTO")
b := ReadBox(path,"STOP")
p := {x:Number(IniRead(path,"Charge","X")), cap:Number(IniRead(path,"Charge","CapY")),
w:Number(IniRead(path,"Charge","Width")), scale:Number(IniRead(path,"Charge","Scale")),
height:Number(IniRead(path,"Charge","Height"))}
if !ValidBox(a) || !ValidBox(b) || !ValidCharge(p) || b.x <= a.x
return false
return {auto:a, stop:b, charge:p}
} catch {
return false
}
}
WriteBox(path, section, b) {
IniWrite b.x,path,section,"X"
IniWrite b.y,path,section,"Y"
IniWrite b.w,path,section,"W"
IniWrite b.h,path,section,"H"
}
SaveProfile(p) {
global cfg, profileDir, opts
path := ProfilePath(), tmp := path ".tmp"
try {
DirCreate profileDir
if FileExist(tmp)
FileDelete tmp
WriteBox(tmp,"AUTO",p.auto)
WriteBox(tmp,"STOP",p.stop)
IniWrite p.charge.x,tmp,"Charge","X"
IniWrite p.charge.cap,tmp,"Charge","CapY"
IniWrite p.charge.w,tmp,"Charge","Width"
IniWrite p.charge.scale,tmp,"Charge","Scale"
IniWrite p.charge.height,tmp,"Charge","Height"
IniWrite (opts.overrideDelay ? ReadDelay() : cfg.releaseDelay),tmp,"Settings","DelayMs"
IniWrite 7,tmp,"Settings","Version"
FileMove tmp,path,1
return true
} catch as err {
WriteLog("Profile save failed: " err.Message)
return false
}
}
Notice(message) {
global cx, cy, panelVisible, lastNotice
lastNotice := message
if panelVisible
return
ToolTip "Fish It! V" APP_VERSION " | " message, cx+12, cy+35
SetTimer ClearNotice,-3000
}
ClearNotice() {
ToolTip()
}
WriteLog(message) {
global logPath, logQueue, logRevision
stamp := FormatTime(,"HH:mm:ss")
logQueue.Push("[" stamp "] " message)
if logQueue.Length>180
logQueue.RemoveAt(1)
logRevision += 1
try FileAppend(FormatTime(,"yyyy-MM-dd HH:mm:ss") " | " A_TickCount " | " message "`n",logPath,"UTF-8")
}
OpenLog() {
global logPath
if !FileExist(logPath)
WriteLog("Log initialized")
Run("notepad.exe " Chr(34) logPath Chr(34))
}
Enter(next, msg := "") {
global phase, phaseSince, stable, lastSearch
phase := next, phaseSince := A_TickCount, stable := 0, lastSearch := 0
WriteLog(next " | " msg)
if msg != ""
Notice(msg)
}
Start(single, forceCal := false) {
global running, oneCycle, calibrating, profile, pending, cfg, cycleCount
global cw,ch,dpi,runW,runH,runDpi,cx,cy,aimX,aimY
global recoveryCount,recoveryStreak,recoveryEarliest,recoveryReadAfter,recoveryTarget,slowestBite,biteRetry
CancelQueued()
if running {
Stop("Stopped; press key again to restart")
return
}
if !FocusGame()
return
MouseGetPos &mx,&my
aimX := (mx-cx)/cw, aimY := (my-cy)/ch
if aimX < .01 || aimX > .99 || aimY < .01 || aimY > .80 {
Notice("Point at open water, away from UI.")
return
}
profile := LoadProfile()
ApplyOptions()
calibrating := forceCal || !profile
oneCycle := single || calibrating
pending := calibrating ? {auto:false,charge:false,stop:false} : profile
runW := cw, runH := ch, runDpi := dpi
cycleCount := 0
ResetCastPlan()
recoveryCount := 0, recoveryStreak := 0, recoveryEarliest := 0, recoveryReadAfter := 0, recoveryTarget := ""
slowestBite := 0, biteRetry := false
ClearProbe()
if !PreparePanelForRun() {
calibrating := false
return
}
running := true
SetPanelRunning(true)
WriteLog("START " cw "x" ch " DPI=" dpi " calibration=" calibrating " delay=" cfg.releaseDelay " delivery=" deliveryName())
Enter("READY",calibrating ? "Calibrating AUTO > CHARGE > STOP. Keep cursor still." : "Loaded display profile.")
SetTimer Tick,10
}
deliveryName() {
global delivery
return delivery
}
ChangeDelivery() {
global running, delivery
if running {
Notice("Stop with F9 first.")
return
}
delivery := delivery = "Event" ? "Input" : "Event"
Notice("Mouse delivery: " delivery)
}
Adjust(delta) {
global running,cfg,opts
if running {
Notice("F9 first, then adjust delay.")
return
}
if !FocusGame()
return
cfg.releaseDelay := Max(0,Min(300,(opts.overrideDelay ? opts.releaseDelay : ReadDelay())+delta))
if opts.overrideDelay {
opts.releaseDelay := cfg.releaseDelay
SaveOptions()
SyncPanel()
Notice("Global release override: " cfg.releaseDelay " ms")
return
}
try {
IniWrite cfg.releaseDelay,ProfilePath(),"Settings","DelayMs"
Notice("Release delay: " cfg.releaseDelay " ms")
} catch {
Notice("Could not save delay to local profile.")
}
WriteLog("Delay=" cfg.releaseDelay)
}
ResetCalibration() {
global running,profile,pending,cfg
if running {
Notice("Stop the macro with F9 first.")
return
}
if !FocusGame()
return
path := ProfilePath()
try {
if FileExist(path)
FileDelete path
profile := false, pending := false, cfg.releaseDelay := 70
Notice("Current display profile reset. Press F5 to learn again.")
} catch as err {
Notice("Could not reset profile: " err.Message)
}
}
Stop(reason) {
global running,calibrating,phase,cycleCount,recoveryCount
CancelQueued()
running := false, calibrating := false
SetTimer Tick,0
MouseUp()
phase := "OFF"
SetPanelRunning(false)
Notice(reason " | cycles=" cycleCount)
WriteLog("STOP " reason " cycles=" cycleCount " recoveries=" recoveryCount)
RefreshPanelSafe()
}
KeepAlive() {
global running,oneCycle,calibrating
return running && !oneCycle && !calibrating
}
Timeout(reason, minDelay:=0, pauseScan:=false) {
if KeepAlive()
Recover(reason,minDelay,pauseScan)
else
Stop(reason)
}
Recover(reason, minDelay:=0, pauseScan:=false) {
global cfg,running,phase,phaseSince,recoveryCount,recoveryStreak
global recoveryEarliest,recoveryReadAfter,recoveryTarget,nextRodKey
if !KeepAlive()
return
oldPhase := phase, stuckFor := A_TickCount-phaseSince
MouseUp()
recoveryCount += 1
recoveryStreak += 1
backoff := Min(cfg.recoveryMaxBackoff,
Max(minDelay,cfg.recoveryMinBackoff*2**Min(recoveryStreak-1,4)))
recoveryEarliest := A_TickCount+backoff
nextRodKey := recoveryEarliest+cfg.rodKeyMs
recoveryReadAfter := pauseScan ? recoveryEarliest : A_TickCount
recoveryTarget := ""
Enter("RECOVER","Auto recovery #" recoveryCount ": " reason)
WriteLog("WATCHDOG from=" oldPhase " stalledMs=" stuckFor " backoffMs=" backoff)
}
RecoveryStep() {
global cfg,running,phase,phaseSince,stable,recoveryEarliest,recoveryReadAfter,recoveryTarget,nextRodKey
if !KeepAlive()
return
now := A_TickCount
if now-phaseSince>=cfg.watchdogMs {
MouseUp()
phaseSince := now, stable := 0, recoveryTarget := ""
WriteLog("WATCHDOG heartbeat: still waiting for a verified fishing UI.")
Notice("Still waiting for AUTO / STOP. Macro remains armed.")
}
if now<recoveryReadAfter || !CanSearch(cfg.recoveryPollMs)
return
target := ReelVisible() ? "REEL" : ((now>=recoveryEarliest && IdleVisible()) ? "CAST" : "")
if !running
return
if target="" {
stable := 0, recoveryTarget := ""
if now>=nextRodKey {
nextRodKey := now+cfg.rodKeyMs
PressRodKey()
}
return
}
if target!=recoveryTarget {
recoveryTarget := target
stable := 1
} else {
stable += 1
}
if stable<cfg.recoveryStableSamples
return
WriteLog("WATCHDOG recovered: " target)
if target="REEL"
Enter("REEL","Fishing UI restored; resuming fast click.")
else
BeginCast()
}
; Rod stuck in the water or unequipped hides both buttons; toggling it until AUTO returns resets it.
; shortcut: assumes the rod is in hotbar slot 1, make it a setting if someone keeps it elsewhere.
PressRodKey() {
WriteLog("WATCHDOG no AUTO/STOP: pressing 1 to re-equip rod")
SendEvent "{1 down}"
Sleep 50
SendEvent "{1 up}"
}
BiteLimit() {
global cfg,slowestBite,biteRetry
; After one early recast wait the full watchdog, so a slower rod still gets its bite.
return slowestBite && !biteRetry ? Max(cfg.biteMinWait,slowestBite*2) : cfg.watchdogMs
}
Cleanup(*) {
MouseUp()
}
MouseDown() {
global held,delivery
held := true
if delivery = "Input"
SendInput "{LButton down}"
else
SendEvent "{LButton down}"
}
MouseUp() {
global held,delivery
if !held
return
if delivery = "Input"
SendInput "{LButton up}"
else
SendEvent "{LButton up}"
held := false
}
Pulse() {
global cfg,running
Critical "On"
try {
if !running
return
MouseDown()
DllCall("Sleep","UInt",cfg.clickHoldMs)
} finally {
MouseUp()
Critical "Off"
}
Sleep -1
}
PerfMs() {
static frequency := 0
count := 0
if !frequency {
if !DllCall("QueryPerformanceFrequency","Int64*",&frequency)
throw Error("High-resolution clock unavailable")
}
DllCall("QueryPerformanceCounter","Int64*",&count)
return count*1000.0/frequency
}
CheckWindow() {
global game, cw,ch,dpi,runW,runH,runDpi
if !WinActive("ahk_id " game) || !GetRect() {
Stop("Roblox lost focus or window unavailable")
return false
}
if cw != runW || ch != runH || dpi != runDpi {
Stop("Display size/DPI changed. Press F5 for the new profile.")
return false
}
if !CheckPanelPosition() {
Stop("Dashboard overlaps fishing area. Move it to the far left or another monitor.")
return false
}
return true
}
Capture(l,t,r,b) {
global cx,cy,cw,ch
l := Max(0,Floor(l)), t := Max(0,Floor(t))
r := Min(cw-1,Ceil(r)), b := Min(ch-1,Ceil(b))
w := r-l+1, h := b-t+1
if w < 1 || h < 1
throw Error("Empty capture region")
dc := DllCall("user32\GetDC","Ptr",0,"Ptr"), mem := 0, bmp := 0, old := 0
if !dc
throw Error("Cannot access screen pixels")
try {
mem := DllCall("gdi32\CreateCompatibleDC","Ptr",dc,"Ptr")
if !mem
throw Error("Cannot create capture DC")
bmp := DllCall("gdi32\CreateCompatibleBitmap","Ptr",dc,"Int",w,"Int",h,"Ptr")
if !bmp
throw Error("Cannot create capture bitmap")
old := DllCall("gdi32\SelectObject","Ptr",mem,"Ptr",bmp,"Ptr")
if !old || old = -1
throw Error("Cannot select capture bitmap")
if !DllCall("gdi32\BitBlt","Ptr",mem,"Int",0,"Int",0,"Int",w,"Int",h,
"Ptr",dc,"Int",cx+l,"Int",cy+t,"UInt",0x00CC0020,"Int")
throw Error("Screen capture failed")
DllCall("gdi32\SelectObject","Ptr",mem,"Ptr",old,"Ptr")
old := 0
bmi := Buffer(40,0)
NumPut("UInt",40,bmi,0)
NumPut("Int",w,bmi,4), NumPut("Int",-h,bmi,8)
NumPut("UShort",1,bmi,12), NumPut("UShort",32,bmi,14)
pixels := Buffer(w*h*4,0)
lines := DllCall("gdi32\GetDIBits","Ptr",dc,"Ptr",bmp,"UInt",0,"UInt",h,
"Ptr",pixels.Ptr,"Ptr",bmi.Ptr,"UInt",0,"Int")
if lines != h
throw Error("Cannot read capture pixels")
return {x:l,y:t,w:w,h:h,pixels:pixels}
} finally {
if old && old != -1
DllCall("gdi32\SelectObject","Ptr",mem,"Ptr",old,"Ptr")
if bmp
DllCall("gdi32\DeleteObject","Ptr",bmp)
if mem
DllCall("gdi32\DeleteDC","Ptr",mem)
DllCall("user32\ReleaseDC","Ptr",0,"Ptr",dc)
}
}
At(s,x,y) {
x := Round(x)-s.x, y := Round(y)-s.y
if x < 0 || y < 0 || x >= s.w || y >= s.h
return 0
return NumGet(s.pixels,4*(y*s.w+x),"UInt") & 0xFFFFFF
}
RedUI(c) {
r := (c>>16)&255, g := (c>>8)&255, b := c&255
return r>=195 && g<=125 && b>=30 && b<=145 && r-g>=85 && r-b>=65
}
WhiteUI(c) {
r := (c>>16)&255, g := (c>>8)&255, b := c&255
return Min(r,g,b)>=185 && Max(r,g,b)-Min(r,g,b)<=55
}
Green(c) {
r := (c>>16)&255, g := (c>>8)&255, b := c&255
return g>=175 && g-r>=60 && g-b>=65
}
BrightTop(c) {
r := (c>>16)&255, g := (c>>8)&255, b := c&255
return g>=235 && g-r>=75 && g-b>=120
}
CapColor(c) {
r := (c>>16)&255, g := (c>>8)&255, b := c&255
return g>=235 && r>=50 && r<=155 && b<=65 && g-r>=75
}
FindButton(kind) {
global cw,ch,running
mid := cw/2
expected := kind="AUTO" ? mid : Min(cw*.91,(mid+.635*ch+cw*.766)/2)
left := kind="AUTO" ? Max(0,mid-.18*ch) : Max(mid+.10*ch,expected-.32*ch)
right := kind="AUTO" ? Min(cw-1,mid+.18*ch) : Min(cw*.98,expected+.32*ch)
p := ScanButtons(left,right,expected)
if !p && running && kind="STOP"
p := ScanButtons(mid+.10*ch,cw*.98,expected)
return p
}
ScanButtons(left,right,expected) {
global ch,running
if right <= left
return false
s := Capture(left,ch*.76,right,ch*.985)
l := s.x, r := s.x+s.w-1, t := s.y, b := s.y+s.h-1
step := Max(1,Round(ch/480)), rowStep := Max(1,Round(ch/1000))
minW := Max(12,Round(ch*.036)), maxW := Round(ch*.19)
minH := Max(7,Round(ch*.012)), maxH := Round(ch*.073)
maxGap := Max(4,Round(ch*.066))
best := false, bestScore := -100, y := t
while y <= b {
if !running
return false
xx := l
while xx <= r {
if !RedUI(At(s,xx,y)) {
xx += step
continue
}
x1 := xx, last := xx
xx += step
while xx <= r && xx-last <= maxGap {
if RedUI(At(s,xx,y))
last := xx
xx += step
}
ww := last-x1+step
if ww < minW || ww > maxW
continue
xL := Round(x1+ww*.08), xR := Round(x1+ww*.92)
yu := y, yd := y
while yu > t && y-yu<maxH && (RedUI(At(s,xL,yu-1)) || RedUI(At(s,xR,yu-1)))
yu -= 1
while yd < b && yd-y<maxH && (RedUI(At(s,xL,yd+1)) || RedUI(At(s,xR,yd+1)))
yd += 1
hh := yd-yu+1
if hh < minH || hh > maxH || ww/hh < 1.5 || ww/hh > 4.2
continue
reds := 0, whites := 0
Loop 9 {
xp := Round(x1+ww*A_Index/10)
Loop 7 {
p := At(s,xp,Round(yu+hh*A_Index/8))
reds += RedUI(p), whites += WhiteUI(p)
}
}
if reds < 29 || whites < 2
continue
x := (x1+last)/2, yc := (yu+yd)/2
score := reds/63+Min(whites,10)/50-Abs(x-expected)/(ch*.35)
-Abs(yc/ch-.91)*2-Abs(ww/hh-2.4)*.2
-Abs(ww/ch-.085)*4-Abs(hh/ch-.034)*5
if score > bestScore {
bestScore := score
best := {x:x,y:yc,w:ww,h:hh}
}
}
y += rowStep
}
return bestScore>=.03 ? best : false
}
ButtonVisible(p, kind) {
if !p
return false
travel := kind="STOP" ? 2.0 : .33
s := Capture(p.x-p.w*.56,p.y-p.h*(travel+.55),p.x+p.w*.56,p.y+p.h*(travel+.55))
offsets := kind="STOP" ? [0,-.4,.4,-.8,.8,-1.2,1.2,-1.6,1.6,-2,2] : [0,-.33,.33]
for dy in offsets {
y := p.y+p.h*dy
reds := 0, whites := 0
for dx in [-.40,-.31,.31,.40] {
for yy in [-.27,0,.27]
reds += RedUI(At(s,p.x+p.w*dx,y+p.h*yy))
}
if reds < 5
continue
for dx in [-.27,-.14,0,.14,.27] {
for yy in [-.20,0,.20]
whites += WhiteUI(At(s,p.x+p.w*dx,y+p.h*yy))
}
if whites >= 1
return true
}
return false
}
ColorAt(x,y) {
global cx,cy,cw,ch
if x<0 || y<0 || x>=cw || y>=ch
return 0
return PixelGetColor(cx+Round(x),cy+Round(y))
}
ChargeReady(p) {
if !p
return false
y := p.cap+Max(4,12*p.scale)
for dx in [0,-.16,.16,-.30,.30] {
x := p.x+p.w*dx
if BrightTop(ColorAt(x,y))
&& Green(ColorAt(x,y+24*p.scale))
&& Green(ColorAt(x,y+72*p.scale))
&& Green(ColorAt(x,y+148*p.scale))
return true
}
return false
}
FindCharge() {
global cw,ch,cx,cy,pending,running
if !pending.auto
return false
scale := Max(.25,Min(5,pending.auto.h/50))
expectedX := cw/2+.179*ch
for anchor in [expectedX,cw*.575] {
p := ScanCapRegion(Max(cw*.22,anchor-.045*ch),ch*.36,
Min(cw*.82,anchor+.045*ch),ch*.51,scale,10)
if p || !running
return p
}
p := ScanCapRegion(Max(cw*.25,expectedX-.18*ch),ch*.22,
Min(cw*.82,expectedX+.18*ch),ch*.67,scale)
if !p && running
p := ScanCapRegion(cw*.22,ch*.18,cw*.82,ch*.74,scale)
return p
}
ScanCapRegion(left,top,right,bottom,scale,limit:=28) {
global cx,cy,running
l := cx+Round(left), r := cx+Round(right)
row := cy+Round(top), bottom := cy+Round(bottom)
minW := Max(3,Round(20*scale*.35)), maxW := Max(8,Round(20*scale*2.6))
Loop limit {
if !running || row>bottom
break
px:=0, py:=0
if !PixelSearch(&px,&py,l,row,r,bottom,0x66FF11,38)
break
p := ProbeFromCap(px-cx,py-cy,minW,maxW,scale)
if p
return p
x2 := px+maxW+1
Loop 5 {
if x2>r || !running
break
px2:=0, py2:=0
if !PixelSearch(&px2,&py2,x2,py,r,py,0x66FF11,38)
break
p := ProbeFromCap(px2-cx,py2-cy,minW,maxW,scale)
if p
return p
x2 := px2+maxW+1
}
row := py+1
}
return false
}
ProbeFromCap(x,y,minW,maxW,scale) {
global cw
if !CapColor(ColorAt(x,y))
return false
l:=x, r:=x
while l>0 && x-l<maxW && CapColor(ColorAt(l-1,y))
l -= 1
while r<cw-1 && r-x<maxW && CapColor(ColorAt(r+1,y))
r += 1
w := r-l+1
if w<minW || w>maxW
return false
p := {x:(l+r)/2,cap:y,w:w,scale:scale,height:182*scale}
if !ValidCharge(p)
return false
if Green(ColorAt(p.x,p.cap+170*scale)) && Green(ColorAt(p.x,p.cap+176*scale))
return p
if ChargeReady(p)
return p
return false
}
CapNear(p) {
if !p
return false
for dx in [0,-.15,.15] {
for dy in [0,-2,2] {
if CapColor(ColorAt(p.x+p.w*dx,p.cap+dy*p.scale))
return true
}
}
return false
}
MeasureBar(p) {
global ch
top := Round(p.cap+12*p.scale), bottom := Min(ch-1,Round(p.cap+235*p.scale))
s := Capture(p.x-2,top,p.x+2,bottom)
step := Max(1,Round(2*p.scale)), y := top, last := top, misses := 0
while y<=bottom {
if Green(At(s,p.x,y)) {
last := y
misses := 0
} else {
misses += 1
if misses>=3
break
}
y += step
}
height := last-p.cap+1
if height>=160*p.scale && height<=210*p.scale {
p.height := height
p.scale := Max(p.scale*.90,Min(p.scale*1.10,height/182))
}
WriteLog("Measured charge height=" Round(p.height,1) "px; vertical scale=" Round(p.scale,3))
}
IdleVisible() {
global pending
return pending && ButtonVisible(pending.auto,"AUTO")
}
ReelVisible() {
global pending
return pending && ButtonVisible(pending.stop,"STOP")
}
CanSearch(ms:=100) {
global lastSearch
if A_TickCount-lastSearch < ms
return false
lastSearch := A_TickCount
return true
}
BeginCast() {
global cx,cy,cw,ch,aimX,aimY,running,chargeCapSeen,chargeRetries,chargeRetryAt
Critical "On"
try {
if !running
return
chargeCapSeen := false, chargeRetries := 0, chargeRetryAt := 0
PrepareCastPlan()
MouseMove cx+Round(cw*aimX),cy+Round(ch*aimY),0
MouseDown()
Enter("CHARGE","Charging...")
} finally {
Critical "Off"
}
}
ReleaseCast(early := false) {
global running, held, castCount, earlyAttempts, selectedCount, castPlan, plannedEarly, plannedSlot
Critical "On"
try {
if !running || !held
return
MouseUp()
castCount += 1
if plannedSlot {
if plannedEarly
selectedCount += 1
castPlan.RemoveAt(1)
}
if early
earlyAttempts += 1
if plannedEarly
WriteLog(early ? "Rate control: undercharge attempted" : "Rate control: early window missed; normal release")
plannedEarly := false, plannedSlot := false
Enter("WAIT_BITE",early ? "Early cast released; waiting for bite." : "Cast released; waiting for bite.")
} finally {
Critical "Off"
}
}
FastReel() {
global cfg,running,phase,game
timerRaised := DllCall("winmm\timeBeginPeriod","UInt",1,"UInt")=0
started := PerfMs(), nextClick := started, nextScan:=started
deadlineMs := KeepAlive() ? cfg.watchdogMs : cfg.reelTimeout
missed := 0, attempts := 0, visible := false
try {
while running && phase="REEL" {
Sleep -1
if !running || phase!="REEL"
break
now := PerfMs()
if now-started >= deadlineMs {
Timeout("Reel timeout",2000)
break
}
if now>=nextScan {
if !CheckWindow()
break
visible := ReelVisible()
missed := visible ? 0 : missed+1
nextScan := PerfMs()+cfg.reelScanInterval
if missed>=3 || (!visible && IdleVisible()) {
Enter("WAIT_IDLE","STOP gone; waiting for AUTO")
break
}
}
now := PerfMs()
if visible && now>=nextClick {
if !WinActive("ahk_id " game) {
Stop("Roblox lost focus")
break
}
nextClick := now+cfg.clickInterval
Pulse()
attempts += 1
} else {
DllCall("Sleep","UInt",1)
}
}
} finally {
MouseUp()
if timerRaised
DllCall("winmm\timeEndPeriod","UInt",1,"UInt")
elapsed := Max(1,PerfMs()-started)
WriteLog("Reel attempts=" attempts " | attempted CPS=" Round(attempts*1000/elapsed,1))
}
}
CompleteCycle() {
global cycleCount,oneCycle,calibrating,pending,profile,recoveryStreak,opts
cycleCount += 1
recoveryStreak := 0
if calibrating {
if !pending.auto || !pending.charge || !pending.stop {
Stop("Calibration incomplete; old profile not overwritten.")
return
}
saved := SaveProfile(pending)
profile := pending
Stop(saved ? "CALIBRATION SAVED! Press F8 for continuous mode." : "Calibration complete, but saving failed.")
return
}
if oneCycle {
Stop("Single cycle finished")
return
}
WriteLog("Cycle " cycleCount " complete")
if opts.recastMs > 0
Enter("RECAST","Waiting for configured recast delay")
else
BeginCast()
}
Tick() {
global running
if !running || !CheckWindow()
return
try Step()
catch as err {
if running
Timeout("Error: " err.Message,2000,true)
}
}
Step() {
global cfg,phase,phaseSince,stable,running,calibrating,pending,plannedEarly,opts
global chargeCapSeen,chargeRetries,chargeRetryAt,cx,cy,cw,ch,aimX,aimY,slowestBite,biteRetry
elapsed := A_TickCount-phaseSince
if KeepAlive() && phase!="RECOVER" && phase!="REEL" && elapsed>=cfg.watchdogMs {
Recover("No state progress for " Round(cfg.watchdogMs/1000) "s (" phase ")")
return
}
switch phase {
case "RECOVER":
RecoveryStep()
case "READY":
if calibrating && !pending.auto && CanSearch() {
p := FindButton("AUTO")
if !running
return
if p {
pending.auto := p
WriteLog("Learned AUTO: x=" p.x " y=" p.y " w=" p.w " h=" p.h)
}
}
if KeepAlive() && ReelVisible() {
Enter("REEL","Existing fishing UI detected.")
return
}
if IdleVisible() {
stable += 1
if stable>=2 && elapsed>=100
BeginCast()
} else {
stable := 0
if calibrating && pending.auto && elapsed>400 && CanSearch(200)
pending.auto := false
}
if phase="READY" && !KeepAlive() && elapsed>cfg.idleTimeout
Stop("AUTO not detected. Equip rod, disable game AUTO, press F5.")
case "RECAST":
if elapsed>=opts.recastMs && IdleVisible() && !ReelVisible()
BeginCast()
case "CHARGE":
if chargeRetryAt {
if A_TickCount<chargeRetryAt
return
chargeRetryAt := 0
if ReelVisible() {
Enter("REEL","Fishing UI detected while retrying cast.")
return
}
if !IdleVisible() {
Enter("READY","AUTO hidden; waiting before retry.")
return
}
Critical "On"
try {
if !running
return
MouseMove cx+Round(cw*aimX),cy+Round(ch*aimY),0
MouseDown()
phaseSince := A_TickCount
chargeCapSeen := false
} finally {
Critical "Off"
}
return
}
if elapsed>60 {
if calibrating && !pending.charge && CanSearch(35) {
p := FindCharge()
if !running
return
if p {
pending.charge := p
WriteLog("Learned charge cap: x=" p.x " y=" p.cap " width=" p.w " scale=" p.scale)
}
}
if !chargeCapSeen && pending.charge && CapNear(pending.charge)
chargeCapSeen := true
if (calibrating || elapsed>=cfg.chargeMinMs) && ChargeReady(pending.charge) {
Enter("RELEASE","Charge detected; release in " cfg.releaseDelay "ms")
if calibrating
MeasureBar(pending.charge)
} else if plannedEarly && UnderchargeReady(pending.charge) {
ReleaseCast(true)
} else if calibrating && pending.charge && elapsed>250 && !CapNear(pending.charge) {
pending.charge := false
} else if KeepAlive() && !calibrating && pending.charge && !chargeCapSeen && elapsed>=cfg.chargeRetryMs {
if chargeRetries<cfg.chargeMaxRetries {
MouseUp()
chargeRetries += 1
chargeRetryAt := A_TickCount+30
WriteLog("CHARGE retry #" chargeRetries " (animation or blocked cast)")
} else {
Timeout("Charge bar not detected (animation or blocked cast)",0)
}
return
}
}
if phase="CHARGE" && elapsed>cfg.chargeTimeout
Timeout("Charge bar not detected (animation or blocked cast)",0)
case "RELEASE":
if elapsed>=cfg.releaseDelay
ReleaseCast()
case "WAIT_BITE":
if calibrating && !pending.stop && CanSearch(70) {
p := FindButton("STOP")
if !running
return
if p {
pending.stop := p
WriteLog("Learned STOP: x=" p.x " y=" p.y " w=" p.w " h=" p.h)
}
}
if ReelVisible() {
stable += 1
if stable>=2 {
slowestBite := Max(slowestBite,elapsed), biteRetry := false
Enter("REEL","Reeling...")
}
} else {
stable := 0
if calibrating && pending.stop && CanSearch(200)
pending.stop := false
}
if phase="WAIT_BITE" && KeepAlive() && elapsed>=BiteLimit() {
biteRetry := true
Recover("No bite after " Round(elapsed/1000) "s; recasting")
return
}
if phase="WAIT_BITE" && !KeepAlive() && elapsed>cfg.biteTimeout
Stop("STOP not detected within 30s. Press F5 to retry.")
case "REEL":
FastReel()
case "WAIT_IDLE":
if IdleVisible() && !ReelVisible() {
stable += 1
if stable>=2
CompleteCycle()
} else {
stable := 0
}
if phase="WAIT_IDLE" && !KeepAlive() && elapsed>cfg.watchdogMs
Stop("AUTO did not return within 60s; single cycle ended.")
}
}
Diagnostics() {
global running,profile,pending,cfg,phase,cw,ch,dpi,phaseSince,recoveryCount,opts
if !running {
if !FocusGame()
return
profile := LoadProfile()
pending := profile
ApplyOptions()
}
msg := cw "x" ch " DPI=" dpi " | " phase " | delay=" cfg.releaseDelay "ms"
if running
msg .= " | phase age=" Round((A_TickCount-phaseSince)/1000,1) "s | recoveries=" recoveryCount
if !pending
msg .= " | NO PROFILE: press F5"
else {
try msg .= " | AUTO=" IdleVisible() " STOP=" ReelVisible() " CHARGE=" ChargeReady(pending.charge)
catch
msg .= " | pixel capture unavailable"
msg .= " | learned A/C/S=" (!!pending.auto) "/" (!!pending.charge) "/" (!!pending.stop)
}
Notice(msg)
WriteLog(msg)
}
ShowProbe() {
global running,profile,cx,cy
if running {
Notice("Stop with F9 before showing markers.")
return
}
if !FocusGame()
return
profile := LoadProfile()
if !profile {
Notice("No display profile yet; press F5.")
return
}
a := profile.auto, p := profile.charge, b := profile.stop
ToolTip "AUTO > (" Round(a.x) "," Round(a.y) ")",cx+Round(a.x+a.w/2+8),cy+Round(a.y),2
ToolTip "CHARGE > (" Round(p.x) "," Round(p.cap+12*p.scale) ")",cx+Round(p.x+12),cy+Round(p.cap+12*p.scale),3
ToolTip "STOP > (" Round(b.x) "," Round(b.y) ")",cx+Round(b.x+b.w/2+8),cy+Round(b.y),4
SetTimer ClearProbe,-3500
}
ClearProbe() {
ToolTip(,,,2)
ToolTip(,,,3)
ToolTip(,,,4)
}
MigrateProfiles() {
global profileDir, appDataRoot
marker := profileDir "\migration-done.txt"
if FileExist(marker)
return
source := appDataRoot "\FishItPixelV7"
try {
Loop Files source "\*.ini", "F" {
if RegExMatch(A_LoopFileName, "^\d+x\d+-dpi\d+\.ini$") && !FileExist(profileDir "\" A_LoopFileName)
FileCopy A_LoopFileFullPath, profileDir "\" A_LoopFileName
}
FileAppend "V7 import checked", marker, "UTF-8"
} catch as err {
WriteLog("Profile import: " err.Message)
}
}
ReadOption(key, fallback, lo, hi) {
global settingsPath
try return Max(lo, Min(hi, Integer(IniRead(settingsPath,"Macro",key,fallback))))
catch
return fallback
}
LoadOptions() {
global opts, cfg
opts.vary := ReadOption("RateControl",0,0,1)
opts.missRate := ReadOption("EarlyPer100",5,0,100)
opts.overrideDelay := ReadOption("OverrideDelay",0,0,1)
opts.releaseDelay := ReadOption("ReleaseDelayMs",70,0,300)
opts.clickMs := ReadOption("ClickIntervalMs",10,4,1000)
opts.watchdogSec := ReadOption("WatchdogSeconds",60,30,600)
opts.recastMs := ReadOption("RecastDelayMs",0,0,5000)
opts.keepPanel := ReadOption("KeepDashboardVisible",1,0,1)
cfg.clickInterval := opts.clickMs
cfg.watchdogMs := opts.watchdogSec*1000
}
SaveOptions() {
global opts, settingsPath
try {
for key, value in Map("RateControl",Integer(opts.vary),"EarlyPer100",opts.missRate,
"OverrideDelay",Integer(opts.overrideDelay),"ReleaseDelayMs",opts.releaseDelay,
"ClickIntervalMs",opts.clickMs,"WatchdogSeconds",opts.watchdogSec,"RecastDelayMs",opts.recastMs,
"KeepDashboardVisible",Integer(opts.keepPanel))
IniWrite value,settingsPath,"Macro",key
return true
} catch as err {
WriteLog("GUI settings save: " err.Message)
return false
}
}
ApplyOptions() {
global cfg, opts
cfg.releaseDelay := opts.overrideDelay ? opts.releaseDelay : ReadDelay()
cfg.clickInterval := opts.clickMs
cfg.watchdogMs := opts.watchdogSec*1000
}
ResetCastPlan() {
global castPlan, plannedEarly, plannedSlot, castCount, earlyAttempts, selectedCount
castPlan := [], plannedEarly := false, plannedSlot := false
castCount := 0, earlyAttempts := 0, selectedCount := 0
}
BuildCastPlan(n) {
deck := []
Loop 100
deck.Push(A_Index<=n)
i := deck.Length
while i>1 {
j := Random(1,i)
swap := deck[i], deck[i] := deck[j], deck[j] := swap
i -= 1
}
return deck
}
PrepareCastPlan() {
global opts, castPlan, plannedEarly, plannedSlot
plannedEarly := false, plannedSlot := false
if !KeepAlive() || !opts.vary
return
if !castPlan.Length
castPlan := BuildCastPlan(opts.missRate)
plannedSlot := true
plannedEarly := castPlan[1]
}
UnderchargeReady(p) {
if !p || !CapNear(p)
return false
for dx in [0,-.16,.16] {
x := p.x+p.w*dx
if Green(ColorAt(x,p.cap+92*p.scale))
&& Green(ColorAt(x,p.cap+130*p.scale))
&& Green(ColorAt(x,p.cap+160*p.scale))
&& !BrightTop(ColorAt(x,p.cap+12*p.scale))
&& !Green(ColorAt(x,p.cap+30*p.scale))
return true
}
return false
}
BuildPanel() {
global panel, ui, panelVisible
panel := Gui("+AlwaysOnTop +MinSize448x640", "Fish It Pixel V" APP_VERSION " - Dashboard")
panel.BackColor := "F6F8FB"
panel.MarginX := 14, panel.MarginY := 12
panel.SetFont("s17 bold c172D44", "Segoe UI")
panel.AddText("x16 y10 w300 h30", "Fish It Macro")
panel.SetFont("s10 bold c66788A", "Segoe UI")
panel.AddText("x336 y17 w96 h22 Right", "V" APP_VERSION "  PIXEL")
panel.SetFont("s10 norm c495D70", "Segoe UI")
ui.state := panel.AddText("x16 y43 w416 h20", "STANDBY  |  Waiting for Roblox")
ui.res := panel.AddText("x16 y64 w416 h19", "Resolution: not detected")
panel.AddText("x16 y86 w416 h1 0x10")
panel.SetFont("s10 bold c172D44", "Segoe UI")
panel.AddText("x16 y94 w416 h20", "Control Panel")
panel.SetFont("s10 norm c202F3D", "Segoe UI")
ui.start := panel.AddButton("x16 y117 w204 h34", "Start Macro  (F8)")
ui.start.OnEvent("Click", (*) => QueueStart(false,false))
ui.stop := panel.AddButton("x228 y117 w204 h34", "Stop  (F9)")
ui.stop.OnEvent("Click", (*) => Stop("Stopped from GUI"))
ui.cal := panel.AddButton("x16 y157 w204 h28", "Auto Calibration  (F5)")
ui.cal.OnEvent("Click", (*) => QueueStart(true,true))
ui.test := panel.AddButton("x228 y157 w204 h28", "Test Cycle  (F7)")
ui.test.OnEvent("Click", (*) => QueueStart(true,false))
ui.keep := panel.AddCheckbox("x16 y191 w416 h22", "Keep dashboard visible while fishing")
panel.SetFont("s9 norm c5C6C7B", "Segoe UI")
ui.placement := panel.AddText("x16 y216 w416 h30", "Dashboard auto-docks outside the probes or on a second monitor.")
panel.AddText("x16 y249 w416 h1 0x10")
panel.SetFont("s10 bold c172D44", "Segoe UI")
panel.AddText("x16 y257 w416 h20", "Trade Requests")
panel.SetFont("s10 norm c202F3D", "Segoe UI")
ui.tradeOn := panel.AddCheckbox("x16 y281 w416 h22", "Auto-decline trade requests  (Ctrl+F8)")
ui.tradeOn.OnEvent("Click", (*) => SetTrade(ui.tradeOn.Value))
ui.tradeLearn := panel.AddButton("x16 y307 w204 h28", "Learn Decline  (Ctrl+F9)")
ui.tradeLearn.OnEvent("Click", (*) => QueueLearn("Decline"))
ui.tradeLearnAcc := panel.AddButton("x228 y307 w204 h28", "Learn Accept  (optional)")
ui.tradeLearnAcc.OnEvent("Click", (*) => QueueLearn("Accept"))
panel.SetFont("s9 norm c5C6C7B", "Segoe UI")
panel.AddText("x16 y339 w416 h1 0x10")
panel.SetFont("s10 bold c172D44", "Segoe UI")
panel.AddText("x16 y347 w416 h20", "Perfect Rate Control")
panel.SetFont("s10 norm c202F3D", "Segoe UI")
ui.vary := panel.AddCheckbox("x16 y371 w302 h22", "Enable controlled cast variation")
ui.rate := panel.AddEdit("x354 y369 w60 Number Limit3")
panel.AddUpDown("Range0-100",5)
panel.SetFont("s9 norm c5C6C7B", "Segoe UI")
ui.rateLabel := panel.AddText("x16 y398 w416 h19", "Disabled: normal casting only")
ui.vary.OnEvent("Click", (*) => UpdateRateLabel())
ui.rate.OnEvent("Change", (*) => UpdateRateLabel())
panel.AddText("x16 y422 w416 h1 0x10")
panel.SetFont("s10 bold c172D44", "Segoe UI")
panel.AddText("x16 y430 w416 h20", "Fishing Settings")
panel.SetFont("s9 norm c202F3D", "Segoe UI")
ui.override := panel.AddCheckbox("x16 y453 w416 h20", "Override release delay (otherwise use calibrated profile)")
panel.AddText("x16 y479 w136 h20", "Release delay (ms)")
ui.delay := panel.AddEdit("x154 y476 w62 h23 Number Limit3")
panel.AddText("x228 y479 w125 h20", "Click interval (ms)")
ui.click := panel.AddEdit("x365 y476 w67 h23 Number Limit4")
panel.AddText("x16 y506 w136 h20", "Watchdog (sec)")
ui.watch := panel.AddEdit("x154 y503 w62 h23 Number Limit3")
panel.AddText("x228 y506 w128 h20", "Recast delay (ms)")
ui.recast := panel.AddEdit("x365 y503 w67 h23 Number Limit4")
panel.SetFont("s10 norm c202F3D", "Segoe UI")
ui.save := panel.AddButton("x16 y534 w145 h29", "Apply & Save")
ui.save.OnEvent("Click", (*) => SavePanelSettings(true))
ui.openLog := panel.AddButton("x168 y534 w130 h29", "Full Log (F10)")
ui.openLog.OnEvent("Click", (*) => OpenLog())
ui.quit := panel.AddButton("x305 y534 w127 h29", "Exit Macro")
ui.quit.OnEvent("Click", (*) => ExitApp())
panel.AddText("x16 y572 w416 h1 0x10")
panel.SetFont("s10 bold c172D44", "Segoe UI")
panel.AddText("x16 y580 w416 h20", "Session Statistics")
panel.SetFont("s9 norm c5C6C7B", "Segoe UI")
panel.AddText("x16 y604 w124 h17 Center", "Casts released")
panel.AddText("x162 y604 w124 h17 Center", "Cycles completed")
panel.AddText("x308 y604 w124 h17 Center", "Recoveries")
panel.SetFont("s18 bold c18334B", "Segoe UI")
ui.casts := panel.AddText("x16 y622 w124 h32 Center", "0")
ui.cycles := panel.AddText("x162 y622 w124 h32 Center", "0")
ui.recoveries := panel.AddText("x308 y622 w124 h32 Center", "0")
panel.SetFont("s9 norm c5C6C7B", "Segoe UI")
ui.stats := panel.AddText("x16 y656 w416 h19", "Early selected: 0 | Early attempts: 0")
panel.AddText("x16 y681 w416 h1 0x10")
panel.SetFont("s10 bold c172D44", "Segoe UI")
panel.AddText("x16 y689 w285 h20", "Activity Log")
panel.SetFont("s9 norm c5C6C7B", "Segoe UI")
panel.AddText("x302 y691 w130 h20 Right", "Newest first (180)")
panel.SetFont("s9 norm c15334D", "Consolas")
ui.log := panel.AddEdit("x16 y713 w416 h132 ReadOnly -Wrap +VScroll +HScroll", "")
panel.SetFont("s9 norm c495D70", "Segoe UI")
ui.help := panel.AddText("x16 y852 w416 h34", "F1: dashboard | F9: emergency stop | Ctrl+F8: auto-decline trade | Ctrl+F9: learn Decline | Ctrl+Shift+F9: learn Accept. GUI buttons give 4 seconds to focus Roblox.")
panel.OnEvent("Close", (*) => HidePanel())
panel.OnEvent("Escape", (*) => HidePanel())
SyncPanel()
ShowPanel()
}
SyncPanel() {
global ui, opts
if !ui.HasOwnProp("vary")
return
ui.vary.Value := opts.vary
ui.rate.Value := opts.missRate
ui.override.Value := opts.overrideDelay
ui.delay.Value := opts.releaseDelay
ui.click.Value := opts.clickMs
ui.watch.Value := opts.watchdogSec
ui.recast.Value := opts.recastMs
ui.keep.Value := opts.keepPanel
UpdateRateLabel()
}
UpdateRateLabel() {
global ui
if !ui.HasOwnProp("rateLabel")
return
try {
n := Max(0,Min(100,Integer(ui.rate.Value)))
ui.rateLabel.Text := ui.vary.Value ? "Target: " (100-n) " normal / " n " early attempts per 100" : "Disabled: normal casting only"
} catch {
ui.rateLabel.Text := "Enter a whole number from 0 to 100."
}
}
CheckedNumber(control, label, lo, hi) {
if !RegExMatch(control.Value,"^\d+$")
throw ValueError(label ": enter a whole number.")
n := Integer(control.Value)
if n<lo || n>hi
throw ValueError(label ": allowed range " lo "-" hi ".")
return n
}
SavePanelSettings(showMessage := false) {
global ui, opts, running
if running {
MsgBox "Stop with F9 before editing settings."
return false
}
try {
newOpts := {vary:ui.vary.Value, missRate:CheckedNumber(ui.rate,"Early attempts",0,100),
overrideDelay:ui.override.Value, releaseDelay:CheckedNumber(ui.delay,"Release delay",0,300),
clickMs:CheckedNumber(ui.click,"Click interval",4,1000),
watchdogSec:CheckedNumber(ui.watch,"Watchdog",30,600),
recastMs:CheckedNumber(ui.recast,"Recast delay",0,5000), keepPanel:ui.keep.Value}
opts := newOpts
if !SaveOptions() {
MsgBox "Settings could not be saved. Check the log."
return false
}
if showMessage {
Notice("Settings saved. Focus Roblox and press F8.")
WriteLog("Settings saved")
RefreshPanel()
}
return true
} catch as err {
MsgBox err.Message, "Invalid setting", "Icon!"
return false
}
}
SetPanelRunning(active) {
global ui
if !ui.HasOwnProp("start")
return
for key in ["start","cal","test","keep","vary","rate","override","delay","click","watch","recast","save","openLog","quit"] {
control := ui.%key%
control.Enabled := !active
}
}
SetText(control, value) {
if control.Text != value
control.Text := value
}
RefreshPanelSafe() {
try RefreshPanel()
}
RefreshPanel() {
global trade, ui, phase, cycleCount, recoveryCount, castCount, earlyAttempts, selectedCount, cw, ch, dpi
global panelVisible, running, logQueue, logRevision, shownLogRevision, lastNotice, panelMode, startQueued
if !panelVisible || !ui.HasOwnProp("state")
return
stateText := running ? "RUNNING  |  " phase : (startQueued ? "STARTING  |  Focus Roblox" : "STANDBY")
if ui.state.Text!=stateText {
ui.state.Text := stateText
ui.state.SetFont(running ? "c087F5B bold" : "c495D70 norm")
}
SetText(ui.res,cw ? "Resolution: " cw " x " ch "   |   DPI " dpi "   |   Pixel detection" : "Resolution: not detected   |   Pixel detection")
SetText(ui.placement,running ? panelMode "  |  Roblox must remain focused." : "Panel auto-docks outside Roblox or within its far-left safe strip.")
SetText(ui.casts,String(castCount))
SetText(ui.cycles,String(cycleCount))
SetText(ui.recoveries,String(recoveryCount))
SetText(ui.stats,"Early selected: " selectedCount "  |  Early attempts: " earlyAttempts "  |  Trades declined: " trade.declined)
SetText(ui.help,lastNotice)
if shownLogRevision!=logRevision {
revision := logRevision
text := "", snapshot := logQueue.Clone()
Loop snapshot.Length
text .= snapshot[snapshot.Length-A_Index+1] "`r`n"
ui.log.Value := text
SendMessage(0xB1,0,0,,"ahk_id " ui.log.Hwnd)
SendMessage(0xB7,0,0,,"ahk_id " ui.log.Hwnd)
shownLogRevision := revision
}
}
RectsOverlap(x,y,w,h,a,b,c,d) {
return x<a+c && x+w>a && y<b+d && y+h>b
}
PanelFits(x,y,w,h,outsideOnly:=false) {
global cx,cy,cw,ch,aimX,aimY,pending,profile
if !RectsOverlap(x,y,w,h,cx,cy,cw,ch)
return true
if outsideOnly
return false
safeRight := cx+Min(cw*.22-18,cw*.20-ch*.025-18,cw/2-.18*ch-18)
known := pending ? pending : profile
if known {
for p in [known.auto,known.stop] {
if p
safeRight := Min(safeRight,cx+p.x-p.w*.56-18)
}
if known.charge
safeRight := Min(safeRight,cx+known.charge.x-known.charge.w-18)
}
if Min(x+w,cx+cw)>safeRight
return false
if cw && ch && RectsOverlap(x,y,w,h,cx+Round(cw*aimX)-12,cy+Round(ch*aimY)-12,25,25)
return false
return true
}
PanelRect() {
global panel
if !panel || !DllCall("user32\IsWindowVisible","Ptr",panel.Hwnd,"Int")
return false
if WinGetMinMax("ahk_id " panel.Hwnd)=-1
return false
WinGetPos &x,&y,&w,&h,"ahk_id " panel.Hwnd
return {x:x,y:y,w:w,h:h}
}
TryDock(x,y) {
global panel
if !DllCall("user32\SetWindowPos","Ptr",panel.Hwnd,"Ptr",-1,"Int",Round(x),"Int",Round(y),
"Int",0,"Int",0,"UInt",0x0011,"Int")
return false
return PanelRect()
}
FindDockSpot(box, outsideOnly) {
global cx,cy,cw,ch
Loop MonitorGetCount() {
MonitorGetWorkArea(A_Index,&l,&t,&r,&b)
if box.w>r-l || box.h>b-t
continue
candidates := [[l,t],[r-box.w,t],[l,b-box.h],[r-box.w,b-box.h],
[cx-box.w-8,t],[cx+cw+8,t],[l,cy-box.h-8],[l,cy+ch+8]]
for c in candidates {
x := Max(l,Min(r-box.w,c[1])), y := Max(t,Min(b-box.h,c[2]))
if PanelFits(x,y,box.w,box.h,outsideOnly)
return {x:x,y:y}
}
}
return false
}
PlaceDashboard() {
global panel, panelVisible, panelMode, cx,cy,cw,ch
panel.Show("NA")
panelVisible := true
box := PanelRect()
if !box
return false
if PanelFits(box.x,box.y,box.w,box.h,true) {
panelMode := "Separate dashboard"
return true
}
for outsideOnly in [true,false] {
if !outsideOnly && PanelFits(box.x,box.y,box.w,box.h,false) {
panelMode := "Safe left overlay"
return true
}
spot := FindDockSpot(box,outsideOnly)
if !spot
continue
moved := TryDock(spot.x,spot.y)
if moved && PanelFits(moved.x,moved.y,moved.w,moved.h,outsideOnly) {
panelMode := outsideOnly ? "Separate dashboard" : "Safe left overlay"
return true
}
if moved
box := moved
}
return false
}
PreparePanelForRun() {
global opts, panelMode, lastPanelCheck, game
lastPanelCheck := 0
if !opts.keepPanel {
panelMode := "Hidden by user setting"
HidePanel()
return true
}
try {
if PlaceDashboard() && WinActive("ahk_id " game) {
WriteLog("Dashboard: " panelMode)
return true
}
} catch as err {
WriteLog("Dashboard placement error: " err.Message)
}
Notice("No safe panel space. Resize Roblox, use another monitor, or uncheck Keep dashboard visible.")
WriteLog("START BLOCKED: no safe dashboard placement or Roblox lost focus")
ShowPanel()
return false
}
CheckPanelPosition() {
global opts, panelVisible, lastPanelCheck
if !opts.keepPanel || !panelVisible
return true
if A_TickCount-lastPanelCheck<150
return true
lastPanelCheck := A_TickCount
try {
box := PanelRect()
return !box || PanelFits(box.x,box.y,box.w,box.h)
} catch {
return false
}
}
ShowPanel() {
global panel, panelVisible, running, opts, game
if running {
if opts.keepPanel {
try {
if PlaceDashboard() && WinActive("ahk_id " game) {
RefreshPanelSafe()
return
}
}
Stop("Could not show dashboard safely")
} else {
Stop("Stopped to show hidden dashboard")
}
}
CancelQueued()
panel.Show("AutoSize")
panelVisible := true
RefreshPanel()
}
HidePanel() {
global panel, panelVisible
if panel
panel.Hide()
panelVisible := false
}
QueueStart(single, forceCal) {
global startQueued, queueSingle, queueCal, opts
if !SavePanelSettings()
return
CancelQueued()
queueSingle := single, queueCal := forceCal, startQueued := true
if !opts.keepPanel
HidePanel()
Notice("Starting in 4 seconds. Focus Roblox and point at open water. F9 cancels.")
WriteLog("Start queued: focus Roblox within 4s")
SetTimer RunQueued,-4000
}
CancelQueued() {
global startQueued
SetTimer RunQueued,0
startQueued := false
}
RunQueued() {
global startQueued, queueSingle, queueCal, running
if !startQueued
return
startQueued := false
Start(queueSingle,queueCal)
if !running
ShowPanel()
}
TradeOffsets() {
offs := []
for dy in [-6,0,6]
for dx in [-20,-10,0,10,20]
offs.Push([dx,dy])
return offs
}
TradePath() {
global profileDir, cw, ch, dpi
return profileDir "\trade-" cw "x" ch "-dpi" dpi ".ini"
}
LoadTrade() {
global trade, settingsPath, ui
try trade.on := Integer(IniRead(settingsPath,"Trade","AutoDecline","0")) = 1
if ui.HasOwnProp("tradeOn")
ui.tradeOn.Value := trade.on
}
ToggleTrade() {
global trade
SetTrade(!trade.on)
}
QueueLearn(section) {
Notice("Focus Roblox and hover the " section " button: learning in 4 seconds.")
SetTimer LearnButton.Bind(section),-4000
}
SetTrade(on) {
global trade, settingsPath, ui
trade.on := !!on
if ui.HasOwnProp("tradeOn")
ui.tradeOn.Value := trade.on
try IniWrite Integer(trade.on),settingsPath,"Trade","AutoDecline"
Notice("Auto-decline trade: " (trade.on ? "ON. Learn the Decline button once with Ctrl+F9." : "OFF"))
WriteLog("Auto-decline trade " (trade.on ? "ON" : "OFF"))
}
LoadTradeButton() {
global trade, cw, ch, dpi
key := cw "x" ch "-" dpi
if trade.btn && trade.key = key
return true
trade.key := key
trade.btn := ReadTradeBtn("Decline")
trade.acc := ReadTradeBtn("Accept")
return !!trade.btn
}
ReadTradeBtn(section) {
path := TradePath()
try {
cols := []
Loop 15
cols.Push(Integer(IniRead(path,section,"C" A_Index)))
return {x:Integer(IniRead(path,section,"X")), y:Integer(IniRead(path,section,"Y")), cols:cols, offs:TradeOffsets()}
} catch {
return false
}
}
LearnDecline() {
LearnButton("Decline")
}
LearnAccept() {
LearnButton("Accept")
}
LearnButton(section) {
global trade, cx, cy, cw, ch
if !FocusGame()
return
MouseGetPos &mx,&my
px := mx-cx, py := my-cy
if px < 30 || py < 10 || px > cw-30 || py > ch-10 {
Notice("Hover the " section " button on a trade popup first.")
return
}
s := Capture(px-20,py-6,px+20,py+6)
offs := TradeOffsets(), path := TradePath()
try {
IniWrite px,path,section,"X"
IniWrite py,path,section,"Y"
for i,o in offs
IniWrite At(s,px+o[1],py+o[2]),path,section,"C" i
} catch as err {
Notice("Could not save " section " button: " err.Message)
return
}
trade.btn := false
LoadTradeButton()
Notice(section " button learned at " px "," py ". Ctrl+F8 toggles auto-decline.")
WriteLog("Learned trade " section " x=" px " y=" py " size=" cw "x" ch)
}
TradeMatch(b) {
s := Capture(b.x-20,b.y-6,b.x+20,b.y+6)
hit := 0
for i,o in b.offs {
c := At(s,b.x+o[1],b.y+o[2]), t := b.cols[i]
if Abs(((c>>16)&255)-((t>>16)&255)) <= 36 && Abs(((c>>8)&255)-((t>>8)&255)) <= 36 && Abs((c&255)-(t&255)) <= 36
hit += 1
}
return hit >= 13
}
TradeWatch() {
global trade, game, running
if !trade.on || A_TickCount < trade.cool
return
hwnd := WinExist("A")
if !IsRoblox(hwnd) {
trade.seen := 0
return
}
if running && hwnd != game
return
if !running
game := hwnd
try {
if !GetRect() || !LoadTradeButton()
return
if TradeMatch(trade.btn) && (!trade.acc || TradeMatch(trade.acc))
trade.seen += 1
else
trade.seen := 0
if trade.seen >= 2 {
trade.seen := 0
DeclineTrade(trade.btn)
}
} catch as err {
WriteLog("Trade watch: " err.Message)
}
}
DeclineTrade(b) {
global trade, cx, cy
Critical "On"
try {
MouseUp()
MouseGetPos &ox,&oy
MouseMove cx+b.x,cy+b.y,0
Sleep 40
Click
Sleep 40
MouseMove ox,oy,0
} finally {
Critical "Off"
}
trade.declined += 1
trade.cool := A_TickCount+2500
WriteLog("Trade request declined (#" trade.declined ")")
Notice("Trade request auto-declined (#" trade.declined ")")
if KeepAlive()
Recover("Trade popup declined",1000)
}
CheckUpdate() {
global APP_VERSION, UPDATE_REPO
me := A_ScriptFullPath
if !A_IsCompiled
return
try FileDelete me ".old"
; /updated stops a restart loop if a release was tagged newer than its own APP_VERSION.
if A_Args.Length && A_Args[1]="/updated"
return
try {
req := ComObject("WinHttp.WinHttpRequest.5.1")
req.SetTimeouts(3000,3000,3000,5000)
req.Open("GET","https://api.github.com/repos/" UPDATE_REPO "/releases/latest")
req.SetRequestHeader("User-Agent","fish-it-macro")
req.Send()
if req.Status!=200
throw Error("HTTP " req.Status)
rel := ParseRelease(req.ResponseText)
if VerCompare(rel.version,APP_VERSION)<=0
return
Notice("Updating to V" rel.version "...")
Download "https://github.com/" UPDATE_REPO "/releases/download/v" rel.version "/fishit_autodecline.exe", me ".new"
if FileGetSize(me ".new")!=rel.size
throw Error("incomplete download")
FileMove me, me ".old", 1
try FileMove me ".new", me
catch as err {
FileMove me ".old", me
throw err
}
WriteLog("Updated V" APP_VERSION " to V" rel.version)
Run Chr(34) me Chr(34) " /updated"
ExitApp
} catch as err {
WriteLog("Update check failed, using V" APP_VERSION ": " err.Message)
}
}
ParseRelease(json) {
if !RegExMatch(json,'"tag_name"\s*:\s*"v(\d+(?:\.\d+)+)"',&tag) || !RegExMatch(json,'"size"\s*:\s*(\d+)',&size)
throw Error("unexpected release data")
return {version:tag[1], size:Integer(size[1])}
}
SelfTest() {
global cfg, slowestBite, biteRetry
rel := ParseRelease('{"tag_name": "v8.10.0","assets":[{"size":915456}]}')
ok := rel.size=915456 && VerCompare(rel.version,"8.9.1")>0 && VerCompare("8.2.0","8.2.0")=0
ok := ok && BiteLimit()=cfg.watchdogMs
slowestBite := 4640
ok := ok && BiteLimit()=cfg.biteMinWait
slowestBite := 9000
ok := ok && BiteLimit()=18000
biteRetry := true
ok := ok && BiteLimit()=cfg.watchdogMs
ExitApp !ok
}
