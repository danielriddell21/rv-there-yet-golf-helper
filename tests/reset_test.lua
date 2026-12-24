io.stdout:setvbuf("no")
-- F6 and automatic reset, with a stand-in for the game. Run from the project folder.
local MAIN="GolfBallReset/Scripts/main.lua"
package.path="GolfBallReset/Scripts/?.lua;"..package.path
local realprint,clock=print,100; os.clock=function() return clock end
local fails,n=0,0
local function obj(t,addr) t.IsValid=t.IsValid or function() return true end; t.GetAddress=function() return addr end; return t end
local function strict(t,who) return setmetatable(t,{__index=function(_,k) error("unexpected member "..who.."."..tostring(k)) end}) end
local function case(name,want,calls,edit,presses,auto)
  local logs,log={},{}
  local ps,other=obj({},1),obj({},2)
  local w={shot=true,flight=true,cup=false,last={X=10,Y=20,Z=3000},pos={X=50,Y=60,Z=-900},owner=ps,map="GolfLevel",localpc=true,ball=true}
  if edit then edit(w,other) end
  local ball; ball=strict(obj({OwningPlayerState=w.owner,CachedLocationBeforeHit=w.last,IsLocalHitInProgess=w.shot,GolfBallInFlight=w.flight,BallIsInCup=w.cup,
    K2_GetActorLocation=function() return w.pos end,
    EnableFlightCam=function(_,v) assert(v==false and ball.IsLocalHitInProgess==false); log[#log+1]="cam" end,
    SetBallLocationAndClearForces=function(_,v) if w.boom then error("boom") end; log[#log+1]="move:"..v.X..","..v.Y..","..v.Z end},3),"ball")
  local foreign=strict(obj({OwningPlayerState=other},4),"foreignball")
  local range=strict(obj({OwningPlayerState=obj({IsValid=function() return false end},0)},5),"rangeball")
  local pc=strict(obj({PlayerState=ps,IsLocalPlayerController=function() return w.localpc end,
    GetFullName=function() return "BP_FirstPersonPlayerController_C /Game/Ride/Maps/"..w.map.."."..w.map..":PersistentLevel.PC" end,
    Server_ResetBallAtLocation=function(_,b,v) assert(b==ball); log[#log+1]="rpc:"..v.X..","..v.Y..","..v.Z end},6),"pc")
  local remote=strict(obj({IsLocalPlayerController=function() return false end},7),"remotepc")
  FindAllOf=function(c) if c=="BP_FirstPersonPlayerController_C" then return {remote,pc} end
    if c=="BP_Interactable_GolfBall_C" then if w.none then return nil end; return w.ball and {range,foreign,ball} or {range,foreign} end error(c) end
  FindFirstOf=function() return nil end
  for _,m in ipairs{"game","ball_reset","score_file","round_restore"} do package.loaded[m]=nil end
  Key={F6=1,F7=2}; local press; local ingame=false
  RegisterKeyBind=function(k,f) if k==1 then press=f end end
  ExecuteInGameThread=function(f) ingame=true; f() end
  local tick; LoopAsync=function(ms,f) assert(ms==2000); tick=f end
  print=function(s) logs[#logs+1]=s end
  dofile(MAIN); if auto then for _=1,auto do assert(tick()==false) end else for _,dt in ipairs(presses or {0}) do clock=clock+dt; press() end end; print=realprint; clock=clock+50
  local got,all=table.concat(log," "),table.concat(logs)
  n=n+1; local ok=ingame and got==calls and all:find(want,1,true) and not (auto and calls=="" and want=="loaded" and #logs~=1)
  if not ok then fails=fails+1 end
  print((ok and "PASS " or "FAIL ")..name..(ok and "" or "\n  calls="..got.."\n"..all))
end
local R="cam move:10,20,3000 rpc:10,20,3000"
case("fallen, shot active","reset: ball sent back",R)
case("fell 100 m+, shot flag off","reset: ball sent back",R,function(w) w.shot=false; w.pos.Z=-7000 end)
case("resting 35 m downhill","refused: ball isn't in flight","",function(w) w.shot=false; w.last.Z=5900; w.pos.Z=2360 end)
case("in cup","refused: ball is in the cup","",function(w) w.cup=true end)
case("no stored location","refused: no last hit","",function(w) w.last={X=0,Y=0,Z=0} end)
case("other map","refused: not in Golf Heaven","",function(w) w.map="JungleLevel" end)
case("no local player","refused: no local player","",function(w) w.localpc=false end)
case("only other players' balls","refused: you have no ball","",function(w) w.ball=false end)
case("no balls at all","refused: you have no ball","",function(w) w.none=true end)
case("own ball is someone else's","refused: you have no ball","",function(w,o) w.owner=o end)
case("double press","too soon, ignored",R,nil,{0,0.3})
case("two presses 2 s apart","reset: ball sent back",R.." "..R,function(w) w.pos.Z=-9000 end,{0,2})
case("error is caught and logged","error: ","cam",function(w) w.boom=true end)
local deep=function(w) w.pos.Z=-17000 end
case("auto: 200 m down, resets once over 3 ticks","automatic reset: ball sent back",R,deep,nil,3)
case("auto: 199 m down, silent","loaded","",function(w) w.pos.Z=-16900 end,nil,2)
case("auto: normal shot, silent","loaded","",function(w) w.pos.Z=2000 end,nil,2)
case("auto: no active shot, silent","loaded","",function(w) deep(w); w.shot=false end,nil,2)
case("auto: other map, silent","loaded","",function(w) deep(w); w.map="JungleLevel" end,nil,2)
case("auto: only friends' balls, silent","loaded","",function(w) deep(w); w.ball=false end,nil,2)
case("auto: in cup, silent","loaded","",function(w) deep(w); w.cup=true end,nil,1)
case("auto: no stored location, silent","loaded","",function(w) w.last={X=0,Y=0,Z=0}; w.pos.Z=-30000 end,nil,2)
case("auto: error logged","automatic check error: ","cam",function(w) deep(w); w.boom=true end,nil,3)
print(n-fails.."/"..n.." passed"); if fails>0 then error("failures") end
