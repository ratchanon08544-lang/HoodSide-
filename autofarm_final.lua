if not game:IsLoaded() then game.Loaded:Wait() end
local function S(n) return game:GetService(n) end
local PFS,RunService,VIM,PPS,RS = S"PathfindingService",S"RunService",S"VirtualInputManager",S"ProximityPromptService",S"ReplicatedStorage"
local player,C,V3 = S"Players".LocalPlayer,Color3.fromRGB,Vector3.new
local CFG = { WalkSpeed=24, ArriveDist=3.4, WpDist=4.2, DotSpacing=4.5, PathShowDelay=0.6, RespawnDelay=1.2, PinkColor=C(0,0,0),
	Box2Cd=0.25, DropCd=0.25, DropMin=1.2, DropGone=0.35, DropDone=0.05, DropMax=6, DepAmt=200, BankTh=200, NoMoneyTimeout=60, AtmPos=V3(-318.6,12.6,-83.7),
	Dollies={{name="Basic dolly",key="diablito",price=1500,counter=3,pos=V3(-319.7,12.9,-129.8),match={"basicdolly","diablito"},on=true}}, LvBoxes={{45,5},{30,4},{15,3},{5,2},{1,1}}, JobHolds=2, JobHoldsFirst=1,
	JobPos=V3(60.5,12.3,-216.2), BankPos1=V3(65.9,12,-233.6), BankPos2=V3(58.8,12,-153.7), Box1Pos=V3(82.6,12.3,-212.9), Box2Pos=V3(98.8,12.4,-213.7),
	CarryModes = {{name="มือถือกล่อง",pos="Box1Pos",count=1},{name="รถเข็นกล่อง",pos="Box1Pos"},{name="รถเข็นลัง",pos="Box2Pos"}},
	DropSpots = {V3(107,12.3,-185),V3(100.1,12.3,-184.7),V3(120,12.3,-186),V3(114,12.3,-185),V3(93.2,12.3,-185.1),V3(62,12.3,-192),V3(79,12.3,-184),V3(86,12.3,-185)} }
local trail = workspace:FindFirstChild("PinkTrailDots") or Instance.new("Folder"); trail.Name, trail.Parent = "PinkTrailDots", workspace
local running,advancing,boxMode,tapMode,minimized,needRestart,pathing,forceJob,holdBusy = false,false,1,true,false,false,false,false,false
local state,targetPos,waypoints,wpIdx,dropIdx = "IDLE",nil,{},2,1
local stuckT,lastPos,lastPress,boxPressCount,lastScan,lastDropPos,moveAt,pathToken = 0,nil,0,0,0,nil,0,0
local arrivedDrop,dropDoneAt,goneSince,dropSawPrompt,dropFromShelf = nil,nil,nil,nil,false,false
local boxesHeld,peakSeen,extraTries,jobTries,jobRetry = 0,0,0,0,0
local firstRun,jobNeed = true,2
local wantBank,bankAuto,bankBusy,bankCooldown,money,lastMoney,moneyAt,jobCache,jobAt = false,false,false,0,0,0,tick(),false,0
local doors,prompts,origHold = {},{},{}
local bought,detectWorks,tradeBusy,buyTries,dollyTarget,ownSrc,dAt,dNeed = {},{},false,0,nil,"",0,nil
local function flat(a,b) return (V3(a.X,0,a.Z)-V3(b.X,0,b.Z)).Magnitude end
local function boxPos() return CFG[CFG.CarryModes[boxMode].pos] end
local function instPos(i)
if i and i:IsA("BasePart") then return i.Position elseif i and i:IsA("Attachment") then return i.WorldPosition
elseif i and i:IsA("Model") then local bp=i.PrimaryPart or i:FindFirstChildWhichIsA("BasePart",true); return bp and bp.Position end
end
local function isJobPrompt(pr) local p=pr and instPos(pr.Parent); return p and ((p-CFG.JobPos).Magnitude<10 or (p-CFG.BankPos2).Magnitude<10) end
local function getChar()
	local c=player.Character; local hrp,hum=c and c:FindFirstChild("HumanoidRootPart"),c and c:FindFirstChildOfClass("Humanoid")
	return (hrp and hum and hum.Health>0) and c or nil,hrp,hum
end
local function isBox(s) s=s:lower(); return s:find("box") or s:find("crate") or s:find("package") or s:find("กล่อง") or s:find("ลัง") end
local function countCarried()
local c,n = player.Character,0; if not c then return 0 end
for _,d in ipairs(c:GetDescendants()) do if (d:IsA("Tool") or d:IsA("Model") or d:IsA("BasePart")) and isBox(d.Name) then
	local p=d.Parent; while p~=c and not isBox(p.Name) do p=p.Parent end; if p==c then n+=1 end end end
return n
end
local function shown(d) local p=d; while p and not p:IsA("PlayerGui") do
	if (p:IsA("GuiObject") and not p.Visible) or (p:IsA("ScreenGui") and not p.Enabled) then return false end; p=p.Parent end; return true end
local lvCache,lvAt
local function clean(t) return (tostring(t):gsub("<[^>]+>",""):lower()) end
local function overhead()
	local c=player.Character; if not c then return false end
	local function scan(root)
		for _,d in ipairs(root:GetDescendants()) do
			if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
				local t=clean(d.Text)
				if t:find("stocker",1,true) or t:find("stacker",1,true) then return true,tonumber(t:match("lv%.?%s*(%d+)")) end
			end
		end
	end
	local ok,lv=scan(c); if ok then return ok,lv end
	for _,g in ipairs(player.PlayerGui:GetChildren()) do
		if g:IsA("BillboardGui") and g.Adornee and g.Adornee:IsDescendantOf(c) then
			ok,lv=scan(g); if ok then return ok,lv end
		end
	end
	return false
end
local function hasJob(force)
	if not force and tick()-jobAt<0.4 then return jobCache end
	jobAt,jobCache = tick(),false
	local ok,lv=overhead()
	if lv then lvCache,lvAt=lv,tick() end
	jobCache = ok or false
	if not jobCache then for _,d in ipairs(player.PlayerGui:GetDescendants()) do
		if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text:lower():find("quit job") and shown(d) then jobCache=true; break end end end
	return jobCache
end
local function getLevel()
	if lvAt and tick()-lvAt<2 then return lvCache end; lvAt=tick()
	local n
	for _,d in ipairs(player.PlayerGui:GetDescendants()) do if d:IsA("TextLabel") then
		local v=d.Text:lower():match("^%s*lv%.?%s*(%d+)%s*$"); if v and shown(d) then n=tonumber(v); break end end end
	lvCache=n or lvCache; return lvCache
end
local function wantBoxes()
local m=CFG.CarryModes[boxMode]; if m.count then return m.count end
for _,e in ipairs(CFG.LvBoxes) do if (getLevel() or 0)>=e[1] then return e[2] end end; return 2
end
local function reqServer(a) pcall(function() RS.Remotes.Request:InvokeServer(unpack(a)) end) end
local function getMoney()
	local best,bestX
	for _,d in ipairs(player.PlayerGui:GetDescendants()) do if d:IsA("TextLabel") and d.Visible then
		local s=d.Text:match("^%s*%$%s*([%d,%.]+)%s*$")
		if s and d.AbsolutePosition.Y<120 and d.AbsolutePosition.X>(bestX or -1) then bestX,best=d.AbsolutePosition.X,tonumber((s:gsub(",",""))) end end end
	return best
end
local function isDoorLeaf(p)
	if not p:IsA("BasePart") or p:IsDescendantOf(trail) or (player.Character and p:IsDescendantOf(player.Character)) or math.max(p.Size.X,p.Size.Y,p.Size.Z)>18 then return false end
	local n,pn = p.Name:lower(), p.Parent and p.Parent.Name:lower() or ""
	if n:find("frame") or n:find("wall") or n:find("วงกบ") then return false end
	return n:find("door") or pn:find("door") or n:find("ประตู") or pn:find("ประตู") or p:FindFirstChildOfClass("HingeConstraint") or (p.Parent and p.Parent:FindFirstChildOfClass("HingeConstraint"))
end
local function applyDoorPass(p)
	p.CanCollide,p.CanTouch = false,false
	if not p:FindFirstChild("PassMod") then local m=Instance.new("PathfindingModifier"); m.Name,m.PassThrough,m.Parent="PassMod",true,p end
end
local function setHold(pr) pcall(function() pr.HoldDuration=((running or tapMode) and not isJobPrompt(pr)) and 0 or (origHold[pr] or 0.5) end) end
local function applyHold() for i=#prompts,1,-1 do local pr=prompts[i]
if pr.Parent then setHold(pr) else origHold[pr]=nil; table.remove(prompts,i) end end end
local function track(d)
	if d:IsA("ProximityPrompt") then
		if table.find(prompts,d) then return end; table.insert(prompts,d)
		local ok,v=pcall(function() return d.HoldDuration end); origHold[d]= ok and v or 0.5; setHold(d)
	elseif isDoorLeaf(d) then table.insert(doors,d); if running then applyDoorPass(d) end end
end
for _,d in ipairs(workspace:GetDescendants()) do track(d) end
workspace.DescendantAdded:Connect(track)
PPS.PromptShown:Connect(function(pr) if running or tapMode then setHold(pr) end end)
local function findPrompt(pPos,tPos,rad)
local best,bestD
for _,pr in ipairs(prompts) do local pp=pr.Parent and pr.Enabled and pr:IsDescendantOf(workspace) and instPos(pr.Parent)
	if pp then local dp,m=(pp-pPos).Magnitude,pr.MaxActivationDistance
		if dp<=math.max(m+8,20) and (pp-tPos).Magnitude<=math.max(m+14,rad) and dp<(bestD or math.huge) then best,bestD=pr,dp end end
end
return best
end
local function press(pr,hold)
	local kc=(pr and pr.KeyboardKeyCode~=Enum.KeyCode.Unknown) and pr.KeyboardKeyCode or Enum.KeyCode.E
	if pr then pcall(function() pr.HoldDuration=hold or 0; pr:InputHoldBegin() end) end
	VIM:SendKeyEvent(true,kc,false,game)
	task.delay(hold and hold+0.25 or 0.08,function() if pr then pcall(function() pr:InputHoldEnd() end) end; VIM:SendKeyEvent(false,kc,false,game) end)
end
local function pressE(pr,cd) if tick()-lastPress<cd then return false end; lastPress=tick(); press(pr); return true end
local fpp=fireproximityprompt
local function holdPrompt(pr)
	if holdBusy then return end; holdBusy=true
	local hd=(origHold[pr] or 0)>0 and origHold[pr] or 0.5
	local useFire = fpp and (jobRetry%2==0)
	task.spawn(function()
		if useFire then
			pcall(fpp,pr)
		else
			pcall(function() pr:InputHoldBegin() end)
			task.wait(hd+0.15)
			pcall(function() pr:InputHoldEnd() end)
		end
		task.wait(0.3); holdBusy=false
	end)
end
local function findShelf(pPos,allowNear)
	local best,bestD
	for _,r in ipairs({player.PlayerGui,workspace}) do for _,d in ipairs(r:GetDescendants()) do
		if d:IsA("TextLabel") and (d.Text:lower():find("shelf") or d.Text:find("ชั้นวางของ")) then
			local bg=d:FindFirstAncestorOfClass("BillboardGui"); local pos=bg and (instPos(bg.Adornee) or instPos(bg.Parent))
			if pos and (pos-CFG.Box1Pos).Magnitude>12 and (pos-CFG.Box2Pos).Magnitude>12 and (pos-CFG.JobPos).Magnitude>12 then
				local dd=(pos-pPos).Magnitude
				if not (lastDropPos and flat(pos,lastDropPos)<5) and (allowNear or dd>3) and dd<(bestD or math.huge) then best,bestD=pos,dd end
			end
		end
	end end
	return best and V3(best.X,pPos.Y,best.Z)
end
local function drawDots(sPos,wps)
	trail:ClearAllChildren(); local prev,acc=sPos,0
	for _,wp in ipairs(wps) do
		local vec=wp.Position-prev; local dist=vec.Magnitude
		if dist>0.05 then local dir,d=vec.Unit,CFG.DotSpacing-acc
			while d<=dist do
				local p=Instance.new("Part"); p.Shape,p.Material,p.Color,p.Size = Enum.PartType.Ball,Enum.Material.SmoothPlastic,CFG.PinkColor,V3(.42,.42,.42)
				p.Position,p.Anchored,p.CanCollide,p.CanTouch,p.CanQuery,p.CastShadow,p.Parent = prev+dir*d+V3(0,.35,0),true,false,false,false,false,trail; d+=CFG.DotSpacing
			end
			acc=math.max(0,dist-(d-CFG.DotSpacing))
		end
		prev=wp.Position
	end
end
local backing,backoff=false,nil
local function calcPath(tPos)
	local c,hrp,hum=getChar(); if not c then return end
	pathToken+=1; local my=pathToken
	pathing,moveAt = true,0
	targetPos,wpIdx,advancing,stuckT,lastPos,waypoints = tPos,2,false,0,hrp.Position,{}
	arrivedDrop,dropDoneAt,goneSince,dropSawPrompt = nil,nil,nil,false
	pcall(function() hum:MoveTo(hrp.Position) end)
	local path=PFS:CreatePath({AgentRadius=2.0,AgentHeight=5.0,AgentCanJump=true,AgentCanClimb=true})
	local ok=pcall(function() path:ComputeAsync(hrp.Position,tPos) end)
	if my~=pathToken then return end
	if ok and path.Status==Enum.PathStatus.Success then
		local conn; conn=path.Blocked:Connect(function(i)
			if my~=pathToken or not running then conn:Disconnect(); return end
			if i>=wpIdx and backoff then backoff() end
		end)
	end
	local c2,hrp2=getChar(); if not c2 then pathing=false; return end
	waypoints = (ok and path.Status==Enum.PathStatus.Success) and path:GetWaypoints() or {PathWaypoint.new(tPos,Enum.PathWaypointAction.Walk)}
	drawDots(hrp2.Position,waypoints)
	moveAt = flat(tPos,hrp2.Position)<=CFG.ArriveDist and 0 or tick()+CFG.PathShowDelay
	lastPos,stuckT,pathing = hrp2.Position,0,false
end
local lastBack=0
backoff=function()
	if backing or not running or not targetPos then return end
	if tick()-lastBack<1.5 then calcPath(targetPos); return end
	local c=getChar(); if not c then return end
	backing,lastBack=true,tick(); local my,tp=pathToken,targetPos
	task.spawn(function()
		local t0=tick()
		while tick()-t0<0.7 and my==pathToken and running do
			local c2,h2,hu2=getChar(); if not c2 then break end
			hu2:MoveTo(h2.Position-h2.CFrame.LookVector*6); task.wait(0.1)
		end
		backing=false
		if my==pathToken and running and getChar() then calcPath(tp) end
	end)
end
local rp=RaycastParams.new(); rp.FilterType=Enum.RaycastFilterType.Exclude
local lastJmp=0
local function obstacleJump(hrp,hum,tp)
	if tick()-lastJmp<0.15 then return end; lastJmp=tick()
	local d=V3(tp.X-hrp.Position.X,0,tp.Z-hrp.Position.Z); if d.Magnitude<0.5 then return end; d=d.Unit*3.2
	rp.FilterDescendantsInstances={player.Character,trail}
	local low=workspace:Raycast(hrp.Position-V3(0,1.8,0),d,rp)
	if low and low.Instance.CanCollide and math.abs(low.Normal.Y)<0.5
		and not (low.Instance.Parent and low.Instance.Parent:FindFirstChildOfClass("Humanoid")) then
		local high=workspace:Raycast(hrp.Position+V3(0,3.5,0),d,rp)
		if not high and hum.FloorMaterial~=Enum.Material.Air then hum.Jump=true end
	end
end
local P={GO_JOB=CFG.JobPos,GO_BANK1=CFG.BankPos1,GO_BANK2=CFG.BankPos2,GO_ATM=CFG.AtmPos,GO_SHOP=CFG.AtmPos}
local function goNext(nextState,customPos,delaySec)
	if not running or advancing then return end; advancing,boxPressCount=true,0
	task.delay(delaySec or 0.3, function()
		advancing=false; if not running then return end; state=nextState; local _,hrp=getChar()
		if nextState=="GO_DROP" then
			local found = hrp and findShelf(hrp.Position); local spot = customPos or found or CFG.DropSpots[dropIdx] or CFG.DropSpots[1]
			calcPath(spot); dropFromShelf = (found~=nil) and (spot==found)
		else calcPath(nextState=="GO_BOX2" and boxPos() or nextState=="GO_SHOP" and dollyTarget and dollyTarget.pos or P[nextState]) end
	end)
end
local function resetCarry()
	boxesHeld,peakSeen,extraTries,lastDropPos,boxPressCount,jobTries = 0,0,0,nil,0,0
	arrivedDrop,dropDoneAt,goneSince,dropSawPrompt,dropFromShelf = nil,nil,nil,false,false
	wantBank,bankAuto,bankBusy,tradeBusy = false,false,false,false
	advancing,pathing,backing = false,false,false; pathToken+=1
end
local function norm(t) return (tostring(t):lower():gsub("[^%a]","")) end
local function ownsDolly(d)
	local function hit(t) t=norm(t); for _,m in ipairs(d.match) do if t:find(m,1,true) then return true end end end
	local function got(src) ownSrc=":"..src; if src=="T" then detectWorks[d.key]=true else bought[d.key]=true end; return true end
	local roots={}; for _,r in ipairs(player:GetChildren()) do if not (r:IsA("PlayerGui") or r.Name=="PlayerScripts") then table.insert(roots,r) end end
	if player.Character then table.insert(roots,player.Character) end
	for _,r in ipairs(roots) do for _,x in ipairs(r:GetDescendants()) do
		if hit(x.Name) or (x:IsA("Tool") and hit(x.ToolTip)) then return got("T") end end end
	local want=norm(d.name)
	for _,x in ipairs(player.PlayerGui:GetDescendants()) do
		if (x:IsA("TextLabel") or x:IsA("TextButton")) and norm(x.Text)==want and shown(x) then return got("G") end
		if hit(x.Name) then local p=x.Parent
			while p and p~=player.PlayerGui do local n=p.Name:lower(); if n:find("backpack") or n:find("inventory") or n:find("bag") then return got("G") end; p=p.Parent end end
	end
	return false
end
local function needDolly()
	for _,d in ipairs(CFG.Dollies) do
		if d.on and not ownsDolly(d) and (detectWorks[d.key] or not bought[d.key]) then return d end
	end
end
local function setFarm(on)
	running=on; applyHold(); forceJob=false; jobRetry=0; jobNeed=CFG.JobHolds
	if on and firstRun then firstRun,forceJob,jobNeed=false,true,CFG.JobHoldsFirst end
	if on then
		for _,p in ipairs(doors) do applyDoorPass(p) end
		resetCarry(); dropIdx,moneyAt = 1,tick()
		local d=needDolly(); dollyTarget,buyTries=d,0
		if d then local atm=(getMoney() or money)<d.price; state=atm and "GO_ATM" or "GO_SHOP"; calcPath(atm and CFG.AtmPos or d.pos)
		else state="GO_JOB"; calcPath(CFG.JobPos) end
	else
		state,targetPos,waypoints,wpIdx = "IDLE",nil,{},2
		resetCarry(); trail:ClearAllChildren()
		local _,hrp,hum=getChar(); if hum then pcall(function() hum.WalkSpeed=16; hum:MoveTo(hrp.Position) end) end
	end
end
-- ===== Settings (บันทึกอัตโนมัติ) + Server Hop config =====
local HttpService,TeleportService = S"HttpService",S"TeleportService"
local HOP = {
	Interval   = 20*60,                      -- ย้ายเซิร์ฟทุกกี่วินาที (20 นาที)
	Pages      = 2,                          -- จำนวนหน้ารายชื่อเซิร์ฟที่สแกน (หน้าละ 100 เซิร์ฟ)
	ScriptURL  = "",                         -- ใส่ลิงก์สคริปต์ (loadstring) ถ้ารันจาก URL
	ScriptFile = "autofarm_final.lua",       -- หรือชื่อไฟล์สคริปต์ในโฟลเดอร์ workspace ของ executor ("" = ไม่ใช้)
	on=true, at=0, busy=false, startedAt=0, target=nil, queued=false, failed={},
}
local SAVE_FILE = "HoodSideAutoFarm_settings.json"
local settings = { autoFarm=true, serverHop=true, tapMode=tapMode, buyDolly=true, boxMode=boxMode, bankTh=CFG.BankTh, jobHolds=CFG.JobHolds }
do
	local ok,data = pcall(function()
		if isfile and readfile and isfile(SAVE_FILE) then return HttpService:JSONDecode(readfile(SAVE_FILE)) end
	end)
	if ok and type(data)=="table" then
		for k,v in pairs(data) do if settings[k]~=nil and type(v)==type(settings[k]) then settings[k]=v end end
	end
end
tapMode = settings.tapMode
boxMode = math.clamp(math.floor(settings.boxMode),1,#CFG.CarryModes)
for _,d in ipairs(CFG.Dollies) do d.on = settings.buyDolly end
CFG.BankTh   = math.max(1,math.floor(settings.bankTh))
CFG.JobHolds = math.max(1,math.floor(settings.jobHolds))
HOP.on, HOP.at = settings.serverHop, tick()+HOP.Interval
local autoPending = settings.autoFarm   -- true = รอเปิด Auto Farm อัตโนมัติหลังตัวละครโหลด
local function saveSettings()
	if not writefile then return end
	local buy=false; for _,d in ipairs(CFG.Dollies) do if d.on then buy=true end end
	pcall(writefile,SAVE_FILE,HttpService:JSONEncode({
		autoFarm=(running or autoPending), serverHop=HOP.on, tapMode=tapMode, buyDolly=buy,
		boxMode=boxMode, bankTh=CFG.BankTh, jobHolds=CFG.JobHolds }))
end
local TS=S"TweenService"
local function mk(cls,props,corner)
local o=Instance.new(cls); if cls:find("^Text") then o.Font,o.TextSize,o.TextColor3 = Enum.Font.GothamBold,12,C(235,235,238) end
for k,v in pairs(props) do o[k]=v end; if corner then Instance.new("UICorner",o).CornerRadius=UDim.new(0,corner) end; return o
end
local pg = player:WaitForChild("PlayerGui")
if pg:FindFirstChild("HoodSideAutoFarmUI") then pg.HoodSideAutoFarmUI:Destroy() end
if pg:FindFirstChild("ISoGodToggle") then pg.ISoGodToggle:Destroy() end
local frame=mk("Frame",{Size=UDim2.fromOffset(232,344),Position=UDim2.new(0.5,-116,0.25,0),BackgroundColor3=C(18,18,20),Active=true,Draggable=true,Parent=mk("ScreenGui",{Name="HoodSideAutoFarmUI",ResetOnSpawn=false,Parent=pg})},12)
local topBar=mk("Frame",{Size=UDim2.new(1,0,0,30),BackgroundColor3=C(32,32,35),BorderSizePixel=0,Parent=frame},12)
local lbl=mk("TextLabel",{Size=UDim2.new(1,-44,1,0),Position=UDim2.fromOffset(10,0),BackgroundTransparency=1,TextXAlignment=Enum.TextXAlignment.Left,Text="IDLE",TextColor3=C(200,200,205),TextSize=11,Parent=topBar})
local minBtn=mk("TextButton",{Size=UDim2.fromOffset(24,22),Position=UDim2.new(1,-29,0,4),BackgroundColor3=C(55,55,60),TextSize=15,Parent=topBar},6)
local body=mk("Frame",{Size=UDim2.new(1,0,1,-30),Position=UDim2.fromOffset(0,30),BackgroundTransparency=1,Parent=frame})
local boxBtn=mk("TextButton",{Size=UDim2.new(1,-20,0,34),Position=UDim2.fromOffset(10,8),Parent=body},8)
local refreshers={}
local function toggle(y,text,get,set)
	local row=mk("Frame",{Size=UDim2.new(1,-20,0,34),Position=UDim2.fromOffset(10,y),BackgroundColor3=C(30,30,33),Parent=body},8)
	mk("TextLabel",{Size=UDim2.new(1,-62,1,0),Position=UDim2.fromOffset(10,0),BackgroundTransparency=1,TextXAlignment=Enum.TextXAlignment.Left,Text=text,Parent=row})
	local track=mk("TextButton",{Size=UDim2.fromOffset(44,22),Position=UDim2.new(1,-52,0.5,-11),Text="",AutoButtonColor=false,BackgroundColor3=C(70,70,76),Parent=row},11)
	local knob=mk("Frame",{Size=UDim2.fromOffset(18,18),Position=UDim2.fromOffset(2,2),BackgroundColor3=C(245,245,248),Parent=track},9)
	local function refresh()
		local on=get()
		TS:Create(knob,TweenInfo.new(0.15),{Position=on and UDim2.fromOffset(24,2) or UDim2.fromOffset(2,2)}):Play()
		TS:Create(track,TweenInfo.new(0.15),{BackgroundColor3=on and C(70,200,110) or C(70,70,76)}):Play()
	end
	track.MouseButton1Click:Connect(function() set(not get()); refresh() end)
	table.insert(refreshers,refresh); refresh()
end
local function numBox(y,text,key)
	mk("TextLabel",{Size=UDim2.new(0.55,-14,0,34),Position=UDim2.fromOffset(10,y),BackgroundTransparency=1,TextXAlignment=Enum.TextXAlignment.Left,Text=text,Parent=body})
	local tb=mk("TextBox",{Size=UDim2.new(0.45,-10,0,34),Position=UDim2.new(0.55,0,0,y),BackgroundColor3=C(40,40,44),Text=tostring(CFG[key]),ClearTextOnFocus=false,Parent=body},8)
	tb.FocusLost:Connect(function() local n=tonumber(tb.Text); if n and n>=1 then CFG[key]=math.floor(n) end; tb.Text=tostring(CFG[key]); saveSettings() end)
end
local function buyOn() for _,d in ipairs(CFG.Dollies) do if d.on then return true end end return false end
toggle(48,"Auto Farm",function() return running end,function(v) autoPending=false; setFarm(v); saveSettings() end)
toggle(86,"แตะครั้งเดียว",function() return tapMode end,function(v) tapMode=v; applyHold(); saveSettings() end)
toggle(124,"ซื้อรถเข็น",buyOn,function(v)
	for _,d in ipairs(CFG.Dollies) do d.on=v end
	dAt=0; saveSettings()
	if running and not v and (state=="GO_ATM" or state=="GO_SHOP") then dollyTarget,tradeBusy=nil,false; goNext("GO_JOB",nil,0.1) end
end)
numBox(166,"ฝากเมื่อเงิน ≥","BankTh"); numBox(206,"รับงานหลังตาย (รอบ)","JobHolds")
toggle(246,"ย้ายเซิร์ฟ 20 นาที",function() return HOP.on end,function(v) HOP.on=v; HOP.at=tick()+HOP.Interval; saveSettings() end)
local hopLbl=mk("TextLabel",{Size=UDim2.new(1,-20,0,20),Position=UDim2.fromOffset(10,284),BackgroundTransparency=1,TextXAlignment=Enum.TextXAlignment.Left,TextSize=11,TextColor3=C(150,150,158),Text="",Parent=body})
local modeColors = {C(50,50,55),C(72,72,78),C(95,95,103)}
local function syncUI()
	local m=CFG.CarryModes[boxMode]
	boxBtn.Text,boxBtn.BackgroundColor3 = "โหมด "..boxMode.." : "..m.name.." (x"..(m.count or "Lv")..")", modeColors[boxMode]
	for _,f in ipairs(refreshers) do f() end
	minBtn.Text,body.Visible = minimized and "+" or "−", not minimized
	frame.Size = UDim2.fromOffset(232,minimized and 30 or 344)
end
syncUI()
minBtn.MouseButton1Click:Connect(function() minimized=not minimized; syncUI() end)
boxBtn.MouseButton1Click:Connect(function() boxMode=boxMode % #CFG.CarryModes+1; saveSettings(); syncUI(); if running and state=="GO_BOX2" and not advancing then goNext("GO_BOX2",nil,0) end end)
local tgui=mk("ScreenGui",{Name="ISoGodToggle",ResetOnSpawn=false,IgnoreGuiInset=true,DisplayOrder=10,Parent=pg})
local tgl=mk("TextButton",{Size=UDim2.fromOffset(104,30),AnchorPoint=Vector2.new(0.5,0),Position=UDim2.new(0.5,0,0,6),BackgroundColor3=C(18,18,20),Text="I SO GOD",TextSize=13,Parent=tgui},8)
local tstroke=Instance.new("UIStroke"); tstroke.Thickness=1.5; tstroke.Color=C(70,200,110); tstroke.Parent=tgl
tgl.MouseButton1Click:Connect(function() frame.Visible=not frame.Visible; tstroke.Color=frame.Visible and C(70,200,110) or C(90,90,96) end)
local function onDeath() resetCarry(); if running then state,targetPos,waypoints,needRestart = "RESPAWN",nil,{},true end; trail:ClearAllChildren() end
local function onChar(char) resetCarry(); needRestart=running
local hum=char:WaitForChild("Humanoid",10); if hum then hum.Died:Connect(onDeath) end end
if player.Character then task.spawn(onChar,player.Character) end
player.CharacterAdded:Connect(onChar)
local killing=false
local function killChar()
	if killing then return end; killing=true
	task.spawn(function()
		local old=player.Character
		local function over()
			local c=player.Character; if not c or c~=old or not c.Parent then return true end
			local h=c:FindFirstChildOfClass("Humanoid")
			return (not h) or h.Health<=0 or h:GetState()==Enum.HumanoidStateType.Dead
		end
		local c,hrp=getChar()
		if c then
			for _,f in ipairs(c:GetChildren()) do if f:IsA("ForceField") then pcall(f.Destroy,f) end end
			local home=hrp.CFrame
			local yDie=math.max(workspace.FallenPartsDestroyHeight,-1e5)-60
			warn("[AF] reset: void kill")
			pcall(function() hrp.AssemblyLinearVelocity=V3(0,0,0); hrp.CFrame=CFrame.new(hrp.Position.X,yDie,hrp.Position.Z) end)
			local t0=tick(); while tick()-t0<3.5 and not over() do task.wait(0.1) end
			if not over() then
				warn("[AF] reset: void failed, fallback")
				local _,h2,hu2=getChar()
				if h2 then pcall(function() h2.AssemblyLinearVelocity=V3(0,0,0); h2.CFrame=home end) end
				if hu2 then pcall(function() hu2:ChangeState(Enum.HumanoidStateType.Dead) end) end
				t0=tick(); while tick()-t0<3 and not over() do task.wait(0.1) end
			end
		end
		killing=false
	end)
end
local function doBank()
if bankBusy then return end; bankBusy=true
task.spawn(function()
	task.wait(0.3); local m=getMoney() or money
	reqServer({"bank.transfer",{op="deposit",amount=(m and m>=1) and math.floor(m) or CFG.DepAmt}}); task.wait(0.6)
	bankBusy,bankAuto,wantBank,bankCooldown = false,false,false,tick()+20; goNext("GO_BOX2",nil,0.1)
end)
end
local function trade(step)
	local d=dollyTarget; if tradeBusy or not d then return end; tradeBusy=true
	local my=pathToken
	task.spawn(function() task.wait(0.3); step(d,my) end)
end
local function doAtm() trade(function(d,my)
	reqServer({"bank.transfer",{op="withdraw",amount=d.price}}); task.wait(0.8)
	tradeBusy=false; if my==pathToken then goNext("GO_SHOP",nil,0.1) end end) end
local function doShop() trade(function(d,my)
	local m0=getMoney() or money
	reqServer({"shop.buy",{kind="tool",qty=1,key=d.key,counter=d.counter}}); task.wait(1)
	buyTries+=1; tradeBusy=false; if my~=pathToken then return end
	if ownsDolly(d) or (getMoney() or m0)<m0 or buyTries>=2 then bought[d.key]=true; goNext("GO_JOB",nil,0.1) end end) end
RunService.Heartbeat:Connect(function(dt)
	if not running or not targetPos then return end
	local c,hrp,hum = getChar(); if not c then return end
	local cur=hrp.Position; local dist=flat(targetPos,cur)
	hum.WalkSpeed = CFG.WalkSpeed
	if backing then return end
	if pathing or tick()<moveAt then hum:MoveTo(cur); return end
	if state=="GO_DROP" and not dropDoneAt and not advancing and dist>CFG.ArriveDist and (tick()-lastScan)>=0.5 then
		lastScan=tick(); local found=findShelf(cur,true)
		if found and (not dropFromShelf or flat(found,targetPos)>4) then dropFromShelf=true; calcPath(found); return end
	end
	stuckT+=dt
	if stuckT>=1.6 then stuckT=0
		if lastPos and (cur-lastPos).Magnitude<1.0 and dist>CFG.ArriveDist then hum.Jump=true; lastPos=cur; backoff(); return end
		lastPos=cur
	end
	local wp=waypoints[wpIdx]
	if dist>CFG.ArriveDist then obstacleJump(hrp,hum,wp and wp.Position or targetPos) end
	if wp then
		if wp.Action==Enum.PathWaypointAction.Jump then hum.Jump=true end
		hum:MoveTo(wp.Position); if flat(wp.Position,cur)<=CFG.WpDist then wpIdx+=1 end
	else hum:MoveTo(targetPos) end
	if dist>CFG.ArriveDist then return end
	hum:MoveTo(targetPos)
	if state=="GO_BOX2" then
		if wantBank and not bankAuto and not advancing then bankAuto=true; goNext("GO_BANK1",nil,0); return end
		if not advancing and pressE(findPrompt(cur,targetPos,30), CFG.Box2Cd) then boxPressCount+=1 end
		local want = wantBoxes()
		if boxPressCount>=want and not advancing then boxesHeld,peakSeen,extraTries,lastDropPos = want,0,0,nil; goNext("GO_DROP",nil,0) end
	elseif state=="GO_DROP" then
		arrivedDrop = arrivedDrop or tick()
		if not dropDoneAt then
			local pr=findPrompt(cur,targetPos,30)
			if pr then dropSawPrompt=true; pressE(pr,CFG.DropCd) elseif not dropSawPrompt then pressE(nil,CFG.DropCd) end
			if dropSawPrompt and not pr then goneSince = goneSince or tick() else goneSince=nil end
			local stayed,n = tick()-arrivedDrop, countCarried(); if n>peakSeen then peakSeen=n end
			local promptGone = goneSince and (tick()-goneSince)>=CFG.DropGone
			if (peakSeen>0 and n<peakSeen) or (stayed>=CFG.DropMin and promptGone) or stayed>=CFG.DropMax then dropDoneAt,lastDropPos=tick(),targetPos
			elseif not dropFromShelf and not dropSawPrompt and not advancing and stayed>=2 then
				dropIdx = dropIdx % #CFG.DropSpots + 1; goNext("GO_DROP", findShelf(cur) or CFG.DropSpots[dropIdx], 0.3); return
			end
		end
		if dropDoneAt and not advancing and (tick()-dropDoneAt)>=CFG.DropDone then
			local n=countCarried(); boxesHeld=math.max(0,boxesHeld-1)
			if peakSeen>0 then if n==0 then boxesHeld=0 elseif boxesHeld==0 and extraTries<2 then boxesHeld,extraTries=1,extraTries+1 end end
			peakSeen=n
			goNext(boxesHeld>0 and "GO_DROP" or "GO_BOX2",nil,0)
		end
	elseif state=="GO_JOB" then
		if jobTries>=jobNeed and not holdBusy then
			if hasJob() or jobRetry>=5 then forceJob,jobTries,jobRetry=false,0,0; goNext("GO_BOX2",nil,0.2)
			elseif tick()-lastPress>=2.5 then jobTries,jobRetry=0,jobRetry+1 end
		elseif hasJob() and not forceJob then jobTries=0; goNext("GO_BOX2",nil,0.2)
		elseif jobTries<jobNeed and (tick()-lastPress)>=0.6 then lastPress=tick()
			local pr=findPrompt(cur,targetPos,28)
			if pr and not holdBusy then jobTries+=1; holdPrompt(pr) end
		end
	elseif state=="GO_BANK1" then goNext("GO_BANK2",nil,0.3)
	elseif state=="GO_BANK2" then doBank()
	elseif state=="GO_ATM" and not advancing then doAtm()
	elseif state=="GO_SHOP" and not advancing then doShop()
	end
end)
task.spawn(function()
	while task.wait(0.5) do
		if running or tapMode then applyHold() end
		if needRestart and getChar() then needRestart=false; task.wait(0.75)
			if running then if getChar() then setFarm(true); forceJob=true; syncUI(); if moveAt>0 then moveAt=math.max(moveAt,tick()+CFG.RespawnDelay) end else needRestart=true end end
		end
		if running and state=="GO_JOB" and not forceJob and not advancing and hasJob() then goNext("GO_BOX2",nil,0.1) end
		money = getMoney() or money
		if money~=lastMoney then lastMoney,moneyAt=money,tick() end
		local shop = state=="GO_ATM" or state=="GO_SHOP"
		if shop then moneyAt=tick() end
		if running and state~="RESPAWN" and tick()-moneyAt>CFG.NoMoneyTimeout then moneyAt=tick(); local _,_,h=getChar(); if h then killChar() else setFarm(true); syncUI() end end
		if running and not wantBank and not bankAuto and not shop and money>=CFG.BankTh and tick()>bankCooldown then wantBank=true end
		if tick()-dAt>2 then dAt=tick(); dNeed=needDolly() end
			lbl.Text = state.." $"..money.." h="..boxesHeld.." Lv"..(getLevel() or "?").."x"..wantBoxes().." J:"..(hasJob() and "Y" or "N").." D:"..(dNeed and "N" or "Y"..ownSrc)
	end
end)
local deadSince,lastRespawnReq=nil,0
task.spawn(function()
	while task.wait(0.3) do
		local c=player.Character; local h=c and c:FindFirstChildOfClass("Humanoid")
		local dead = (not c) or (h and (h.Health<=0 or h:GetState()==Enum.HumanoidStateType.Dead))
		if not dead then deadSince=nil
		else
			if not deadSince then deadSince=tick(); onDeath() end
			if tick()-deadSince>=1 and tick()-lastRespawnReq>=2 then lastRespawnReq=tick(); task.spawn(reqServer,{"respawn"}) end
		end
	end
end)

-- ===== Server Hop: ย้ายไปเซิร์ฟที่คนน้อยที่สุด =====
local function httpGet(url)
	local ok,res = pcall(function() return game:HttpGet(url) end)
	if ok and type(res)=="string" and #res>0 then return res end
	local req = (syn and syn.request) or request or http_request
	if req then
		local ok2,r = pcall(req,{Url=url,Method="GET"})
		if ok2 and r and r.Body and #r.Body>0 then return r.Body end
	end
end
local function pickServer()
	local pool,minP,cursor = {},math.huge,nil
	for _=1,HOP.Pages do
		local url=("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&excludeFullGames=true&limit=100"):format(game.PlaceId)
		if cursor then url..="&cursor="..cursor end
		local body=httpGet(url); if not body then break end
		local ok,data=pcall(function() return HttpService:JSONDecode(body) end)
		if not ok or type(data)~="table" or type(data.data)~="table" then break end
		for _,sv in ipairs(data.data) do
			if sv.id~=game.JobId and not HOP.failed[sv.id] and sv.playing and sv.maxPlayers and sv.playing<sv.maxPlayers then
				if sv.playing<minP then minP,pool=sv.playing,{sv} elseif sv.playing==minP then pool[#pool+1]=sv end
			end
		end
		cursor=data.nextPageCursor; if not cursor then break end
	end
	if #pool==0 then return nil end
	return pool[math.random(#pool)]
end
local function queueReload()
	if HOP.queued or not queue_on_teleport then return end
	local code
	if HOP.ScriptURL~="" then code=('loadstring(game:HttpGet(%q))()'):format(HOP.ScriptURL)
	elseif HOP.ScriptFile~="" and isfile and isfile(HOP.ScriptFile) then code=('loadstring(readfile(%q))()'):format(HOP.ScriptFile) end
	if code then pcall(queue_on_teleport,code); HOP.queued=true
	else warn("[AF] hop: ไม่มี ScriptURL/ScriptFile สคริปต์จะไม่รันต่อเองหลังย้ายเซิร์ฟ (ใช้ autoexec แทนได้)") end
end
local function hopNow()
	if HOP.busy then return end; HOP.busy,HOP.startedAt = true,tick()
	task.spawn(function()
		local t0=tick(); while running and boxesHeld>0 and tick()-t0<25 do task.wait(0.5) end -- รอวางกล่องให้เสร็จก่อน
		if not HOP.on then HOP.busy=false; return end
		local sv=pickServer()
		if not sv then warn("[AF] hop: หาเซิร์ฟไม่ได้ ลองใหม่ใน 30 วิ"); HOP.busy,HOP.at=false,tick()+30; return end
		warn(("[AF] hop -> %s (%d/%d players)"):format(sv.id,sv.playing,sv.maxPlayers))
		HOP.target=sv.id; queueReload()
		local ok=pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId,sv.id,player) end)
		if not ok then HOP.failed[sv.id]=true; HOP.busy,HOP.at=false,tick()+10 end
	end)
end
TeleportService.TeleportInitFailed:Connect(function(plr)
	if plr~=player then return end
	if HOP.target then HOP.failed[HOP.target]=true end
	HOP.busy,HOP.at = false,tick()+10
end)
task.spawn(function()
	while task.wait(1) do
		if HOP.busy and tick()-HOP.startedAt>60 then HOP.busy=false; HOP.at=tick()+10 end
		if HOP.on and not HOP.busy and tick()>=HOP.at then hopNow() end
		if HOP.busy then hopLbl.Text="กำลังย้ายเซิร์ฟ..."
		elseif HOP.on then local r=math.max(0,math.floor(HOP.at-tick())); hopLbl.Text=("ย้ายเซิร์ฟในอีก %d:%02d"):format(r//60,r%60)
		else hopLbl.Text="ย้ายเซิร์ฟ: ปิดอยู่" end
	end
end)

-- ===== เปิด Auto Farm อัตโนมัติตอนสคริปต์รัน =====
task.spawn(function()
	if not autoPending then return end
	while not getChar() do task.wait(0.5) end
	task.wait(2)
	if autoPending then
		autoPending=false
		if not running then setFarm(true); syncUI() end
	end
end)
