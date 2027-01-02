-- Plays whole runs like a person, to score classes. Studio only, never in the game itself.
-- Goes in ReplicatedFirst as a LocalScript named temphawk_Bot while testing; delete it after.
-- Results are in Player.temphawk_Log. See Drive.luau.
if not game:GetService("RunService"):IsStudio() then return end
local RS=game:GetService("RunService") local P=game.Players.LocalPlayer if P.Name~="hawkwonder" then return end
local C=P:WaitForChild("PlayerScripts"):WaitForChild("Controllers") local rs=game.ReplicatedStorage:WaitForChild("RunState") local horde=workspace:WaitForChild("Horde",60)
local Potion=require(C.PotionController) local Gun,Abil,Move,Horde=require(C.GunController),require(C.AbilityController),require(C.MovementController),require(C.HordeController)
local Remotes=require(game.ReplicatedStorage.Modules.Remotes) task.wait(3)
local pick,classR=Remotes.Get("PickRequest"),Remotes.Get("ClassRequest") local coins,load=0,nil
Remotes.Get("ProfileUpdated").OnClientEvent:Connect(function(x) coins=x.Currency.Coins end) Remotes.Get("LoadoutUpdated").OnClientEvent:Connect(function(l) load=l end)
local out=Instance.new("StringValue") out.Name="temphawk_Log" out.Parent=P
local rp=RaycastParams.new() rp.FilterDescendantsInstances={workspace:WaitForChild("World"),workspace.Terrain} rp.FilterType=Enum.RaycastFilterType.Include
local GOOD={Damage=1,FireRate=1,CritChance=1,CritDamage=1,Explode=1,Pierce=1,Health=1,Barrage=1,Ricochet=1,LongShot=1,Feast=1,LastBreath=1,Encore=1,CurtainCall=1,LongReach=1,Fervour=1,LastRound=1,Bounty=1,Devotion=1,Confluence=1,Reload=1,ThickBlood=1}
local function choose() local offer=load and load.Offer if not offer then return end local best,most=nil,-1 for i,c in ipairs(offer) do local v=({Evolve=10,Swap=6,Gun=8,Mark=7,Power=6.5,Pact=3,Upgrade=3})[c.Kind] or 1 if c.Kind=="Upgrade" and GOOD[c.Id] then v=6 end v+=math.random()*2.5 if v>most then best,most=i,v end end if best then pick:FireServer(best) end end
local W=require(game.ReplicatedStorage.Config.WaveConfig) local WARD=W.WardPosition local safe,post={}, {}
for _,rt in W.Routes do if not rt.Exact then for i,q in rt.Points do if i>6 then local v=Vector3.new(q.X,0,q.Y) safe[#safe+1]=v local d=((v-WARD)*Vector3.new(1,0,1)).Magnitude if d>16 and d<60 then post[#post+1]=v end end end end end
local roofs=RaycastParams.new() roofs.FilterType=Enum.RaycastFilterType.Include roofs.FilterDescendantsInstances={workspace.World.Village:WaitForChild("Town"),workspace.World.Village:WaitForChild("Outbuildings")}
local function stand(c,v) local hit=workspace:Raycast(v+Vector3.new(0,60,0),Vector3.new(0,-120,0),rp) if hit then c:PivotTo(CFrame.new(hit.Position+Vector3.new(0,4,0))) end end
local guard=false
local function med(t) if #t==0 then return 0 end table.sort(t) return t[math.ceil(#t/2)] end
local target,aimAt,hold,way,till,wob,wobT=nil,0,false,Vector3.xAxis,0,Vector3.zero,0 local near,near3=nil,0 local crystal=nil local hookLook=nil local playing=false local look=Vector3.zAxis
local function root() local c=P.Character return c and c:FindFirstChild("HumanoidRootPart"),c and c:FindFirstChildOfClass("Humanoid"),c end
-- legs
RS:BindToRenderStep("temphawk_Run",Enum.RenderPriority.Character.Value+1,function() if not playing then return end local r,h=root() if not r or not h then return end local now=os.clock()
 if now>till then till=now+.5+math.random()*1.2 local a=math.random()*6.28 way=Vector3.new(math.cos(a),0,math.sin(a))
  if near then local d=(near-r.Position)*Vector3.new(1,0,1) local u=d.Magnitude>1 and d.Unit or way local side=Vector3.new(-u.Z,0,u.X)*(math.random()<.5 and 1 or -1) local melee=P:GetAttribute("temphawk_Class")=="Zealot"
   if melee then till=now+.25+math.random()*.35 way=(u+side*.25).Unit else way=(side+u*(d.Magnitude<22 and -.9 or d.Magnitude>50 and .8 or 0)).Unit end end
  if crystal and (not near or math.random()<.55 and P:GetAttribute('temphawk_Class')~='Zealot') then local d=(crystal-r.Position)*Vector3.new(1,0,1) if d.Magnitude>1 then way=d.Unit end end
  if guard then local d=(WARD-r.Position)*Vector3.new(1,0,1) if d.Magnitude>55 then way=d.Unit end end if math.random()<.35 then h.Jump=true end end h:Move(way) end)
-- eyes: turns at a hand's speed, and is never quite on it
RS:BindToRenderStep("temphawk_Look",Enum.RenderPriority.Camera.Value+2,function(dt) if not playing then return end local cam=workspace.CurrentCamera local now=os.clock()
 if now>wobT then wobT=now+.18 wob=Vector3.new(math.random()-.5,math.random()-.5,math.random()-.5) end
 local want=look if hookLook then want=hookLook elseif target then local p=Horde.CentreOf(target) if p then local d=p-cam.CFrame.Position want=(d.Unit+wob*.05).Unit end end
 local k=1-math.exp(-(now<aimAt and 3 or 13)*dt) look=(look:Lerp(want,k)) if look.Magnitude<.05 then look=want end look=look.Unit
 if math.abs(look.Y)>.98 then look=Vector3.new(look.X+.1,look.Y*.9,look.Z).Unit end cam.CFrame=CFrame.lookAt(cam.CFrame.Position,cam.CFrame.Position+look) end)
local function run() local cls=P:GetAttribute("temphawk_Class") local melee=cls=="Zealot" local w,ws,deaths,dead=rs:GetAttribute("Wave"),os.clock(),0,false local all,seen,ttk,big={}, {}, {}, {} local hpWas,hurt=100,0 local lastCastle,guardTill,travel,inSince,outs,rush=3000,0,nil,nil,0,0 local lastDrink,drunk=0,0 local lastPick,lastHook,lastTp,idle,uses=0,0,os.clock(),os.clock(),0 local c0=coins playing=true
while rs:GetAttribute("Phase")=="Wave" do task.wait(.07) local now=os.clock() local r,h,c=root()
 if h then if h.Health<hpWas then hurt+=hpWas-h.Health end hpWas=h.Health if h.Health<=0 and not dead then deaths+=1 dead=true elseif h.Health>0 then dead=false end end
 local live,list={}, {} for _,m in horde:GetChildren() do local b=m:IsA("Model") and m:FindFirstChild("Hitbox") if b and b.CanQuery then local id=m:GetAttribute("EnemyId") live[id]=b if r then list[#list+1]={id,b,(b.Position-r.Position).Magnitude,m.Name} end end end
 for id,s in seen do if not live[id] then seen[id]=nil local t=now-s[1] if t<30 then table.insert(s[2]:find("Goblin$") and ttk or big,t) end end end
 local ch=rs:GetAttribute("CastleHealth") if ch<lastCastle-1 then guardTill=now+8 end lastCastle=ch guard=now<guardTill
 if r and not dead then
 if workspace:Raycast(r.Position,Vector3.new(0,45,0),roofs) then inSince=inSince or now if now-inSince>.7 then inSince=nil outs+=1 local b,bd=nil,1e9 for _,v in safe do local d=((v-r.Position)*Vector3.new(1,0,1)).Magnitude if d<bd and d>6 then b,bd=v,d end end if b then stand(c,b) end end else inSince=nil end
 local wd=((WARD-r.Position)*Vector3.new(1,0,1)).Magnitude if guard and wd>110 then travel=travel or now+wd/34 if now>=travel and #post>0 then travel=nil rush+=1 stand(c,post[math.random(#post)]) end elseif not guard or wd<=110 then travel=nil end
 table.sort(list,function(a,b) return a[3]<b[3] end) near=list[1] and list[1][3]<90 and list[1][2].Position or nil
  local cam=workspace.CurrentCamera.CFrame.Position local cur=target and live[target] if cur and (workspace:Raycast(cam,cur.Position-cam,rp) or (cur.Position-cam).Magnitude>(melee and 60 or 170)) then cur=nil end
  if not cur then target=nil local best,most=nil,1e9 for i,e in ipairs(list) do if e[3]>(melee and 60 or 160) or i>35 then break end local ang=math.deg(math.acos(math.clamp((e[2].Position-cam).Unit:Dot(look),-1,1))) local v=e[3]+ang*(melee and .12 or .5)+(guard and math.min((e[2].Position-WARD).Magnitude,200)*.6 or 0) if v<most and not workspace:Raycast(cam,e[2].Position-cam,rp) then best,most=e,v end end
   if best then target=best[1] aimAt=now+.18+math.random()*.12 if not seen[best[1]] then seen[best[1]]={now,best[4]} end end end
  local crowd=0 for _,e in ipairs(list) do if e[3]<70 then crowd+=1 end end
  if target then idle=now end Gun.Hold(target~=nil and now>=aimAt)
  if cls=="Scout" then if now-lastHook>5 and (crowd>=5 or not target) then lastHook=now task.spawn(function() local f=(look*Vector3.new(1,0,1)) f=f.Magnitude>.1 and f.Unit or Vector3.zAxis local a=math.random()*2-1 local s=Vector3.new(-f.Z,0,f.X) hookLook=(f+s*a+Vector3.new(0,.45,0)).Unit task.wait(.28) Abil.Press(true) task.wait(.15) hookLook=nil task.wait(.7) Abil.Press(false) end) end
  elseif target and now>=aimAt and Abil.Wait()<=0 then local go=crowd>=6 or list[1][4]:find("King") or list[1][4]:find("Alpha") or list[1][4]:find("Bone") and crowd>=3
   if cls=="BloodKnight" then go=crowd>=8 and h.Health<h.MaxHealth*.55 or crowd>=14 elseif cls=="Jester" then go=go and load and #(load.Past or {})>=4 elseif cls=="Sheriff" then go=crowd>=4 end
   if go then uses+=1 Abil.Press(true) task.delay(.1,function() Abil.Press(false) end) end end
  crystal=nil local nd=45 local far,fd=nil,400 for _,x in workspace:GetChildren() do if x:IsA("BasePart") and x:GetAttribute("FullSize") then local d=(x.Position-r.Position).Magnitude if d<nd then crystal,nd=x.Position,d end if d<fd then far,fd=x.Position,d end end end
  local bo=rs.Boons:GetChildren()[1] if bo and (bo:GetAttribute("At")-r.Position).Magnitude<70 then crystal=bo:GetAttribute("At") end
  if guard and crystal and (crystal-WARD).Magnitude>60 then crystal=nil end if now-lastDrink>12.5 and h.Health<h.MaxHealth*(cls=='BloodKnight' and .2 or .45) then lastDrink=now drunk+=1 Potion.Drink(h.Health<h.MaxHealth*.22 and 2 or 1) end if now-lastPick>1.5 then lastPick=now choose() end
  if now-idle>2.5 and now-lastTp>3 and not guard then lastTp=now if far and fd>20 and fd<160 then c:PivotTo(CFrame.new(far+Vector3.new(0,3,0))) elseif list[1] then c:PivotTo(CFrame.new(list[math.min(#list,3)][2].Position+Vector3.new(0,4,0))) end end
 else Gun.Hold(false) target=nil end
 if rs:GetAttribute("Wave")~=w then all[#all+1]=("%d:%ds,c%d,d%d,hurt%d,f%d,p%d,o%d,r%d,g%.1f,b%.1f"):format(w,now-ws,rs:GetAttribute("CastleHealth"),deaths,hurt,uses,drunk,outs,rush,med(ttk),med(big)) hurt=0 ttk={} big={} w=rs:GetAttribute("Wave") ws=now rs:GetAttribute("Wave") P:SetAttribute("temphawk_Now",all[#all]) end
end playing=false Gun.Hold(false) target=nil out.Value..=("%s %s w%d lvl%s coins%d | %s\n"):format(rs:GetAttribute("Difficulty"),cls,w,tostring(rs:GetAttribute("Level")),coins-c0,table.concat(all," ")) end
task.spawn(function() while true do task.wait(1) local k=P:GetAttribute("temphawk_Class") if k and rs:GetAttribute("Phase")=="Lobby" then classR:FireServer(k) end end end)
while true do if rs:GetAttribute("Phase")=="Wave" and P:GetAttribute("temphawk_Class") then task.wait(.5) local ok,e=pcall(run) if not ok then playing=false out.Value..=tostring(e).."\n" end end task.wait(.3) end

