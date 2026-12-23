local function S(n) return game:GetService(n) end
local PFS,RunService,VIM,PPS,RS = S"PathfindingService",S"RunService",S"VirtualInputManager",S"ProximityPromptService",S"ReplicatedStorage"
local player,C,V3 = S"Players".LocalPlayer,Color3.fromRGB,Vector3.new
local CFG = { WalkSpeed=24, GlideSpeed=12, PathRadius=4, TpDist=20, ArriveDist=3.4, WpDist=4.2, DotSpacing=4.5, PathShowDelay=0.6, RespawnDelay=1.2, PinkColor=C(0,0,0), LineColor=C(60,170,255),
	Box2Cd=0.25, DropCd=0.25, DropMin=1.2, DropGone=0.35, DropDone=0.05, DropMax=6, DepAmt=200, BankTh=200, NoMoneyTimeout=60, AtmPos=V3(-318.6,12.6,-83.7),
	Dollies={{name="Basic dolly",key="diablito",price=1500,counter=3,pos=V3(-319.7,12.9,-129.8),match={"basicdolly","diablito"},on=true}}, LvBoxes={{45,5},{30,4},{15,3},{5,2},{1,1}}, JobHolds=2, JobHoldsFirst=1,
	StartPos=V3(66.4,12,-235),
	-- กาแฟ: จุด 1, จุด 2 (สมัครงาน), จุด 3 (ชง)
	CfStart=V3(-322,13,82), CfJob=V3(-306,13,117), CfBrew=V3(-294,13,84),
	-- จุดส่ง: การจับคู่หมุดกับชื่อโซนเป็นการเดา แก้ตัวเลขได้
	CfZones={ {key="table",pins={V3(-261,13,72),V3(-269,13,72)}}, {key="counter",pins={V3(-286,13,80),V3(-290,13,117)}},
		{key="patio",pins={V3(-238,13,108),V3(-225,13,112),V3(-225,13,104),V3(-226,13,72),V3(-239,13,69)}},
		{key="drive",pins={V3(-261,13,113),V3(-266,13,113),V3(-255,13,113)}} },
	JobPos=V3(60.5,12.3,-216.2), BankPos1=V3(65.9,12,-233.6), BankPos2=V3(58.8,12,-153.7), Box1Pos=V3(82.6,12.3,-212.9), Box2Pos=V3(98.8,12.4,-213.7),
	CarryModes = {{name="มือถือกล่อง",pos="Box1Pos",count=1},{name="รถเข็นกล่อง",pos="Box1Pos"},{name="รถเข็นลัง",pos="Box2Pos"}},
	DropSpots = {V3(107,12.3,-185),V3(100.1,12.3,-184.7),V3(120,12.3,-186),V3(114,12.3,-185),V3(93.2,12.3,-185.1),V3(62,12.3,-192),V3(79,12.3,-184),V3(86,12.3,-185)} }
local trail = workspace:FindFirstChild("PinkTrailDots") or Instance.new("Folder"); trail.Name, trail.Parent = "PinkTrailDots", workspace
local running,advancing,boxMode,tapMode,minimized,needRestart,pathing,forceJob,holdBusy = false,false,1,true,false,false,false,false,false
local state,targetPos,waypoints,wpIdx,dropIdx = "IDLE",nil,{},2,1
local stuckT,lastPos,lastPress,boxPressCount,lastScan,lastDropPos,moveAt,pathToken = 0,nil,0,0,0,nil,0,0
local arrivedDrop,dropDoneAt,goneSince,dropSawPrompt,dropFromShelf = nil,nil,nil,nil,false,false
local boxesHeld,peakSeen,extraTries,jobTries = 0,0,0,0
local jobNeed = 1
local sprintOn,shiftDown = true,false
local glideOn,autoRespawn = true,true
local AF = {ver="v21",grads={},mg={AutoOnUI=true,UseKeyE=true,FallbackDelay=1.42,MinRingWait=0.90,PerfectMin=0.88,PerfectMax=1.03,Cooldown=1.2,TapHold=0.02},openPath=true,tpGuard=true,lastFrame=nil,lastTp=0,moneyChecked=false,logo="rbxassetid://117252142987641"}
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
local function holdPrompt(pr)
	if holdBusy then return end; holdBusy=true
	local hd=(origHold[pr] or 0)>0 and origHold[pr] or 0.5
	press(pr,hd); task.delay(hd+0.25,function() holdBusy=false end)
end
local dropPrompt
local dropKeys={"place","put","drop","stock","shelf","deposit","unload","วาง","ใส่","ชั้น"}
local function labelActive(d)
	local p=d
	while p and p~=game do
		if p:IsA("GuiObject") and not p.Visible then return false end
		if p:IsA("LayerCollector") and not p.Enabled then return false end
		p=p.Parent
	end
	return d.TextTransparency<0.95
end
local function dropText(pr)
	local t=((pr.ActionText or "").." "..(pr.ObjectText or "")):lower()
	for _,k in ipairs(dropKeys) do if t:find(k,1,true) then return true end end
	return false
end
-- หา ProximityPrompt ของชั้นที่เกมทำเครื่องหมายไว้ (จุดวางจริง ไม่ใช่แค่ป้ายลอย)
local function snapPrompt(root,pos)
	local best,bd
	local function consider(pr)
		if pr.Enabled and pr.Parent and pr:IsDescendantOf(workspace) and not isJobPrompt(pr) then
			local pp=instPos(pr.Parent)
			if pp then local d=(pp-pos).Magnitude; if d<=16 and d<(bd or math.huge) then best,bd=pr,d end end
		end
	end
	local m=root and (root:IsA("Model") and root or root:FindFirstAncestorOfClass("Model"))
	for _=1,3 do
		if not m then break end
		for _,pr in ipairs(prompts) do if pr:IsDescendantOf(m) then consider(pr) end end
		if best then return best end
		m=m.Parent and m.Parent:FindFirstAncestorOfClass("Model")
	end
	for _,pr in ipairs(prompts) do if dropText(pr) then consider(pr) end end
	return best
end
local function findDropPrompt(pPos,tPos)
	local best,bestD
	for _,pr in ipairs(prompts) do
		local pp=pr.Parent and pr.Enabled and pr:IsDescendantOf(workspace) and instPos(pr.Parent)
		if pp and (pp-pPos).Magnitude<=math.max(pr.MaxActivationDistance+8,20) then
			local dt=(pp-tPos).Magnitude
			if dt<=math.max(pr.MaxActivationDistance+14,30) and dt<(bestD or math.huge) then best,bestD=pr,dt end
		end
	end
	return best
end
local function knownSpots()
	local t={CFG.Box1Pos,CFG.Box2Pos,CFG.JobPos,CFG.BankPos1,CFG.BankPos2,CFG.AtmPos}
	for _,d in ipairs(CFG.Dollies) do if d.pos then t[#t+1]=d.pos end end
	return t
end
-- ป้ายที่เกมแปะไว้ (BillboardGui ที่เปิดอยู่ และไม่ใช่ป้ายชื่อบนตัวคน)
local function markers()
	local out,known={},knownSpots()
	local function add(bg)
		if not bg.Enabled then return end
		local root=bg.Adornee or bg.Parent; local pos=root and instPos(root); if not pos then return end
		local mdl=root:IsA("Model") and root or root:FindFirstAncestorOfClass("Model")
		if mdl and mdl:FindFirstChildOfClass("Humanoid") then return end
		local txt=""
		for _,t in ipairs(bg:GetDescendants()) do
			if (t:IsA("TextLabel") or t:IsA("TextButton")) and t.Text~="" and labelActive(t) then txt=txt.." "..clean(t.Text) end
		end
		if txt=="" then return end
		for _,k in ipairs(known) do if (pos-k).Magnitude<=12 then return end end
		out[#out+1]={bg=bg,root=root,pos=pos,text=txt}
	end
	for _,d in ipairs(workspace:GetDescendants()) do if d:IsA("BillboardGui") then add(d) end end
	for _,g in ipairs(player.PlayerGui:GetChildren()) do if g:IsA("BillboardGui") and g.Adornee then add(g) end end
	return out
end
local badWords={"storeroom","store room","bank","atm","dolly","job"}
local function dropRank(text,carrying)
	if text:find("shelf",1,true) or text:find("shelves",1,true) or text:find("ชั้นวาง",1,true) then return 1 end
	for _,w in ipairs(badWords) do if text:find(w,1,true) then return nil end end
	for _,k in ipairs({"stock","place","deliver","วาง","ส่งของ","ส่งกล่อง"}) do if text:find(k,1,true) then return 2 end end
	if carrying and text:find("%d+%s*m%f[%A]") then return 3 end
end
local lastLogKey
local function findShelf(pPos,allowNear)
	local best,bestS,bestPr,bestInfo
	local carrying=countCarried()>0
	for _,m in ipairs(markers()) do
		local rk=dropRank(m.text,carrying)
		if rk then
			local pr=snapPrompt(m.root,m.pos)
			local tpos=(pr and instPos(pr.Parent)) or m.pos
			local dd=(tpos-pPos).Magnitude
			if not (lastDropPos and flat(tpos,lastDropPos)<6) and (allowNear or dd>3) then
				local live=pr and dropText(pr)
				local sc=rk*10000+(live and 0 or 3000)+dd
				if not bestS or sc<bestS then best,bestS,bestPr,bestInfo=tpos,sc,pr,{rank=rk,text=m.text,bg=m.bg,pr=pr} end
			end
		end
	end
	if bestInfo and lastLogKey~=bestInfo.bg then
		lastLogKey=bestInfo.bg
		warn(("[AF] drop target rank%d '%s' bg=%s prompt=%s"):format(bestInfo.rank,bestInfo.text,bestInfo.bg:GetFullName(),
			bestInfo.pr and (bestInfo.pr:GetFullName().." ["..bestInfo.pr.ActionText.."/"..bestInfo.pr.ObjectText.."]") or "none"))
	end
	return best and V3(best.X,pPos.Y,best.Z), bestPr
end
-- รายงานสิ่งที่สคริปเห็นรอบตัว (ปุ่มคัดลอกใน UI)
local function dropReport()
	local _,hrp=getChar(); local pp=hrp and hrp.Position or V3(0,0,0)
	local L={"[AF REPORT] carrying="..countCarried().." state="..tostring(state).." target="..tostring(targetPos)}
	local ms=markers(); table.sort(ms,function(a,b) return (a.pos-pp).Magnitude<(b.pos-pp).Magnitude end)
	for i=1,math.min(#ms,12) do local m=ms[i]
		L[#L+1]=("M%d %.0fm rank=%s '%s' bg=%s root=%s"):format(i,(m.pos-pp).Magnitude,tostring(dropRank(m.text,true)),m.text,m.bg:GetFullName(),m.root:GetFullName())
	end
	local ps={}
	for _,pr in ipairs(prompts) do local pos=pr.Parent and pr:IsDescendantOf(workspace) and instPos(pr.Parent); if pos then ps[#ps+1]={pr=pr,d=(pos-pp).Magnitude} end end
	table.sort(ps,function(a,b) return a.d<b.d end)
	for i=1,math.min(#ps,10) do local e=ps[i]
		L[#L+1]=("P%d %.0fm en=%s hold=%s '%s'/'%s' %s"):format(i,e.d,tostring(e.pr.Enabled),tostring(origHold[e.pr] or e.pr.HoldDuration),e.pr.ActionText,e.pr.ObjectText,e.pr:GetFullName())
	end
	return table.concat(L,"\n")
end
local function drawDots(sPos,wps) -- วาดเส้นทางเป็นเส้นสีฟ้าต่อเนื่อง
	trail:ClearAllChildren(); local prev=sPos+V3(0,.35,0)
	for _,wp in ipairs(wps) do
		local nxt=wp.Position+V3(0,.35,0); local len=(nxt-prev).Magnitude
		if len>0.1 then
			local p=Instance.new("Part"); p.Material,p.Color,p.Transparency,p.Size = Enum.Material.Neon,CFG.LineColor,0.15,V3(.3,.3,len)
			p.CFrame,p.Anchored,p.CanCollide,p.CanTouch,p.CanQuery,p.CastShadow,p.Parent = CFrame.lookAt(prev:Lerp(nxt,.5),nxt),true,false,false,false,false,trail
		end
		prev=nxt
	end
end
-- เคลื่อนที่: โหมดลอย = ไถ HumanoidRootPart ไปตามพื้นด้วย CFrame ตัวละครยืนท่านิ่ง ไม่ก้าวเดิน
local function moveTo(hrp,hum,dest,dt,keepFace,stopAt)
	if not glideOn then hum:MoveTo(dest); return end
	local pos=hrp.Position
	local d=V3(dest.X-pos.X,0,dest.Z-pos.Z); local m=d.Magnitude
	if m<=(stopAt or 0.05) then return end
	dt=math.min(dt or 0.016,0.1)
	local sp=CFG.GlideSpeed -- ความเร็วโหมดลอย ปรับได้ในหมวด "เคลื่อนที่"
	local dir=d.Unit; local np=pos+dir*math.min(m,sp*dt)
	local rot=hrp.CFrame.Rotation
	if not keepFace then rot=rot:Lerp(CFrame.lookAt(np,np+dir).Rotation,math.min(1,dt*14)) end
	hrp.CFrame=CFrame.new(np)*rot
	local v=hrp.AssemblyLinearVelocity; hrp.AssemblyLinearVelocity=V3(0,v.Y,0)
end
local backing,backoff=false,nil
-- ===== หาเส้นทางโล่ง: ดันจุดทางเดินออกจากกำแพง/ขอบ ให้ไปอยู่กลางทาง =====
local widenPath
do
local rpOpen=RaycastParams.new(); rpOpen.FilterType=Enum.RaycastFilterType.Exclude; rpOpen.RespectCanCollide=true
local DIRS={}; for i=0,7 do local a=i*math.pi/4; DIRS[#DIRS+1]=V3(math.cos(a),0,math.sin(a)) end
local UP3,DOWN10 = V3(0,3,0),V3(0,-10,0)
local function isChar(inst) local m=inst and inst.Parent; return m and m:FindFirstChildOfClass("Humanoid") end
-- แรงผลักออกจากกำแพงรอบตัว + หลีกขอบหน้าผา/พื้นที่ไม่มีพื้น
local function clearancePush(p,R)
	local push=V3(0,0,0); local o=p+V3(0,2.5,0)
	for _,d in ipairs(DIRS) do
		local hit=workspace:Raycast(o,d*R,rpOpen)
		if hit and not isChar(hit.Instance) then push-=d*(R-(hit.Position-o).Magnitude) end
		local q=p+d*(R*0.6)
		local g=workspace:Raycast(q+UP3,DOWN10,rpOpen)
		if not g or math.abs(g.Position.Y-p.Y)>3 then push-=d*(R*0.6) end
	end
	return push
end
local function seg(a,b) -- true = ทางตรงระหว่างสองจุดโล่ง
	local o=V3(0,2.5,0); local d=(b+o)-(a+o)
	return d.Magnitude<0.1 or workspace:Raycast(a+o,d,rpOpen)==nil
end
local function clearLine(a,b)
	local d=b-a; local len=d.Magnitude; if len<0.5 then return true end
	local dir=d.Unit; local side=dir:Cross(V3(0,1,0)); side=side.Magnitude>0.01 and side.Unit*1.6 or V3(1.6,0,0)
	for _,h in ipairs({1.2,3.6}) do
		for _,sd in ipairs({V3(0,0,0),side,-side}) do
			local o=V3(0,h,0)+sd
			local hit=workspace:Raycast(a+o,d,rpOpen)
			if hit and not isChar(hit.Instance) then return false end
		end
	end
	local n=math.max(1,math.floor(len/2.5))
	for k=1,n do -- พื้นต้องต่อเนื่อง ไม่มีบันได/หลุม/ขอบระหว่างทาง
		local p=a+d*(k/n)
		local g=workspace:Raycast(p+V3(0,3,0),V3(0,-10,0),rpOpen)
		if not g or math.abs(g.Position.Y-p.Y)>1.2 then return false end
	end
	return true
end
function AF.smoothPath(wps)
	if #wps<3 then return wps end
	rpOpen.FilterDescendantsInstances={player.Character,trail}
	local out={wps[1]}; local i=1
	while i<#wps do
		local j=math.min(#wps,i+14)
		while j>i+1 do
			local ok=true
			for k=i+1,j-1 do if wps[k].Action==Enum.PathWaypointAction.Jump then ok=false; break end end
			if ok and clearLine(wps[i].Position,wps[j].Position) then break end
			j-=1
		end
		out[#out+1]=wps[j]; i=j
	end
	return out
end
function widenPath(wps)
	if not AF.openPath or #wps<3 then return wps end
	rpOpen.FilterDescendantsInstances={player.Character,trail}
	local R=CFG.PathRadius+2
	local prev=wps[1].Position
	for i=2,#wps-1 do
		local w=wps[i]; local p=w.Position
		if w.Action==Enum.PathWaypointAction.Walk then
			local np=p
			for _=1,2 do
				local push=clearancePush(np,R)
				if push.Magnitude<0.3 then break end
				if push.Magnitude>R then push=push.Unit*R end
				np=np+push*0.5
			end
			if (np-p).Magnitude>0.3 then
				local g=workspace:Raycast(np+UP3,DOWN10,rpOpen)
				if g and math.abs(g.Position.Y-p.Y)<1.5 then
					np=V3(np.X,p.Y,np.Z)
					if seg(prev,np) and seg(np,wps[i+1].Position) then wps[i]=PathWaypoint.new(np,w.Action); p=np end
				end
			end
		end
		prev=p
	end
	return wps
end
end
do -- เส้นทางพิเศษของฟาร์มกาแฟ: เดินผ่านประตู + หลบโต๊ะ/เก้าอี้/ร่ม
local UP=V3(0,1,0)
local function wp(p) return PathWaypoint.new(p,Enum.PathWaypointAction.Walk) end
local doorTries=0
local function doorRoute(from,goal)
	doorTries+=1; if doorTries>3 then return nil end -- ติดหลายรอบ ให้ใช้ Pathfinding ปกติ
	local best,bs
	for _,p in ipairs(doors) do
		if p.Parent and flat(p.Position,CFG.CfStart)<=28 and math.abs(p.Position.Y-CFG.CfStart.Y)<10 then
			local s=flat(p.Position,CFG.CfStart)+flat(p.Position,goal)
			if not bs or s<bs then best,bs=p,s end
		end
	end
	if not best then return {wp(goal)} end
	local n=best.Size.X<best.Size.Z and best.CFrame.RightVector or best.CFrame.LookVector
	n=V3(n.X,0,n.Z).Unit
	local c=V3(best.Position.X,from.Y,best.Position.Z)
	if n:Dot(goal-c)<0 then n=-n end
	if n:Dot(from-c)>-0.5 then return {wp(goal)} end -- ผ่านประตูมาแล้ว
	return {wp(c-n*3),wp(c+n*3),wp(goal)}
end
local shade={}
-- ร่ม/กันสาดเหนือหัว: ปิดการชน (เฉพาะฝั่งเรา) จะได้เดินลอดเข้าไปส่งใต้ร่มได้
function AF.shade(p,floorY)
	local n=(p.Name.." "..(p.Parent and p.Parent.Name or "")):lower()
	local named=n:find("umbrella") or n:find("parasol") or n:find("canopy") or n:find("awning")
	local s,c=p.Size,p.CFrame
	local bottom=p.Position.Y-(math.abs(c.RightVector.Y)*s.X+math.abs(c.UpVector.Y)*s.Y+math.abs(c.LookVector.Y)*s.Z)/2
	local disc=math.min(s.X,s.Y,s.Z)<=1.5 and math.max(s.X,s.Y,s.Z)>=5 and bottom>=floorY+2.8
	if named or disc or bottom>=floorY+3.6 then shade[p]=true; p.CanCollide=false; return true end
	return false
end
function AF.shadeRestore()
	for p in pairs(shade) do pcall(function() p.CanCollide=true end) end
	table.clear(shade)
end
local function gridRoute(from,goal,width,token,margin)
	margin=margin or 40
	local CELL=2
	local ignore={player.Character,trail}
	for _,p in ipairs(doors) do ignore[#ignore+1]=p end
	local rc=RaycastParams.new(); rc.FilterType=Enum.RaycastFilterType.Exclude; rc.RespectCanCollide=true; rc.FilterDescendantsInstances=ignore
	local ov=OverlapParams.new(); ov.FilterType=Enum.RaycastFilterType.Exclude; ov.RespectCanCollide=true; ov.FilterDescendantsInstances=ignore
	local function floorAt(x,z,y)
		local h=workspace:Raycast(V3(x,y+2.5,z),V3(0,-8,0),rc); return h and h.Position.Y
	end
	local function free(x,y,z)
		for _,p in ipairs(workspace:GetPartBoundsInBox(CFrame.new(x,y+3.2,z),V3(width,4,width),ov)) do
			local m=p:FindFirstAncestorOfClass("Model")
			if not (m and m:FindFirstChildOfClass("Humanoid")) and not AF.shade(p,y) then return false end
		end
		return true
	end
	local sy=floorAt(from.X,from.Z,from.Y); if not sy then return end
	local loX,hiX=math.min(from.X,goal.X)-margin,math.max(from.X,goal.X)+margin
	local loZ,hiZ=math.min(from.Z,goal.Z)-margin,math.max(from.Z,goal.Z)+margin
	local goalFree=free(goal.X,sy,goal.Z)
	local nodes,heap={},{}
	local function push(n)
		heap[#heap+1]=n; local i=#heap
		while i>1 and heap[math.floor(i/2)].f>heap[i].f do local u=math.floor(i/2); heap[i],heap[u]=heap[u],heap[i]; i=u end
	end
	local function pop()
		local top=heap[1]; local last=table.remove(heap)
		if #heap>0 then
			heap[1]=last; local i=1
			while true do
				local c=i*2; if c>#heap then break end
				if c<#heap and heap[c+1].f<heap[c].f then c+=1 end
				if heap[i].f<=heap[c].f then break end
				heap[i],heap[c]=heap[c],heap[i]; i=c
			end
		end
		return top
	end
	local function node(i,k,py)
		local key=i..","..k; local n=nodes[key]
		if n~=nil then return n end
		local x,z=from.X+i*CELL,from.Z+k*CELL
		n=false
		if x>=loX and x<=hiX and z>=loZ and z<=hiZ then
			local y=floorAt(x,z,py)
			if y and math.abs(y-py)<=1.3 and free(x,y,z) then n={i=i,k=k,pos=V3(x,y,z),g=math.huge,f=0} end
		end
		nodes[key]=n; return n
	end
	local start={i=0,k=0,pos=V3(from.X,sy,from.Z),g=0,f=0}; nodes["0,0"]=start; push(start)
	local count,found=0,nil
	while #heap>0 and count<5000 do
		local a=pop()
		if not a.done then
			a.done=true; count+=1
			local left=flat(a.pos,goal)
			if left<=2.5 or (not goalFree and left<=5.5) then found=a; break end
			for di=-1,1 do for dk=-1,1 do
				if (di~=0 or dk~=0) and (di==0 or dk==0 or (node(a.i+di,a.k,a.pos.Y) and node(a.i,a.k+dk,a.pos.Y))) then
					local b=node(a.i+di,a.k+dk,a.pos.Y)
					if b and not b.done then
						local g=a.g+flat(a.pos,b.pos)
						if g<b.g then b.g,b.from,b.f=g,a,g+flat(b.pos,goal); push(b) end
					end
				end
			end end
			if count%200==0 then task.wait(); if token~=pathToken then return end end
		end
	end
	if not found then return end
	local raw={}
	while found do table.insert(raw,1,found.pos); found=found.from end
	local function clear(a,b) -- ตัดทางตรงได้เฉพาะเมื่อตัวละครผ่านได้ตลอดเส้น
		local n=math.max(1,math.ceil((b-a).Magnitude))
		for s=1,n do local p=a:Lerp(b,s/n); if not free(p.X,p.Y,p.Z) then return false end end
		return math.abs(a.Y-b.Y)<1.3
	end
	local out,i={},1
	while i<#raw do
		local j=math.min(#raw,i+10)
		while j>i+1 and not clear(raw[i],raw[j]) do j-=1 end
		out[#out+1]=wp(raw[j]); i=j
	end
	if #out==0 then out[1]=wp(raw[1]) end
	return out
end
-- ประตูหน้า: คืนตำแหน่งประตู และทิศที่ชี้เข้าในร้าน
local function frontDoor()
	local mid=CFG.CfStart:Lerp(CFG.CfJob,0.5)
	local inward=(CFG.CfJob-CFG.CfStart)*V3(1,0,1)
	local best,bs
	for _,p in ipairs(doors) do
		if p.Parent and flat(p.Position,CFG.CfStart)<=28 and math.abs(p.Position.Y-CFG.CfStart.Y)<10 then
			local d=flat(p.Position,CFG.CfStart)+flat(p.Position,CFG.CfJob)
			if not bs or d<bs then best,bs=p,d end
		end
	end
	if not best then return mid,inward.Unit end
	local n=(best.Size.X<best.Size.Z and best.CFrame.RightVector or best.CFrame.LookVector)*V3(1,0,1)
	n=n.Unit; if n:Dot(inward)<0 then n=-n end
	return best.Position,n
end
function AF.trackSide(pos) -- เดินผ่านประตูเมื่อไร จำว่าอยู่ในหรือนอกร้าน
	local d,n=frontDoor()
	if flat(pos,d)<5 then AF.outside=((pos-d)*V3(1,0,1)):Dot(n)<0 end
end
local function isOutside(goal)
	if flat(goal,V3(-280,14,62))<12 or (state=="CF_SEND" and AF.cf and AF.cf.zone=="patio") then return true end
	for _,z in ipairs(CFG.CfZones) do
		if z.key=="patio" then for _,p in ipairs(z.pins) do if flat(goal,p)<15 then return true end end end
	end
	return false
end
local function viaDoor(from,goal,token)
	local d,n=frontDoor()
	local c=V3(d.X,from.Y,d.Z)
	local sign=AF.outside and -1 or 1 -- ฝั่งที่เรายืนอยู่
	local near,far=c+n*(3*sign),c-n*(3*sign)
	local function leg(a,b)
		return gridRoute(a,b,2.8,token,70) or (token==pathToken and gridRoute(a,b,2.1,token,70)) or nil
	end
	local first=flat(from,near)>2.5 and leg(from,near) or {}
	if token~=pathToken or not first then return nil end
	local last=leg(far,goal)
	if token~=pathToken or not last then return nil end
	first[#first+1]=wp(near); first[#first+1]=wp(far)
	for _,w in ipairs(last) do first[#first+1]=w end
	return first
end
function AF.customRoute(from,goal)
	if AF.mode~="coffee" then return nil end
	if state=="CF_START" then doorTries=0 end
	if state=="CF_JOB" then return doorRoute(from,goal) end
	if state=="CF_SEND" or state=="CF_BREW" or state=="CF_BANK" then
		local token=pathToken
		if isOutside(goal)~=(AF.outside==true) then -- ต้องเข้า/ออกร้าน: ใช้ประตูหน้าเท่านั้น
			local r=viaDoor(from,goal,token)
			if r or token~=pathToken then return r end
		end
		return gridRoute(from,goal,2.8,token) or (token==pathToken and gridRoute(from,goal,2.1,token)) or nil
	end
end
end
local function calcPath(tPos)
	local c,hrp,hum=getChar(); if not c then return end
	pathToken+=1; local my=pathToken
	pathing,moveAt = true,0
	targetPos,wpIdx,advancing,stuckT,lastPos,waypoints = tPos,2,false,0,hrp.Position,{}
	arrivedDrop,dropDoneAt,goneSince,dropSawPrompt = nil,nil,nil,false
	pcall(function() hum:MoveTo(hrp.Position) end)
	AF.noLift=false
	local custom=AF.customRoute(hrp.Position,tPos)
	if my~=pathToken then return end
	if custom then
		local _,h2=getChar(); if not h2 then pathing=false; return end
		AF.noLift,waypoints,targetPos=true,custom,custom[#custom].Position
		drawDots(h2.Position,waypoints)
		moveAt,lastPos,stuckT,pathing=tick()+0.1,h2.Position,0,false
		return
	end
	-- ลองรัศมีกว้างก่อน (เส้นทางโล่งสุด) ถ้าหาไม่ได้ค่อยลดลงทีละขั้น
	local radii={}; local r0=AF.openPath and CFG.PathRadius or 2
	for _,r in ipairs({r0,r0*0.75,r0*0.5,2}) do if r<=r0 and r>=2 and radii[#radii]~=r then radii[#radii+1]=r end end
	if #radii==0 then radii[1]=2 end
	local path,okPath
	for _,r in ipairs(radii) do
		path=PFS:CreatePath({AgentRadius=r,AgentHeight=5.0,AgentCanJump=true,AgentCanClimb=true})
		local ok=pcall(function() path:ComputeAsync(hrp.Position,tPos) end)
		if my~=pathToken then return end
		if ok and path.Status==Enum.PathStatus.Success then okPath=true; break end
	end
	if okPath then
		local conn; conn=path.Blocked:Connect(function(i)
			if my~=pathToken or not running then conn:Disconnect(); return end
			if i>=wpIdx and backoff then backoff() end
		end)
	end
	local c2,hrp2=getChar(); if not c2 then pathing=false; return end
	waypoints = okPath and widenPath(AF.smoothPath(path:GetWaypoints())) or {PathWaypoint.new(tPos,Enum.PathWaypointAction.Walk)}
	drawDots(hrp2.Position,waypoints)
	moveAt = flat(tPos,hrp2.Position)<=CFG.ArriveDist and 0 or tick()+CFG.PathShowDelay
	lastPos,stuckT,pathing = hrp2.Position,0,false
end
local lastBack=0
backoff=function()
	if backing or not running or not targetPos then return end
	if AF.mode=="coffee" then -- ไม่ถอยหลัง แค่คิดเส้นทางใหม่ (เว้นอย่างน้อย 2 วิ)
		if tick()-lastBack>=2 then lastBack=tick(); calcPath(targetPos) end
		return
	end
	if tick()-lastBack<1.5 then calcPath(targetPos); return end
	local c=getChar(); if not c then return end
	backing,lastBack=true,tick(); local my,tp=pathToken,targetPos
	task.spawn(function()
		local t0=tick(); local back
		local dt=0.016
		while tick()-t0<0.7 and my==pathToken and running do
			local c2,h2,hu2=getChar(); if not c2 then break end
			back = back or (h2.Position-h2.CFrame.LookVector*6)
			moveTo(h2,hu2,back,dt,true); dt=RunService.Heartbeat:Wait()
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
do
local lifting,liftY,liftT=false,0,0
local MAX_LIFT=10 -- สูงเกินนี้ไม่ลอยข้าม ให้เส้นทางอ้อมแทน
-- โหมดลอย: ลอยขึ้นแค่พ้นขอบบนของกำแพง/สิ่งกีดขวางตรงหน้า
function AF.glideAssist(hrp,hum,dt,tp)
	rp.FilterDescendantsInstances={player.Character,trail}
	local pos=hrp.Position
	local d=V3(tp.X-pos.X,0,tp.Z-pos.Z); if d.Magnitude<0.5 then return end; d=d.Unit
	local stand=hum.HipHeight+hrp.Size.Y/2
	local feet=pos.Y-stand
	local function blocked(h)
		local hit=workspace:Raycast(V3(pos.X,feet+h,pos.Z),d*4,rp)
		return hit and hit.Instance.CanCollide and math.abs(hit.Normal.Y)<0.6
			and not (hit.Instance.Parent and hit.Instance.Parent:FindFirstChildOfClass("Humanoid"))
	end
	local wall=blocked(1) or blocked(2.5)
	if wall then
		for h=1.5,MAX_LIFT,0.5 do -- ไล่หาความสูงแรกที่โล่ง = ขอบบนของกำแพง
			if not blocked(h) then
				local y=feet+h+stand+0.3
				if not lifting then liftT,liftY,lifting=tick(),y,true else liftY=math.max(liftY,y) end
				break
			end
		end
	end
	if lifting then
		local y=pos.Y
		if y<liftY-0.05 then hrp.CFrame=hrp.CFrame+V3(0,math.min(24*dt,liftY-y),0) end
		local v=hrp.AssemblyLinearVelocity; hrp.AssemblyLinearVelocity=V3(v.X,0,v.Z)
		if (not wall and y>=liftY-0.4 and workspace:Raycast(pos+d*2,V3(0,-(stand+4),0),rp)) or tick()-liftT>2.5 then lifting,liftY=false,0 end
	end
end
end
local P={GO_START=CFG.StartPos,GO_JOB=CFG.JobPos,GO_BANK1=CFG.BankPos1,GO_BANK2=CFG.BankPos2,GO_ATM=CFG.AtmPos,GO_SHOP=CFG.AtmPos}
local function goNext(nextState,customPos,delaySec)
	if not running or advancing then return end; advancing,boxPressCount=true,0
	task.delay(delaySec or 0.3, function()
		advancing=false; if not running then return end; state=nextState; local _,hrp=getChar()
		if nextState=="GO_DROP" then
			local found,fpr; if hrp then found,fpr=findShelf(hrp.Position) end
			local spot = customPos or found or CFG.DropSpots[dropIdx] or CFG.DropSpots[1]
			dropFromShelf = (found~=nil) and (spot==found); dropPrompt = dropFromShelf and fpr or nil
			calcPath(spot)
		else calcPath(customPos or nextState=="GO_BOX2" and boxPos() or nextState=="GO_SHOP" and dollyTarget and dollyTarget.pos or P[nextState]) end
	end)
end
local function resetCarry()
	boxesHeld,peakSeen,extraTries,lastDropPos,boxPressCount,jobTries = 0,0,0,nil,0,0
	arrivedDrop,dropDoneAt,goneSince,dropSawPrompt,dropFromShelf,dropPrompt = nil,nil,nil,false,false,nil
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
-- เรียกเมื่อได้งานแล้ว: ตรวจเงินครั้งเดียว ถ้าต้องซื้อรถเข็นก็ไป ATM/ร้านก่อน ไม่งั้นไปรับกล่องต่อ
function AF.afterJob(delay)
	if advancing then return end
	if not AF.moneyChecked then
		AF.moneyChecked=true
		local d=needDolly()
		if d then
			dollyTarget,buyTries=d,0
			local atm=(getMoney() or money)<d.price
			goNext(atm and "GO_ATM" or "GO_SHOP",nil,delay); return
		end
	end
	goNext("GO_BOX2",nil,delay)
end
local function setFarm(on)
	running=on; applyHold(); forceJob=on; jobNeed=CFG.JobHoldsFirst
	if on then
		for _,p in ipairs(doors) do applyDoorPass(p) end
		resetCarry(); dropIdx,moneyAt = 1,tick()
		-- ถึงจุดเริ่มแล้วรับงานก่อนเสมอ แล้วค่อยตรวจเงิน/รถเข็นหลังได้งาน (ดู AF.afterJob)
		AF.moneyChecked,dollyTarget,buyTries = false,nil,0
		AF.cf={}
		if AF.mode=="coffee" then state="CF_START"; calcPath(CFG.CfStart)
		else state="GO_START"; calcPath(CFG.StartPos) end -- ไปจุดเริ่มต้นก่อน ยังไม่เปิดระบบฟาร์ม
	else
		state,targetPos,waypoints,wpIdx = "IDLE",nil,{},2
		resetCarry(); trail:ClearAllChildren()
		local _,hrp,hum=getChar(); if hum then pcall(function() hum.WalkSpeed=16; hum:MoveTo(hrp.Position) end) end
	end
end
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
local TS=S"TweenService"
AF.lang,AF.texts,AF.earned,AF.resets = "th",{},0,0
AF.EN={
["ตัวช่วยกดมินิเกมอัตโนมัติ"]="Auto minigame helper",["ส่งปุ่ม E ตอนกดมินิเกม"]="Send key E on minigame",["ฟาร์มกาแฟ ☕"]="Coffee farm ☕",["กดมินิเกมอัตโนมัติ"]="Auto minigame",["จังหวะกด (วง/ทอง)"]="Press timing (ring/gold)",
["โหมดกาแฟ ☕"]="Coffee mode ☕",["รีเซ็ตตัวละครถ้าเงินไม่เข้า (วิ)"]="Reset if no money (sec)",

["ออโต้ฟาร์มกาแฟ ☕"]="Coffee auto farm ☕",["กำลังเล่นมินิเกมชงกาแฟ"]="Playing coffee minigame",["กำลังชงกาแฟ"]="Making coffee",["กำลังเดินไปชงกาแฟ"]="Going to coffee machine",["กำลังส่งกาแฟ"]="Delivering coffee",
["ตัวละครกำลังทำอะไร"]="Current action",["รีเซ็ตตัวละครถ้าเงินไม่เข้าตามเวลาที่ตั้ง"]="Reset if no money in set time",["คนในเซิร์ฟเวอร์"]="Players in server",
["กำลังรีเซ็ตตัวละคร"]="Resetting character",["ปิดระบบฟาร์มอยู่"]="Auto farm is off",["กำลังรอเกิดใหม่"]="Waiting to respawn",["กำลังเดินไปจุดเริ่มต้น"]="Going to start point",
["กำลังรับงาน"]="Taking the job",["กำลังเดินไปรับงาน"]="Going to the job",["กำลังฟาร์ม : รับกล่อง"]="Farming: picking up box",["กำลังฟาร์ม : เดินไปรับกล่อง"]="Farming: going to boxes",
["กำลังฟาร์ม : วางกล่อง"]="Farming: placing box",["กำลังฟาร์ม : เดินไปวางกล่อง"]="Farming: carrying box",["กำลังฝากเงิน"]="Depositing",["กำลังเดินไปฝากเงิน"]="Going to deposit",
["กำลังถอนเงิน"]="Withdrawing",["กำลังเดินไปถอนเงิน"]="Going to withdraw",["กำลังซื้อรถเข็น"]="Buying dolly",["กำลังเดินไปซื้อรถเข็น"]="Going to buy dolly",["กำลังเตรียมตัว"]="Preparing",
["ยังไม่เริ่มจับเวลา"]="Timer not started",["เหลือ %d วินาที"]="%d seconds left",["%d / %d คน"]="%d / %d players",
["แตะครั้งเดียว"]="Instant tap",["ซื้อรถเข็น"]="Buy dolly",["ฝากเมื่อเงิน ≥"]="Deposit when money ≥",
["โหมด %d : %s (x%s)  ›"]="Mode %d : %s (x%s)  ›",["มือถือกล่อง"]="Carry by hand",["รถเข็นกล่อง"]="Box dolly",["รถเข็นลัง"]="Crate dolly",
["ภาษา"]="Language",["การเคลื่อนที่"]="Movement",["งาน / เกิดใหม่"]="Job / Respawn",["อื่นๆ"]="Other",
["ลอยตัว"]="Glide",["เดิน"]="Walk",["วิ่ง (Shift) - โหมดเดิน"]="Sprint (Shift) - walk mode",["ความเร็วตอนลอย"]="Glide speed",
["เส้นทางโล่ง (เลี่ยงขอบ)"]="Open path (avoid edges)",["ความกว้างเส้นทาง"]="Path width",["โดนเทเลพอร์ต = หาทางใหม่"]="Repath after teleport",
["รับงานตอนเข้าแมพ (รอบ)"]="Job holds on join",["รับงานหลังตาย (รอบ)"]="Job holds after death",["เกิดใหม่อัตโนมัติ"]="Auto respawn",
["คัดลอกข้อมูลจุดวาง (ส่งให้ผู้ช่วย)"]="Copy drop spot info (for helper)",["✓ คัดลอกแล้ว"]="✓ Copied",["พิมพ์ไว้ใน Console แล้ว"]="Printed to Console",
["เงินที่หาได้"]="Money earned",["เฉลี่ยต่อชั่วโมง"]="Average per hour",["เวลาฟาร์ม"]="Farm time",["รีเซ็ตเพราะเงินไม่เข้า"]="No-money resets",["รายได้ต่อนาที (20 นาทีล่าสุด)"]="Income per minute (last 20 min)",["%d ครั้ง"]="%d times",
}
function AF.tr(t) return AF.lang=="en" and AF.EN[t] or t end
function AF.loc(o,t) table.insert(AF.texts,{o,t}); o.Text=AF.tr(t); return o end
local function mk(cls,props,corner)
	local o=Instance.new(cls)
	if cls:find("^Text") then o.Font,o.TextSize,o.TextColor3 = Enum.Font.GothamBold,14,C(236,236,240) end
	for k,v in pairs(props) do o[k]=v end
	if corner then Instance.new("UICorner",o).CornerRadius=UDim.new(0,corner) end
	return o
end
local function stroke(o,col,th) local s=Instance.new("UIStroke"); s.Color,s.Thickness,s.ApplyStrokeMode=col,th or 1,Enum.ApplyStrokeMode.Border; s.Parent=o; return s end
function AF.frame(o,th)
	local st=stroke(o,C(255,255,255),th or 1.4)
	local g=Instance.new("UIGradient"); g.Rotation=35
	g.Color=ColorSequence.new({ColorSequenceKeypoint.new(0,C(90,140,255)),ColorSequenceKeypoint.new(0.5,C(58,64,96)),ColorSequenceKeypoint.new(1,C(70,200,110))})
	g.Parent=st; table.insert(AF.grads,g)
	return o
end
local function vlist(o,pad) local l=Instance.new("UIListLayout"); l.Padding,l.SortOrder,l.HorizontalAlignment=UDim.new(0,pad),Enum.SortOrder.LayoutOrder,Enum.HorizontalAlignment.Center; l.Parent=o; return l end
local function padding(o,t,b,l,r) local p=Instance.new("UIPadding"); p.PaddingTop,p.PaddingBottom,p.PaddingLeft,p.PaddingRight=UDim.new(0,t),UDim.new(0,b),UDim.new(0,l),UDim.new(0,r); p.Parent=o end
local pg = player.PlayerGui
if pg:FindFirstChild("HoodSideAutoFarmUI") then pg.HoodSideAutoFarmUI:Destroy() end
if pg:FindFirstChild("ISoGodToggle") then pg.ISoGodToggle:Destroy() end

local BG,SIDE,CARD,CARD2,LINE,TXT,SUB,ON,OFF = C(14,15,22),C(21,23,34),C(29,32,46),C(43,47,66),C(62,68,94),C(236,236,240),C(150,150,162),C(70,200,110),C(74,74,82)
local frame=mk("Frame",{Size=UDim2.fromOffset(500,0),AutomaticSize=Enum.AutomaticSize.Y,AnchorPoint=Vector2.new(0.5,0),Position=UDim2.new(0.5,0,0,8),BackgroundColor3=BG,Active=true,Draggable=true,
	Parent=mk("ScreenGui",{Name="HoodSideAutoFarmUI",ResetOnSpawn=false,IgnoreGuiInset=true,Parent=pg})},14)
AF.frame(frame,2.2); vlist(frame,0)
do -- ย่ออัตโนมัติให้พอดีจอมือถือ
	local sc=Instance.new("UIScale"); sc.Parent=frame
	local function fit() local v=workspace.CurrentCamera.ViewportSize; if v.X>100 then sc.Scale=math.min(1,(v.X-16)/500,(v.Y-16)/316) end end
	fit(); workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
end

-- แถบหัว
local topBar=mk("Frame",{Size=UDim2.new(1,0,0,64),BackgroundTransparency=1,LayoutOrder=1,Parent=frame})
do
	-- แบนเนอร์จางๆ เป็นพื้นหลังหัว (เฟดลงด้านล่าง)
	local banner=mk("ImageLabel",{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,Image=AF.logo,ScaleType=Enum.ScaleType.Crop,ImageTransparency=0.55,Parent=topBar},14)
	local g=Instance.new("UIGradient"); g.Rotation=90
	g.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0.1),NumberSequenceKeypoint.new(1,1)}); g.Parent=banner
	-- โลโก้วงกลม + วงแหวนไล่สีหมุนได้
	local ring=mk("Frame",{Size=UDim2.fromOffset(46,46),Position=UDim2.fromOffset(12,9),BackgroundColor3=BG,Parent=topBar},23)
	local ringStroke=stroke(ring,C(255,255,255),2.5)
	local ringGrad=Instance.new("UIGradient"); ringGrad.Color=ColorSequence.new({ColorSequenceKeypoint.new(0,C(70,200,110)),ColorSequenceKeypoint.new(0.5,C(90,140,255)),ColorSequenceKeypoint.new(1,C(70,200,110))}); ringGrad.Parent=ringStroke
	mk("ImageLabel",{Size=UDim2.fromOffset(38,38),Position=UDim2.fromOffset(4,4),BackgroundColor3=CARD,Image=AF.logo,ScaleType=Enum.ScaleType.Crop,Parent=ring},19)
	RunService.RenderStepped:Connect(function(dt) ringGrad.Rotation=(ringGrad.Rotation+100*dt)%360 end)
end
mk("TextLabel",{Size=UDim2.new(1,-120,0,22),Position=UDim2.fromOffset(70,11),BackgroundTransparency=1,TextXAlignment=Enum.TextXAlignment.Left,Text="HOOD SIDE AUTOFARM  v21",TextSize=18,Parent=topBar})
local lbl=mk("TextLabel",{Size=UDim2.new(1,-120,0,16),Position=UDim2.fromOffset(70,37),BackgroundTransparency=1,TextXAlignment=Enum.TextXAlignment.Left,Text="IDLE",TextColor3=SUB,TextSize=12,Font=Enum.Font.Gotham,TextTruncate=Enum.TextTruncate.AtEnd,Parent=topBar})
local minBtn=mk("TextButton",{Size=UDim2.fromOffset(34,34),Position=UDim2.new(1,-46,0,15),BackgroundColor3=CARD,TextSize=16,Text="−",Parent=topBar},8)
for _,c in ipairs(topBar:GetChildren()) do
	if c:IsA("TextLabel") and c.Text=="HOOD SIDE AUTOFARM  v21" then
		c.TextColor3=C(255,255,255)
		local g=Instance.new("UIGradient"); g.Color=ColorSequence.new(C(120,170,255),C(110,235,160)); g.Parent=c
	end
end
RunService.RenderStepped:Connect(function(dt) for _,g in ipairs(AF.grads) do g.Rotation=(g.Rotation+50*dt)%360 end end)
local sep=mk("Frame",{Size=UDim2.new(1,-24,0,1),Position=UDim2.new(0,12,1,-1),BackgroundColor3=LINE,BorderSizePixel=0,Parent=topBar})

-- ตัวหลัก: เมนูหมวดหมู่ซ้าย + หน้าเนื้อหาขวา
local main=mk("Frame",{Size=UDim2.new(1,0,0,252),BackgroundTransparency=1,LayoutOrder=2,Parent=frame})
local side=mk("Frame",{Size=UDim2.new(0,62,1,-12),Position=UDim2.fromOffset(8,6),BackgroundColor3=SIDE,Parent=main},10)
padding(side,6,6,6,6); AF.frame(side); vlist(side,4)
local holder=mk("Frame",{Size=UDim2.new(1,-86,1,-12),Position=UDim2.fromOffset(78,6),BackgroundTransparency=1,Parent=main})

local pages,tabs,curPage,order = {},{},nil,0
local function nxt() order+=1; return order end
local function selectTab(i)
	for k,p in ipairs(pages) do
		p.Visible=(k==i)
		local t=tabs[k]
		t.btn.BackgroundTransparency = (k==i) and 0 or 1
		t.btn.ImageTransparency = 0
		t.icon.ImageTransparency = (k==i) and 0 or 0.45
		t.bar.Visible = (k==i)
	end
end
local function newPage(iconId)
	local p=mk("ScrollingFrame",{Size=UDim2.new(1,0,1,0),BackgroundTransparency=1,BorderSizePixel=0,ScrollBarThickness=3,ScrollBarImageColor3=LINE,
		AutomaticCanvasSize=Enum.AutomaticSize.Y,CanvasSize=UDim2.new(),Visible=false,Parent=holder})
	padding(p,3,4,0,6); vlist(p,6)
	local i=#pages+1; pages[i]=p; curPage=p
	local b=mk("ImageButton",{Size=UDim2.new(1,0,0,50),BackgroundColor3=CARD2,BackgroundTransparency=1,Image="",AutoButtonColor=false,LayoutOrder=i,Parent=side},10)
	local icon=mk("ImageLabel",{Size=UDim2.fromOffset(32,32),Position=UDim2.new(0.5,-16,0.5,-16),BackgroundTransparency=1,ScaleType=Enum.ScaleType.Fit,Image="rbxthumb://type=Asset&id="..iconId.."&w=150&h=150",Parent=b})
	local bar=mk("Frame",{Size=UDim2.fromOffset(3,16),Position=UDim2.new(0,0,0.5,-8),BackgroundColor3=ON,BorderSizePixel=0,Visible=false,Parent=b},2)
	Instance.new("UICorner",icon).CornerRadius=UDim.new(0,8)
	AF.frame(mk("Frame",{Size=UDim2.fromOffset(42,42),Position=UDim2.new(0.5,-21,0.5,-21),BackgroundTransparency=1,Parent=b},11),2)
	tabs[i]={btn=b,bar=bar,icon=icon}
	b.MouseButton1Click:Connect(function() selectTab(i) end)
	return p
end
function AF.header(t)
	local h=mk("Frame",{Size=UDim2.new(1,-4,0,24),BackgroundTransparency=1,LayoutOrder=nxt(),Parent=curPage})
	local bar=mk("Frame",{Size=UDim2.fromOffset(4,16),Position=UDim2.fromOffset(2,4),BackgroundColor3=C(255,255,255),BorderSizePixel=0,Parent=h},2)
	local g=Instance.new("UIGradient"); g.Rotation=90; g.Color=ColorSequence.new(C(90,140,255),C(70,200,110)); g.Parent=bar
	AF.loc(mk("TextLabel",{Size=UDim2.new(1,-16,1,0),Position=UDim2.fromOffset(14,0),BackgroundTransparency=1,TextXAlignment=Enum.TextXAlignment.Left,TextColor3=C(150,175,255),TextSize=14,Parent=h}),t)
end
function AF.subMenu(t) -- เมนูย่อยพับ/ขยายได้ คืนค่ากรอบที่ใส่แถวต่าง ๆ ลงไป
	local page=curPage
	local hb=mk("TextButton",{Size=UDim2.new(1,-4,0,40),BackgroundColor3=CARD2,Text="",AutoButtonColor=false,LayoutOrder=nxt(),Parent=page},10)
	AF.frame(hb,1.6)
	AF.loc(mk("TextLabel",{Size=UDim2.new(1,-54,1,0),Position=UDim2.fromOffset(14,0),BackgroundTransparency=1,TextXAlignment=Enum.TextXAlignment.Left,TextColor3=TXT,TextSize=15,Parent=hb}),t)
	local ar=mk("TextLabel",{Size=UDim2.fromOffset(30,40),Position=UDim2.new(1,-38,0,0),BackgroundTransparency=1,Text="▲",TextColor3=SUB,TextSize=14,Parent=hb})
	local box=mk("Frame",{Size=UDim2.new(1,-4,0,0),AutomaticSize=Enum.AutomaticSize.Y,BackgroundTransparency=1,LayoutOrder=nxt(),Parent=page})
	vlist(box,6)
	hb.MouseButton1Click:Connect(function() box.Visible=not box.Visible; ar.Text=box.Visible and "▲" or "▼" end)
	return box
end
local function row(h) return AF.frame(mk("Frame",{Size=UDim2.new(1,-4,0,h or 44),BackgroundColor3=CARD,LayoutOrder=nxt(),Parent=curPage},10)) end
local function rowText(r,t) return AF.loc(mk("TextLabel",{Size=UDim2.new(1,-84,1,0),Position=UDim2.fromOffset(12,0),BackgroundTransparency=1,TextXAlignment=Enum.TextXAlignment.Left,Text=t,TextColor3=TXT,TextSize=14,Parent=r}),t) end

local refreshers={}
local function toggle(text,get,set)
	local r=row(); rowText(r,text)
	local track=mk("TextButton",{Size=UDim2.fromOffset(46,24),Position=UDim2.new(1,-58,0.5,-12),Text="",AutoButtonColor=false,BackgroundColor3=OFF,Parent=r},12)
	local knob=mk("Frame",{Size=UDim2.fromOffset(20,20),Position=UDim2.fromOffset(2,2),BackgroundColor3=C(246,246,250),Parent=track},10)
	local function refresh()
		local on=get()
		TS:Create(knob,TweenInfo.new(0.16,Enum.EasingStyle.Quad),{Position=on and UDim2.fromOffset(24,2) or UDim2.fromOffset(2,2)}):Play()
		TS:Create(track,TweenInfo.new(0.16),{BackgroundColor3=on and ON or OFF}):Play()
	end
	track.MouseButton1Click:Connect(function() set(not get()); refresh() end)
	table.insert(refreshers,refresh); refresh()
	AF.toggles=AF.toggles or {}; AF.toggles[text]={get=get,set=set}
end
local function numBox(text,key)
	local r=row(); rowText(r,text)
	local tb=mk("TextBox",{Size=UDim2.fromOffset(64,26),Position=UDim2.new(1,-74,0.5,-13),BackgroundColor3=CARD2,Text=tostring(CFG[key]),ClearTextOnFocus=false,TextSize=12,Parent=r},7)
	stroke(tb,LINE,1)
	tb.FocusLost:Connect(function() local n=tonumber(tb.Text); if n and n>=1 then CFG[key]=math.floor(n) end; tb.Text=tostring(CFG[key]) end)
	AF.nums=AF.nums or {}; AF.nums[key]=tb
end
local function buyOn() for _,d in ipairs(CFG.Dollies) do if d.on then return true end end return false end
local modeColors={C(70,200,110),C(240,190,70),C(110,160,255)}

-- หมวด: สถานะ
newPage("76707788586151")
do
	local function card(parent,title,props)
		local f=mk("Frame",{BackgroundColor3=CARD,Parent=parent},12); for k,v in pairs(props) do f[k]=v end
		AF.frame(f)
		mk("TextLabel",{Size=UDim2.new(1,-24,0,16),Position=UDim2.fromOffset(12,7),BackgroundTransparency=1,TextXAlignment=Enum.TextXAlignment.Left,Text=title,TextColor3=SUB,TextSize=12,Parent=f})
		AF.loc(f:FindFirstChildOfClass("TextLabel"),title)
		local val=mk("TextLabel",{Size=UDim2.new(1,-24,0,26),Position=UDim2.fromOffset(12,26),BackgroundTransparency=1,TextXAlignment=Enum.TextXAlignment.Left,Text="-",TextSize=18,TextTruncate=Enum.TextTruncate.AtEnd,Parent=f})
		return val,f
	end
	local act=card(curPage,"ตัวละครกำลังทำอะไร",{Size=UDim2.new(1,-4,0,62),LayoutOrder=nxt()})
	local timer,tf=card(curPage,"รีเซ็ตตัวละครถ้าเงินไม่เข้าตามเวลาที่ตั้ง",{Size=UDim2.new(1,-4,0,70),LayoutOrder=nxt()})
	local barBg=mk("Frame",{Size=UDim2.new(1,-24,0,6),Position=UDim2.new(0,12,1,-12),BackgroundColor3=CARD2,BorderSizePixel=0,Parent=tf},3)
	local bar=mk("Frame",{Size=UDim2.fromScale(1,1),BackgroundColor3=ON,BorderSizePixel=0,Parent=barBg},3)
	local pair=mk("Frame",{Size=UDim2.new(1,-4,0,60),BackgroundTransparency=1,LayoutOrder=nxt(),Parent=curPage})
	local fpsVal=card(pair,"FPS",{Size=UDim2.new(0.5,-4,1,0)})
	local plrVal=card(pair,"คนในเซิร์ฟเวอร์",{Size=UDim2.new(0.5,-4,1,0),Position=UDim2.new(0.5,4,0,0)})
	do
		local rf=row(); rowText(rf,"รีเซ็ตตัวละครถ้าเงินไม่เข้า (วิ)")
		local tb=mk("TextBox",{Size=UDim2.fromOffset(64,26),Position=UDim2.new(1,-74,0.5,-13),BackgroundColor3=CARD2,Text=tostring(CFG.NoMoneyTimeout),ClearTextOnFocus=false,TextColor3=TXT,TextSize=13,Parent=rf},7)
		stroke(tb,LINE,1)
		tb.FocusLost:Connect(function() local n=tonumber(tb.Text); if n and n>=10 and n<=600 then CFG.NoMoneyTimeout=n end; tb.Text=tostring(CFG.NoMoneyTimeout) end)
	end

	local function activity()
		if killing then return "กำลังรีเซ็ตตัวละคร" end
		if not running then return "ปิดระบบฟาร์มอยู่" end
		if state=="RESPAWN" then return "กำลังรอเกิดใหม่" end
		local _,hrp=getChar()
		local near=hrp and targetPos and flat(targetPos,hrp.Position)<=CFG.ArriveDist
		if state=="GO_START" or state=="CF_START" then return "กำลังเดินไปจุดเริ่มต้น" end
		if state=="CF_JOB" then return near and "กำลังรับงาน" or "กำลังเดินไปรับงาน" end
		if state=="CF_BREW" then return (AF.cf and AF.cf.game) and "กำลังเล่นมินิเกมชงกาแฟ" or near and "กำลังชงกาแฟ" or "กำลังเดินไปชงกาแฟ" end
		if state=="CF_SEND" then return "กำลังส่งกาแฟ" end
		if state=="GO_JOB" then return near and "กำลังรับงาน" or "กำลังเดินไปรับงาน" end
		if state=="GO_BOX2" then return near and "กำลังฟาร์ม : รับกล่อง" or "กำลังฟาร์ม : เดินไปรับกล่อง" end
		if state=="GO_DROP" then return near and "กำลังฟาร์ม : วางกล่อง" or "กำลังฟาร์ม : เดินไปวางกล่อง" end
		if state=="GO_BANK1" or state=="GO_BANK2" then return bankBusy and "กำลังฝากเงิน" or "กำลังเดินไปฝากเงิน" end
		if state=="GO_ATM" then return tradeBusy and "กำลังถอนเงิน" or "กำลังเดินไปถอนเงิน" end
		if state=="GO_SHOP" then return tradeBusy and "กำลังซื้อรถเข็น" or "กำลังเดินไปซื้อรถเข็น" end
		return "กำลังเตรียมตัว"
	end
	local frames,since=0,tick()
	RunService.RenderStepped:Connect(function()
		frames+=1
		local e=tick()-since
		if e<0.5 then return end
		local fps=math.floor(frames/e+0.5); frames,since=0,tick()
		fpsVal.Text=tostring(fps); fpsVal.TextColor3=fps>=45 and ON or fps>=25 and C(240,190,70) or C(240,90,90)
		local ps=S"Players"; plrVal.Text=AF.tr("%d / %d คน"):format(#ps:GetPlayers(),ps.MaxPlayers)
		act.Text=AF.tr(activity())
		if not running or state=="GO_START" or state=="CF_START" or state=="RESPAWN" or killing then
			timer.Text=AF.tr("ยังไม่เริ่มจับเวลา"); timer.TextColor3=SUB; bar.Size=UDim2.fromScale(1,1); bar.BackgroundColor3=OFF
		else
			local left=math.max(0,CFG.NoMoneyTimeout-(tick()-moneyAt))
			local col=left>15 and ON or C(240,90,90)
			timer.Text=AF.tr("เหลือ %d วินาที"):format(math.ceil(left)); timer.TextColor3=col
			bar.Size=UDim2.fromScale(left/CFG.NoMoneyTimeout,1); bar.BackgroundColor3=col
		end
	end)
end

-- หมวด: ฟาร์ม
newPage("88546478074509")
local boxBtn=mk("TextButton",{Size=UDim2.new(1,0,0,46),BackgroundColor3=CARD2,TextSize=14,LayoutOrder=nxt(),Parent=curPage},10)
local boxStroke=stroke(boxBtn,ON,1.4)
toggle("Auto Farm",function() return running and AF.mode~="coffee" end,function(v) AF.mode="box"; setFarm(v); task.defer(AF.sync) end)
toggle("แตะครั้งเดียว",function() return tapMode end,function(v) tapMode=v; applyHold() end)

-- หมวด: การเงิน
toggle("ซื้อรถเข็น",buyOn,function(v)
	for _,d in ipairs(CFG.Dollies) do d.on=v end
	dAt=0
	if running and not v and (state=="GO_ATM" or state=="GO_SHOP") then dollyTarget,tradeBusy=nil,false; goNext("GO_JOB",nil,0.1) end
end)
numBox("ฝากเมื่อเงิน ≥","BankTh")
do -- เมนูย่อย: ฟาร์มกาแฟ (รวมสวิตช์ฟาร์มกับตัวกดมินิเกมอัตโนมัติ)
	local page=curPage
	curPage=AF.subMenu("ฟาร์มกาแฟ ☕")
	toggle("ออโต้ฟาร์มกาแฟ ☕",function() return running and AF.mode=="coffee" end,function(v) AF.mode="coffee"; setFarm(v); task.defer(AF.sync) end)
	toggle("กดมินิเกมอัตโนมัติ",function() return AF.mg.AutoOnUI end,function(v) AF.mg.AutoOnUI=v; if not v and AF.mgLbl then AF.mgLbl.Text="Status: IDLE" end end)
	toggle("ส่งปุ่ม E ตอนกดมินิเกม",function() return AF.mg.UseKeyE end,function(v) AF.mg.UseKeyE=v end)
	local sr=row(32)
	AF.mgLbl=mk("TextLabel",{Size=UDim2.new(1,-20,1,0),Position=UDim2.fromOffset(10,0),BackgroundTransparency=1,TextXAlignment=Enum.TextXAlignment.Left,Text="Status: READY",TextColor3=C(140,220,255),Font=Enum.Font.Code,TextSize=13,Parent=sr})
	curPage=page
end

-- หมวด: กราฟ
newPage("98568607069765")
do
	local function stat(title)
		local f=row(40); rowText(f,title)
		return mk("TextLabel",{Size=UDim2.new(0,150,1,0),Position=UDim2.new(1,-162,0,0),BackgroundTransparency=1,TextXAlignment=Enum.TextXAlignment.Right,Text="-",TextColor3=ON,TextSize=16,Parent=f})
	end
	local earned,rate,time,resets=stat("เงินที่หาได้"),stat("เฉลี่ยต่อชั่วโมง"),stat("เวลาฟาร์ม"),stat("รีเซ็ตเพราะเงินไม่เข้า")
	local box=row(120)
	AF.loc(mk("TextLabel",{Size=UDim2.new(1,-24,0,18),Position=UDim2.fromOffset(12,6),BackgroundTransparency=1,TextXAlignment=Enum.TextXAlignment.Left,TextColor3=SUB,TextSize=12,Parent=box}),"รายได้ต่อนาที (20 นาทีล่าสุด)")
	local area=mk("Frame",{Size=UDim2.new(1,-24,1,-36),Position=UDim2.fromOffset(12,28),BackgroundTransparency=1,Parent=box})
	local bars,data={},{}
	for i=1,20 do data[i]=0; bars[i]=mk("Frame",{AnchorPoint=Vector2.new(0,1),Position=UDim2.new((i-1)/20,1,1,0),Size=UDim2.new(1/20,-3,0,2),BackgroundColor3=ON,BorderSizePixel=0,Parent=area},2) end
	task.spawn(function()
		local secs,prev,mark=0,tick(),0
		while task.wait(1) do
			local now=tick()
			if running then
				local before=math.floor(secs/60); secs+=now-prev
				if math.floor(secs/60)>before then table.remove(data,1); data[20]=0 end
			end
			prev=now
			data[20]+=AF.earned-mark; mark=AF.earned
			local top=1; for _,v in ipairs(data) do top=math.max(top,v) end
			for i,v in ipairs(data) do bars[i].Size=UDim2.new(1/20,-3,v/top,v>0 and 0 or 2) end
			earned.Text="$"..math.floor(AF.earned)
			rate.Text="$"..(secs>=1 and math.floor(AF.earned/secs*3600) or 0)
			time.Text=("%02d:%02d:%02d"):format(math.floor(secs/3600),math.floor(secs/60)%60,math.floor(secs)%60)
			resets.Text=AF.tr("%d ครั้ง"):format(AF.resets)
		end
	end)
end

-- หมวด: ตั้งค่า
newPage("120571781673658")
local function header(t) AF.header(t) end
header("ภาษา")
do
	local langs={{id="th",name="ไทย",icon="100273995922485"},{id="en",name="English",icon="114729597045146"}}
	local function item(h)
		local b=mk("TextButton",{Size=UDim2.new(1,-4,0,h),BackgroundColor3=CARD,Text="",LayoutOrder=nxt(),Parent=curPage},10)
		local img=mk("ImageLabel",{Size=UDim2.fromOffset(34,26),Position=UDim2.new(0,10,0.5,-13),BackgroundTransparency=1,ScaleType=Enum.ScaleType.Fit,Parent=b})
		local name=mk("TextLabel",{Size=UDim2.new(1,-90,1,0),Position=UDim2.fromOffset(54,0),BackgroundTransparency=1,TextXAlignment=Enum.TextXAlignment.Left,Parent=b})
		return b,img,name
	end
	local head,hImg,hName=item(44); stroke(head,LINE,1)
	local arrow=mk("TextLabel",{Size=UDim2.fromOffset(24,24),Position=UDim2.new(1,-34,0.5,-12),BackgroundTransparency=1,Text="▼",TextColor3=SUB,Parent=head})
	local options,open={},false
	local function thumb(id) return "rbxthumb://type=Asset&id="..id.."&w=150&h=150" end
	local function show()
		for _,l in ipairs(langs) do if l.id==AF.lang then hImg.Image,hName.Text=thumb(l.icon),l.name end end
		for _,o in ipairs(options) do o.Visible=open end
		arrow.Text=open and "▲" or "▼"
	end
	for _,l in ipairs(langs) do
		local b,img,name=item(40); img.Image,name.Text=thumb(l.icon),l.name; b.BackgroundColor3=CARD2; table.insert(options,b)
		b.MouseButton1Click:Connect(function()
			AF.lang,open=l.id,false
			for _,e in ipairs(AF.texts) do e[1].Text=AF.tr(e[2]) end
			show(); AF.sync()
		end)
	end
	head.MouseButton1Click:Connect(function() open=not open; show() end)
	show()
end

-- หมวด: เคลื่อนที่
header("การเคลื่อนที่")
do -- เลือกระบบเคลื่อนที่: ลอยตัว / เดิน
	local r=row(40)
	local function seg(txt,x,isGlide)
		local b=mk("TextButton",{Size=UDim2.new(0.5,-10,1,-12),Position=UDim2.new(x,x==0 and 6 or 4,0,6),Text="",TextSize=12,AutoButtonColor=false,Parent=r},8)
		AF.loc(b,txt)
		local function refresh() local on=(glideOn==isGlide); b.BackgroundColor3=on and ON or CARD2; b.TextColor3=on and C(10,10,12) or SUB end
		b.MouseButton1Click:Connect(function()
			if glideOn==isGlide then return end
			glideOn=isGlide
			local _,hr,hm=getChar(); if hm then pcall(function() hm:MoveTo(hr.Position) end) end
			for _,f in ipairs(refreshers) do f() end
		end)
		table.insert(refreshers,refresh); refresh()
	end
	seg("ลอยตัว",0,true); seg("เดิน",0.5,false)
end
toggle("วิ่ง (Shift) - โหมดเดิน",function() return sprintOn end,function(v) sprintOn=v end)
numBox("ความเร็วตอนลอย","GlideSpeed")
toggle("เส้นทางโล่ง (เลี่ยงขอบ)",function() return AF.openPath end,function(v) AF.openPath=v; if running and targetPos then calcPath(targetPos) end end)
numBox("ความกว้างเส้นทาง","PathRadius")
toggle("โดนเทเลพอร์ต = หาทางใหม่",function() return AF.tpGuard end,function(v) AF.tpGuard=v end)
toggle("โดนตีแล้วสวนกลับ",function() return AF.counterOn~=false end,function(v) AF.counterOn=v end)

-- หมวด: งาน / เกิดใหม่
header("งาน / เกิดใหม่")
numBox("รับงานตอนเข้าแมพ (รอบ)","JobHoldsFirst")
numBox("รับงานหลังตาย (รอบ)","JobHolds")
toggle("เกิดใหม่อัตโนมัติ",function() return autoRespawn end,function(v) autoRespawn=v end)

-- หมวด: อื่นๆ
header("อื่นๆ")
do
	local r=row(34)
	local b=mk("TextButton",{Size=UDim2.new(1,0,1,0),BackgroundTransparency=1,Text="คัดลอกข้อมูลจุดวาง (ส่งให้ผู้ช่วย)",TextColor3=SUB,TextSize=12,Parent=r})
	AF.loc(b,"คัดลอกข้อมูลจุดวาง (ส่งให้ผู้ช่วย)")
	b.MouseButton1Click:Connect(function()
		local txt=dropReport(); warn(txt)
		local cp=setclipboard or toclipboard; local ok=cp and pcall(cp,txt)
		b.Text=AF.tr(ok and "✓ คัดลอกแล้ว" or "พิมพ์ไว้ใน Console แล้ว")
		task.delay(2,function() b.Text=AF.tr("คัดลอกข้อมูลจุดวาง (ส่งให้ผู้ช่วย)") end)
	end)
end

;(function() -- ปิดชื่อ + บันทึกการตั้งค่า (แท็บตั้งค่า)
	local FILE="ISoGod_settings.json"
	local Http=game:GetService("HttpService")
	AF.hideName,AF.hideText=true,"•••••"
	local originals={}
	local function restoreAll()
		for l,o in pairs(originals) do if l.Parent then l.Text=o end end
		table.clear(originals)
	end
	local function fix(l)
		if not (l:IsA("TextLabel") or l:IsA("TextButton")) or l:FindFirstAncestor("LocalNameTag") then return end
		local t=l.Text
		for _,n in ipairs({player.Name,player.DisplayName}) do
			if n~="" and t:find(n,1,true) then
				originals[l]=originals[l] or l.Text
				t=t:gsub((n:gsub("%p","%%%0")),(AF.hideText:gsub("%%","%%%%")))
				l.Text=t
			end
		end
	end
	task.spawn(function()
		while pg.Parent do
			if AF.hideName then pcall(function()
				local char=player.Character; if not char then return end
				for _,d in ipairs(char:GetDescendants()) do fix(d) end
				for _,bb in ipairs(player.PlayerGui:GetDescendants()) do
					if bb:IsA("BillboardGui") and bb.Adornee and bb.Adornee:IsDescendantOf(char) then
						for _,d in ipairs(bb:GetDescendants()) do fix(d) end
					end
				end
			end) end
			task.wait(0.3)
		end
	end)
	header("ปิดชื่อ / บันทึก")
	toggle("ปิดชื่อตัวละคร 🕶️",function() return AF.hideName end,function(v) AF.hideName=v; if not v then restoreAll() end end)
	local r=row(); rowText(r,"ข้อความแทนชื่อ")
	local nameBox=mk("TextBox",{Size=UDim2.fromOffset(100,26),Position=UDim2.new(1,-110,0.5,-13),BackgroundColor3=CARD2,Text=AF.hideText,ClearTextOnFocus=false,TextSize=12,Parent=r},7)
	stroke(nameBox,LINE,1)
	local function setName(t) restoreAll(); AF.hideText=t~="" and t or "•••••"; nameBox.Text=AF.hideText end
	nameBox.FocusLost:Connect(function() setName(nameBox.Text) end)

	local canSave=type(writefile)=="function" and type(readfile)=="function"
	local last
	local function snapshot()
		local data={t={},n={},glide=glideOn,box=boxMode,name=AF.hideText}
		for k,v in pairs(AF.toggles) do data.t[k]=v.get() and true or false end
		for k in pairs(AF.nums or {}) do data.n[k]=CFG[k] end
		return data
	end
	local function same(a,b)
		if type(a)~="table" or type(b)~="table" then return a==b end
		for k,v in pairs(a) do if not same(v,b[k]) then return false end end
		for k in pairs(b) do if a[k]==nil then return false end end
		return true
	end
	local br=row(34)
	local clearBtn=mk("TextButton",{Size=UDim2.new(1,0,1,0),BackgroundTransparency=1,Text=canSave and "ล้างที่บันทึกไว้" or "ตัวรันนี้บันทึกไฟล์ไม่ได้",TextColor3=SUB,TextSize=12,Parent=br})
	clearBtn.MouseButton1Click:Connect(function()
		if not canSave then return end
		last=snapshot() -- ไม่บันทึกซ้ำจนกว่าจะเปลี่ยนค่าใหม่
		local ok=pcall(function() if type(delfile)=="function" then delfile(FILE) else writefile(FILE,"{}") end end)
		clearBtn.Text=ok and "✓ ล้างแล้ว" or "ไม่มีไฟล์ให้ล้าง"
		task.delay(2,function() clearBtn.Text="ล้างที่บันทึกไว้" end)
	end)
	-- เรียกตอนสคริปต์โหลดครบแล้ว
	function AF.loadSaved()
		if not canSave then return end
		local ok,data=pcall(function() return Http:JSONDecode(readfile(FILE)) end)
		if ok and type(data)=="table" and data.t then
			for k,v in pairs(data.n or {}) do if AF.nums[k] then CFG[k]=v; AF.nums[k].Text=tostring(v) end end
			if data.glide~=nil then glideOn=data.glide end
			if CFG.CarryModes[data.box] then boxMode=data.box end
			if type(data.name)=="string" then setName(data.name) end
			local farms={["Auto Farm"]=true,["ออโต้ฟาร์มกาแฟ ☕"]=true}
			for k,v in pairs(data.t) do
				local x=AF.toggles[k]
				if x and not farms[k] and (x.get() and true or false)~=v then pcall(x.set,v) end
			end
			for k in pairs(farms) do -- เปิดฟาร์มเป็นอย่างสุดท้าย
				if data.t[k] and AF.toggles[k] then pcall(AF.toggles[k].set,true) end
			end
			AF.sync()
		end
		last=snapshot()
		task.spawn(function()
			while pg.Parent do
				task.wait(2)
				local now=snapshot()
				if not same(now,last) then
					last=now
					pcall(function() writefile(FILE,Http:JSONEncode(now)) end)
				end
			end
		end)
	end
end)()

local function syncUI()
	local m=CFG.CarryModes[boxMode]
	boxBtn.Text=AF.tr("โหมด %d : %s (x%s)  ›"):format(boxMode,AF.tr(m.name),tostring(m.count or "Lv"))
	boxStroke.Color=modeColors[boxMode] or ON
	for _,f in ipairs(refreshers) do f() end
	minBtn.Text,main.Visible,sep.Visible = minimized and "+" or "−", not minimized, not minimized
end
AF.sync=syncUI
selectTab(1); syncUI()
minBtn.MouseButton1Click:Connect(function() minimized=not minimized; syncUI() end)
boxBtn.MouseButton1Click:Connect(function() boxMode=boxMode % #CFG.CarryModes+1; syncUI(); if running and state=="GO_BOX2" and not advancing then goNext("GO_BOX2",nil,0) end end)

-- ปุ่มรูปโลโก้ แตะเพื่อเปิด/ปิดหน้าต่าง และลากย้ายไปไหนก็ได้
do
	local UIS=S"UserInputService"
	local tgui=mk("ScreenGui",{Name="ISoGodToggle",ResetOnSpawn=false,IgnoreGuiInset=true,DisplayOrder=10,Parent=pg})
	local tgl=mk("ImageButton",{Size=UDim2.fromOffset(58,58),Position=UDim2.new(0,14,0.3,0),BackgroundColor3=BG,Image=AF.logo,ScaleType=Enum.ScaleType.Crop,AutoButtonColor=false,Parent=tgui},16)
	local tstroke=stroke(tgl,ON,2)
	local drag,moved,sPos,sAbs = nil,false,nil,nil
	local function isPtr(i) return i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch end
	tgl.InputBegan:Connect(function(i)
		if isPtr(i) then drag,moved,sPos,sAbs = i,false,i.Position,tgl.AbsolutePosition end
	end)
	UIS.InputChanged:Connect(function(i)
		if not drag then return end
		if i.UserInputType==Enum.UserInputType.Touch then if i~=drag then return end
		elseif i.UserInputType~=Enum.UserInputType.MouseMovement then return end
		local d=i.Position-sPos
		if d.Magnitude>6 then moved=true end
		if moved then
			local vp=workspace.CurrentCamera.ViewportSize; local sz=tgl.AbsoluteSize
			tgl.Position=UDim2.fromOffset(math.clamp(sAbs.X+d.X,0,math.max(0,vp.X-sz.X)),math.clamp(sAbs.Y+d.Y,0,math.max(0,vp.Y-sz.Y)))
		end
	end)
	UIS.InputEnded:Connect(function(i)
		if not drag or not isPtr(i) then return end
		if i.UserInputType==Enum.UserInputType.Touch and i~=drag then return end
		local wasDrag=moved; drag=nil
		if not wasDrag then frame.Visible=not frame.Visible; tstroke.Color=frame.Visible and ON or OFF end
	end)
end

local function setShift(v)
	if v==shiftDown then return end; shiftDown=v
	pcall(function() VIM:SendKeyEvent(v,Enum.KeyCode.LeftShift,false,game) end)
end
task.spawn(function()
	while task.wait(0.15) do
		local want = sprintOn and running and targetPos and state~="IDLE" and state~="RESPAWN" and not advancing and not backing
		if want then local _,hrp=getChar(); want = hrp and flat(targetPos,hrp.Position)>CFG.ArriveDist+1 end
		setShift(want and true or false)
	end
end)
local function onDeath() resetCarry(); if running then state,targetPos,waypoints,needRestart = "RESPAWN",nil,{},true end; trail:ClearAllChildren() end
local function onChar(char) resetCarry(); needRestart=running
local hum=char:WaitForChild("Humanoid",10); if hum then hum.Died:Connect(onDeath) end end
if player.Character then task.spawn(onChar,player.Character) end
player.CharacterAdded:Connect(onChar)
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
;(function() -- ออโต้ฟาร์มกาแฟ
	P.CF_START,P.CF_JOB,P.CF_BREW,P.CF_BANK = CFG.CfStart,CFG.CfJob,CFG.CfBrew,V3(-280,14,62)
	local pg,labels = player.PlayerGui,{}
	local function add(d) if d:IsA("TextLabel") or d:IsA("TextButton") then labels[d]=true end end
	for _,d in ipairs(pg:GetDescendants()) do add(d) end
	pg.DescendantAdded:Connect(add); pg.DescendantRemoving:Connect(function(d) labels[d]=nil end)
	local function visible(d)
		if d.TextTransparency>0.9 then return false end
		while d and d~=pg do
			if d:IsA("GuiObject") and not d.Visible then return false end
			if d:IsA("ScreenGui") and (not d.Enabled or d.Name=="HoodSideAutoFarmUI") then return false end
			d=d.Parent
		end
		return true
	end
	local function onScreen(word)
		for d in pairs(labels) do if clean(d.Text):find(word,1,true) and visible(d) then return true end end
		return false
	end
	local function click(x,y,hold)
		pcall(function() VIM:SendMouseButtonEvent(x,y,0,true,game,0); task.wait(hold or 0.03); VIM:SendMouseButtonEvent(x,y,0,false,game,0) end)
	end
	-- ===== กดมินิเกมอัตโนมัติ (ตรรกะเดียวกับสคริปต์ I SO GOD | COFFEE MINI) ควบคุมจากเมนูฟาร์ม > ฟาร์มกาแฟ =====
	if _G.ISOGOD_COFFEE_CONN then pcall(function() _G.ISOGOD_COFFEE_CONN:Disconnect() end); _G.ISOGOD_COFFEE_CONN=nil end
	local M=AF.mg
	local A={LastScan=0,LastPress=0,LastSeen=0,Start=0,Fired=false,PrevRing=0,Cached=nil}
	local function say(t) if AF.mgLbl then AF.mgLbl.Text=t end end
	local function doCleanPress(x,y)
		task.spawn(function()
			pcall(function()
				local useE=M.UseKeyE
				if useE then VIM:SendKeyEvent(true,Enum.KeyCode.E,false,game) end
				VIM:SendMouseButtonEvent(x,y,0,true,game,0)
				task.wait(M.TapHold)
				VIM:SendMouseButtonEvent(x,y,0,false,game,0)
				if useE then VIM:SendKeyEvent(false,Enum.KeyCode.E,false,game) end
			end)
		end)
	end
	local function isVis(obj)
		local cur=obj
		while cur and cur~=pg do
			if cur:IsA("ScreenGui") and (not cur.Enabled or cur.Name=="HoodSideAutoFarmUI") then return false end
			if cur:IsA("GuiObject") and not cur.Visible then return false end
			cur=cur.Parent
		end
		return true
	end
	local function isMinigameText(t)
		return t:find("REACHES THE GOLD",1,true) or t:find("WHEN THE RING",1,true)
			or t:find("TAP THE SCREEN",1,true) or t:find("PRESS E WHEN",1,true)
	end
	local function findPromptAndRings()
		local prompt=A.Cached
		if not (prompt and prompt.Parent and isVis(prompt) and isMinigameText(prompt.Text:upper())) then
			prompt=nil
			for d in pairs(labels) do
				if d.Parent and isVis(d) and isMinigameText(d.Text:upper()) then prompt=d; break end
			end
			A.Cached=prompt
		end
		if not prompt then return end
		local ring,gold,bo,bi=nil,nil,0,math.huge
		if prompt.Parent then
			for _,g in ipairs(prompt.Parent:GetDescendants()) do
				if g:IsA("GuiObject") and g~=prompt and isVis(g) then
					local w,h=g.AbsoluteSize.X,g.AbsoluteSize.Y
					if w>40 and h>40 and math.abs(w-h)<30 then
						local a=(w+h)*0.5
						if a>bo then bo,ring=a,g end
						if a<bi then bi,gold=a,g end
					end
				end
			end
		end
		return prompt,ring,gold
	end
	_G.ISOGOD_COFFEE_CONN=RunService.Heartbeat:Connect(function()
		if not M.AutoOnUI then return end
		local now=os.clock()
		if now-A.LastScan<0.025 then return end
		A.LastScan=now
		local prompt,ring,gold=findPromptAndRings()
		if not prompt then
			if A.Start>0 and now-A.LastSeen>0.15 then A.Start,A.Fired,A.PrevRing,A.Cached=0,false,0,nil end
			say("Status: WAITING..."); return
		end
		A.LastSeen=now
		if running and AF.cf then AF.cf.game=tick() end -- บอกฟาร์มว่ามินิเกมกำลังเล่น
		if A.Start==0 then A.Start,A.Fired,A.PrevRing=now,false,0 end
		if A.Fired or now-A.LastPress<M.Cooldown then return end
		local el=now-A.Start
		local vp=workspace.CurrentCamera.ViewportSize
		local tx,ty=vp.X*0.5,vp.Y*0.63
		if el>=M.MinRingWait and ring and gold then
			local rr=(ring.AbsoluteSize.X+ring.AbsoluteSize.Y)*0.5
			local gg=(gold.AbsoluteSize.X+gold.AbsoluteSize.Y)*0.5
			local shrinking=A.PrevRing==0 or rr<=A.PrevRing+1.5
			A.PrevRing=rr
			if gg>10 and shrinking then
				local ratio=rr/gg
				if ratio<=M.PerfectMax and ratio>=M.PerfectMin then
					A.Fired,A.LastPress=true,now; doCleanPress(tx,ty); say("Status: PERFECT!"); return
				end
			end
		end
		say(("Wait: %.2f/%.2f"):format(el,M.FallbackDelay))
		if el>=M.FallbackDelay then A.Fired,A.LastPress=true,now; doCleanPress(tx,ty); say("Status: PRESSED!") end
	end)
	local function promptNear(pos,rad,ok)
		local best,bd
		for _,pr in ipairs(prompts) do
			if pr.Parent and pr.Enabled and pr:IsDescendantOf(workspace) then
				local p=instPos(pr.Parent); local d=p and flat(p,pos)
				if d and d<=rad and (not bd or d<bd) and ok((pr.ActionText.." "..pr.ObjectText):lower()) then best,bd=pr,d end
			end
		end
		return best
	end
	local function has(t,...) for _,w in ipairs({...}) do if t:find(w,1,true) then return true end end return false end
	-- อ่านจุดส่งจากชื่อ/ไอคอนบนจอ
	local ZONE={table={"🪑","tables?","โต๊ะ"},counter={"☕","counter"},patio={"☀","patio"},drive={"🚗","drive[%s%-]?thru"}}
	local function hasWord(t,pat)
		if pat:byte(1)>127 then return t:find(pat,1,true)~=nil end
		return t:find("%f[%a]"..pat.."%f[%A]")~=nil
	end
	local function readZone()
		local score={}
		for d in pairs(labels) do
			local t=clean(d.Text)
			if #t>0 and #t<=60 and d.Parent and visible(d) then
				for key,pats in pairs(ZONE) do
					local word,icon=hasWord(t,pats[2]),hasWord(t,pats[1])
					if word or (icon and key~="counter") then
						local s=(word and icon) and 3 or (t:find("deliver",1,true) or t:find("serve",1,true) or t:find("order",1,true)) and 2 or 1
						score[key]=math.max(score[key] or 0,s)
					end
				end
			end
		end
		local best,bs,tie=nil,0,false
		for key,s in pairs(score) do
			if s>bs then best,bs,tie=key,s,false elseif s==bs then tie=true end
		end
		if not tie then return best end
	end
	local function route(zone)
		local _,hrp=getChar(); local from=hrp and hrp.Position or CFG.CfBrew
		local list={}
		for _,z in ipairs(CFG.CfZones) do
			if not zone or z.key==zone then
				local pins=table.clone(z.pins)
				table.sort(pins,function(a,b) return flat(a,from)<flat(b,from) end)
				for _,p in ipairs(pins) do list[#list+1]=p end
			end
		end
		return list
	end
	-- หาจุดส่งที่เกมปักป้ายไว้ (แบบเดียวกับจุดวางกล่อง)
	local function seenMarkers()
		local t={}; for _,m in ipairs(markers()) do t[m.bg]=m.text end; return t
	end
	local function findDelivery(before)
		local _,hrp=getChar(); if not hrp then return end
		local best,bs
		for _,m in ipairs(markers()) do
			local t=m.text
			local skip=t:find("studs",1,true) or t:find("#%d") or flat(m.pos,CFG.CfBrew)<8
			for _,w in ipairs({"job","bank","atm","dolly","store","shelf","shop"}) do if t:find(w,1,true) then skip=true end end
			if not skip then
				local order=has(t,"deliver","serve","ส่ง") or t:find("%d+%s*m%f[%A]")
				local zone=false
				for _,pats in pairs(ZONE) do if hasWord(t,pats[1]) or hasWord(t,pats[2]) then zone=true end end
				local new=before and before[m.bg]~=t
				if order or (new and zone) then
					local s=(new and 1000 or 0)+(order and 500 or 0)+(zone and 200 or 0)-flat(m.pos,hrp.Position)*0.1
					if not bs or s>bs then best,bs=m,s end
				end
			end
		end
		if not best then return end
		local pr=promptNear(best.pos,8,function(x) return not has(x,"job","quit","make","brew","สมัคร","ชง") end)
		local p=(pr and instPos(pr.Parent)) or best.pos
		return V3(p.X,hrp.Position.Y,p.Z),best.text
	end
	-- กด E ที่จุดรับน้ำ: ใช้ทีละวิธี สลับกันถ้ามินิเกมยังไม่ขึ้น
	local function brewPress(pr,n)
		if not pr then say("กด E (ไม่เจอปุ่ม)"); press(nil,0.8); return end
		say("กด E: "..pr.ActionText.." "..pr.ObjectText)
		local hold=(origHold[pr] or 0)>0 and origHold[pr] or 0.5
		local way=n%3
		holdBusy=true
		task.spawn(function()
			pcall(function()
				if way==1 and type(fireproximityprompt)=="function" then
					fireproximityprompt(pr)
				elseif way==2 then
					pr.HoldDuration=hold
					VIM:SendKeyEvent(true,Enum.KeyCode.E,false,game); task.wait(hold+0.3)
					VIM:SendKeyEvent(false,Enum.KeyCode.E,false,game)
				else
					pr.HoldDuration=hold
					pr:InputHoldBegin(); task.wait(hold+0.3); pr:InputHoldEnd()
				end
			end)
			holdBusy=false
		end)
	end
	local function go(st,pos)
		local f=AF.cf
		AF.cf={list=f.list,i=f.i,sent=f.sent,pass=f.pass,zone=f.zone,before=f.before,mark=f.mark,goal=pos}; goNext(st,pos,0.2)
	end
	local function send(pass)
		local f=AF.cf
		f.zone=f.zone or readZone()
		f.list,f.i,f.pass = route(f.zone),1,pass
		local mp,text=findDelivery(f.before)
		f.mark=mp
		if mp then table.insert(f.list,1,mp); say("ไปป้ายส่ง: "..text)
		else say("ไม่เจอป้าย ใช้หมุด: "..(f.zone or "ทุกจุด")) end
		f.sent=f.sent or tick()
		go("CF_SEND",f.list[1])
	end
	local function backToBrew() -- ส่งเสร็จ: ถ้าเงินถึงยอดที่ตั้งไว้ ไปฝากก่อน
		AF.cf={}
		local bank=(getMoney() or money)>=CFG.BankTh and tick()>bankCooldown
		goNext(bank and "CF_BANK" or "CF_BREW",nil,0.1)
	end
	local function deposit()
		local f=AF.cf; if f.banking then return end; f.banking=true
		task.spawn(function()
			task.wait(0.3)
			local m0=getMoney() or money
			say("กำลังฝากเงิน $"..m0)
			local ok=false
			for try=1,2 do
				pcall(reqServer,{"bank.transfer",{op="deposit",amount=math.floor(m0)}}); task.wait(1.2)
				ok=(getMoney() or m0)<m0
				if ok or not running or AF.cf~=f then break end
				local pr=promptNear(P.CF_BANK,14,function(t) return has(t,"atm","bank","deposit","ฝาก") end)
				if pr then holdPrompt(pr); task.wait(1) end
			end
			bankCooldown=tick()+(ok and 20 or 180) -- ฝากไม่เข้า: พักก่อน จะได้ไม่เดินวน
			say(ok and "ฝากเงินแล้ว" or "ฝากไม่สำเร็จ")
			if running and AF.cf==f then AF.cf={}; goNext("CF_BREW",nil,0.1) end
		end)
	end
	-- วงกลมจุดส่ง: หาพื้นวงกลมใกล้พิกัด เพื่อยืนตรงกลางพอดี
	local function findCircle(pos)
		local best,bd
		for _,p in ipairs(workspace:GetPartBoundsInRadius(pos,8)) do
			local n=(p.Name.." "..(p.Parent and p.Parent.Name or "")):lower()
			local s=p.Size
			local flatCyl=p:IsA("Part") and p.Shape==Enum.PartType.Cylinder and s.X<=1
			local h,sat,v=p.Color:ToHSV()
			local ring=p:IsA("Part") and p.Shape==Enum.PartType.Cylinder and h>0.08 and h<0.2 and sat>0.3 and v>0.5 -- วงสีเหลืองของเกม
			if not p.CanCollide and not p:IsDescendantOf(trail) and (ring or (math.max(s.X,s.Y,s.Z)<=16
				and (flatCyl or has(n,"circle","deliver","dropoff","serve")))) then
				local d=flat(p.Position,pos); if not bd or d<bd then best,bd=p,d end
			end
		end
		return best and V3(best.Position.X,pos.Y,best.Position.Z)
	end
	-- ปิดการชนเก้าอี้/โต๊ะที่ขวางช่วงสุดท้าย (เฉพาะฝั่งเรา) แล้วคืนค่าเมื่อออกจากจุดส่ง
	local off={}
	local function restore()
		for p,v in pairs(off) do pcall(function() p.CanCollide,p.CanTouch=v[1],v[2] end) end
		table.clear(off)
	end
	local function clearWay(a,b,floorY)
		local from,to=V3(a.X,floorY+3.2,a.Z),V3(b.X,floorY+3.2,b.Z)
		local len=(to-from).Magnitude
		local cf=len>0.1 and CFrame.lookAt((from+to)/2,to) or CFrame.new(to)
		for _,p in ipairs(workspace:GetPartBoundsInBox(cf,V3(4,4,len+4))) do
			local m=p:FindFirstAncestorOfClass("Model")
			local n=(p.Name.." "..(m and m.Name or "")):lower()
			local person=m and m:FindFirstChildOfClass("Humanoid")
			if not person and p.CanCollide and not AF.shade(p,floorY) and (p:IsA("Seat") or has(n,"chair","seat","stool","table","umbrella") or math.max(p.Size.X,p.Size.Y,p.Size.Z)<=6) then
				off[p]={p.CanCollide,p.CanTouch}; p.CanCollide,p.CanTouch=false,false
			end
		end
	end
	-- มีแก้ว/ถาดอยู่ในมือแล้วหรือยัง (ดูจากชื่อของที่ติดตัวละคร)
	local function holdingCup()
		local c=player.Character; if not c then return false end
		for _,d in ipairs(c:GetDescendants()) do
			if (d:IsA("Model") or d:IsA("Tool") or d:IsA("BasePart")) and has(d.Name:lower(),"coffee","cup","drink","tray","frapp") then return true end
		end
		return false
	end
	-- เช็กทุก 0.2 วิ ไม่ต้องรอให้เดินถึงจุด
	task.spawn(function()
		while task.wait(0.2) do
			local f=AF.cf
			if not (running and state=="CF_SEND") then restore() end
			if not (running and AF.mode=="coffee") then AF.shadeRestore()
			else local _,h=getChar(); if h then AF.trackSide(h.Position) end end
			if running and f and not advancing and getChar() then
				if state=="CF_BREW" or state=="CF_JOB" then
					if onScreen("too late") then f.lateStart=f.lateStart or tick(); f.late=tick(); f.game=nil
					elseif f.lateStart and tick()-f.late>0.3 and tick()-f.lateStart>=3 then
						f.lateStart,f.late=nil,nil; lastPress=0; f.tries=0 -- รอครบ 3 วิ แล้วกดรับน้ำใหม่
					end
					if f.lateStart then
						local _,hrp=getChar(); targetPos,waypoints = hrp.Position,{} -- ยืนรอ
					else
						local over=f.game and tick()-f.game>0.8 -- มินิเกมจบแล้ว (และไม่ขึ้น Too late)
						if over or (not f.game and holdingCup()) then
							f.doneAt=f.doneAt or tick(); f.zone=f.zone or readZone()
							if findDelivery(f.before) or tick()-f.doneAt>2.5 then send(1) end -- รอป้ายจุดส่งขึ้นก่อน ไม่เกิน 2.5 วิ
						elseif f.game then local _,hrp=getChar(); targetPos,waypoints = hrp.Position,{} -- ยืนนิ่งระหว่างเล่น
						end
					end
				elseif state=="CF_SEND" then
					if f.sent and moneyAt>f.sent then backToBrew() -- เงินเข้า = ส่งแล้ว กลับไปรับใหม่ทันที
					end
				end
			end
		end
	end)
	function AF.coffeeStep(cur)
		if advancing then return end
		local f=AF.cf
		if state=="CF_START" then moneyAt=tick(); go("CF_JOB")
		elseif state=="CF_JOB" then
			if f.game then return end
			if onScreen("quit job") then go("CF_BREW")
			elseif not holdBusy and tick()-lastPress>=1.5 then
				lastPress=tick()
				local pr=promptNear(cur,20,function() return true end); if pr then holdPrompt(pr) end
			end
		elseif state=="CF_BREW" then
			if f.game or f.lateStart then return end -- รอมินิเกมจบ / รอหลัง Too late
			local pr=promptNear(cur,30,function(t) return has(t,"make","brew","frapp","coffee","tea","drink","ชง","กาแฟ") and not has(t,"job","quit","สมัคร") end)
				or promptNear(cur,12,function(t) return not has(t,"job","quit","สมัคร") end)
			local p=pr and instPos(pr.Parent)
			if p and flat(p,cur)>pr.MaxActivationDistance-1 and not f.moved then f.moved=true; goNext("CF_BREW",p,0)
			elseif not holdBusy and tick()-lastPress>=3 then
				lastPress=tick()
				f.before=f.before or seenMarkers() -- จำป้ายที่มีอยู่ก่อนรับน้ำ
				f.tries=(f.tries or 0)+1
				brewPress(pr,f.tries) -- กด E ที่จุด 3 เพื่อเริ่มมินิเกม
			end
		elseif state=="CF_BANK" then moneyAt=tick(); deposit()
		elseif state=="CF_SEND" then
			local _,hrp,hum=getChar(); if not hrp then return end
			if not f.center then
				local g=f.goal or cur
				f.center=findCircle(g) or g
				clearWay(cur,f.center,cur.Y-(hum.HipHeight+hrp.Size.Y/2))
			end
			local d=V3(f.center.X-cur.X,0,f.center.Z-cur.Z)
			targetPos,waypoints=V3(f.center.X,cur.Y,f.center.Z),{}
			if d.Magnitude>0.6 then -- ขยับเข้ากลางวงกลม
				hrp.CFrame=hrp.CFrame+d.Unit*math.min(d.Magnitude,0.2)
				f.near=f.near or tick()
				if tick()-f.near<4 then return end
			end
			f.at=f.at or tick()
			if tick()-f.at>10 then -- ยืนครบ 10 วิ เงินยังไม่เข้า แปลว่าผิดจุด
				local mp=findDelivery(f.before) -- ป้ายย้ายไปจุดใหม่ ให้ตามป้าย
				if mp and (not f.mark or flat(mp,f.mark)>6) then f.mark=mp; go("CF_SEND",mp); return end
				f.i+=1
				if f.list[f.i] then go("CF_SEND",f.list[f.i])
				elseif f.pass<2 then send(2) -- ยังถือถาดอยู่ วนหาอีกรอบ
				else backToBrew() end
			end
		end
	end
end)() -- จบส่วนฟาร์มกาแฟ (แยกเป็นฟังก์ชัน ไม่ให้ local เกิน 200)
;(function() -- สวนกลับ: ตีเฉพาะคนที่อยู่ในระยะหมัดตอนที่เราโดนตี
	local RANGE=7
	local lastHp,lastHum,target,untilT,nextHit,prevTool=nil,nil,nil,0,0,nil
	AF.counterOn=true
	local function alive(plr,from)
		local ch=plr and plr.Parent and plr.Character
		local h=ch and ch:FindFirstChildOfClass("Humanoid")
		local r=ch and ch:FindFirstChild("HumanoidRootPart")
		if h and r and h.Health>0 and not ch:FindFirstChildOfClass("ForceField") then return r,(r.Position-from).Magnitude end
	end
	local BLADE={"knife","katana","sword","machete","axe","blade","dagger","มีด","ดาบ","ขวาน"}
	local BLUNT={"bat","pipe","crowbar","hammer","club","wrench","shovel","ไม้","ท่อ","ค้อน"}
	local FIST={"fist","punch","combat","หมัด"}
	local function findWeapon() -- มีด/ดาบก่อน แล้วอาวุธทุบ สุดท้ายหมัด
		local tools={}
		for _,box in ipairs({player.Character,player:FindFirstChildOfClass("Backpack")}) do
			for _,t in ipairs(box:GetChildren()) do if t:IsA("Tool") then tools[#tools+1]=t end end
		end
		for _,list in ipairs({BLADE,BLUNT,FIST}) do
			for _,t in ipairs(tools) do
				local n=t.Name:lower()
				for _,w in ipairs(list) do if n:find(w,1,true) then return t end end
			end
		end
		if not AF.toolsShown then
			AF.toolsShown=true
			local names={}; for _,t in ipairs(tools) do names[#names+1]=t.Name end
			warn("[ISoGod] ไม่รู้จักอาวุธ รายชื่อ Tool: "..table.concat(names,", "))
		end
	end
	local function stop(hum)
		target,AF.fighting=nil,false
		if prevTool and prevTool.Parent and hum then pcall(function() hum:EquipTool(prevTool) end) end
		prevTool=nil
	end
	RunService.Heartbeat:Connect(function()
		local c,hrp,hum=getChar()
		if not c or not AF.counterOn or hum.Health<=0 then if AF.fighting then stop() end; lastHum=nil; return end
		if hum~=lastHum then lastHum,lastHp=hum,hum.Health end
		if hum.Health<lastHp-0.5 then -- โดนตี: หาคนที่ใกล้สุดในระยะหมัด
			local best,bd=nil,RANGE
			for _,p in ipairs(game:GetService("Players"):GetPlayers()) do
				if p~=player then
					local r,d=alive(p,hrp.Position)
					if r and d<=bd then best,bd=p,d end
				end
			end
			if best then target,untilT=best,tick()+4 end
		end
		lastHp=hum.Health
		if not target then return end
		local r,d=alive(target,hrp.Position)
		if not r or d>RANGE+1 or tick()>untilT then stop(hum); return end
		AF.fighting=true
		local look=Vector3.new(r.Position.X,hrp.Position.Y,r.Position.Z)
		if (look-hrp.Position).Magnitude>0.5 then hrp.CFrame=CFrame.lookAt(hrp.Position,look) end
		local tool=findWeapon()
		if tool and tool.Parent~=c then
			prevTool=prevTool or c:FindFirstChildOfClass("Tool")
			hum:EquipTool(tool)
		end
		if tick()>=nextHit then
			nextHit=tick()+0.35
			if tool then tool:Activate()
			else pcall(function()
				local vp=workspace.CurrentCamera.ViewportSize
				local vim=game:GetService("VirtualInputManager")
				vim:SendMouseButtonEvent(vp.X*0.65,vp.Y*0.45,0,true,game,0)
				vim:SendMouseButtonEvent(vp.X*0.65,vp.Y*0.45,0,false,game,0)
			end) end
		end
	end)
end)()
RunService.Heartbeat:Connect(function(dt)
	if not running or not targetPos then AF.lastFrame=nil; return end
	local c,hrp,hum = getChar(); if not c then AF.lastFrame=nil; return end
	local cur=hrp.Position; local dist=flat(targetPos,cur)
	if AF.fighting then AF.lastFrame,stuckT,lastPos=nil,0,nil; if not glideOn then hum:MoveTo(cur) end; return end -- หยุดเดินระหว่างสวนกลับ
	-- โดนเทเลพอร์ต (ตำแหน่งกระโดดผิดปกติในเฟรมเดียว): หยุด แล้วคำนวณเส้นทางใหม่จากจุดที่ถูกย้ายไป
	if AF.tpGuard and not killing and AF.lastFrame and flat(cur,AF.lastFrame)>math.max(CFG.TpDist,45*dt) and tick()-AF.lastTp>1 then
		AF.lastTp,AF.lastFrame = tick(),cur
		warn("[AF] teleport detected -> repath")
		pcall(function() hum:MoveTo(cur); hrp.AssemblyLinearVelocity=V3(0,0,0) end)
		backing=false; calcPath(targetPos); return
	end
	AF.lastFrame=cur
	if not glideOn then hum.WalkSpeed = (sprintOn and shiftDown) and math.max(hum.WalkSpeed,CFG.WalkSpeed) or CFG.WalkSpeed end
	if backing then return end
	if pathing or tick()<moveAt then if not glideOn then hum:MoveTo(cur) end; return end
	if state=="GO_DROP" and not dropDoneAt and not advancing and (dist>CFG.ArriveDist or not dropFromShelf) and (tick()-lastScan)>=0.5 then
		lastScan=tick(); local found,fpr=findShelf(cur,true)
		if found and (not dropFromShelf or flat(found,targetPos)>4) then dropFromShelf,dropPrompt,arrivedDrop=true,fpr,nil; calcPath(found); return
		elseif found then dropPrompt=fpr end
	end
	stuckT+=dt
	if stuckT>=0.9 then stuckT=0
		if lastPos and (cur-lastPos).Magnitude<1.0 and dist>CFG.ArriveDist then if not AF.noLift then hum.Jump=true end; lastPos=cur; backoff(); return end
		lastPos=cur
	end
	local wp=waypoints[wpIdx]
	if hum.Sit then hum.Sit=false; hum.Jump=true end -- เผลอนั่งเก้าอี้ให้ลุก
	if dist>CFG.ArriveDist and not AF.noLift then obstacleJump(hrp,hum,wp and wp.Position or targetPos) end
	if wp then
		if wp.Action==Enum.PathWaypointAction.Jump then hum.Jump=true end
		local aim=wp.Position -- เดินตามเส้นนำทางทีละจุด ไม่ตัดมุม
		if glideOn and not AF.noLift then AF.glideAssist(hrp,hum,dt,aim) end
		moveTo(hrp,hum,aim,dt); if flat(wp.Position,hrp.Position)<=(glideOn and 0.6 or 1.8) then wpIdx+=1 end
	else
		if glideOn and not AF.noLift then AF.glideAssist(hrp,hum,dt,targetPos) end
		moveTo(hrp,hum,targetPos,dt)
	end
	if dist>CFG.ArriveDist then return end
	moveTo(hrp,hum,targetPos,dt,false,1.5)
	if state=="GO_BOX2" then
		if wantBank and not bankAuto and not advancing then bankAuto=true; goNext("GO_BANK1",nil,0); return end
		if not advancing and pressE(findPrompt(cur,targetPos,30), CFG.Box2Cd) then boxPressCount+=1 end
		local want = wantBoxes()
		if boxPressCount>=want and not advancing then boxesHeld,peakSeen,extraTries,lastDropPos = want,0,0,nil; goNext("GO_DROP",nil,0) end
	elseif state=="GO_DROP" then
		arrivedDrop = arrivedDrop or tick()
		if not dropDoneAt then
			local pr
			if dropPrompt then pr=(dropPrompt.Parent and dropPrompt.Enabled and dropPrompt:IsDescendantOf(workspace)) and dropPrompt or nil
			else pr=findDropPrompt(cur,targetPos) end
			if pr then dropSawPrompt=true; pressE(pr,CFG.DropCd) elseif not dropSawPrompt then pressE(nil,CFG.DropCd) end
			if dropSawPrompt and not pr then goneSince = goneSince or tick() else goneSince=nil end
			local stayed,n = tick()-arrivedDrop, countCarried(); if n>peakSeen then peakSeen=n end
			local promptGone = goneSince and (tick()-goneSince)>=CFG.DropGone
			if (peakSeen>0 and n<peakSeen) or (stayed>=CFG.DropMin and promptGone) or stayed>=CFG.DropMax then dropDoneAt,lastDropPos=tick(),targetPos
			elseif not dropFromShelf and not dropSawPrompt and not advancing and stayed>=2 then
				dropIdx = dropIdx % #CFG.DropSpots + 1; goNext("GO_DROP",nil,0.3); return
			end
		end
		if dropDoneAt and not advancing and (tick()-dropDoneAt)>=CFG.DropDone then
			local n=countCarried(); boxesHeld=math.max(0,boxesHeld-1)
			if peakSeen>0 then if n==0 then boxesHeld=0 elseif boxesHeld==0 and extraTries<2 then boxesHeld,extraTries=1,extraTries+1 end end
			peakSeen=n
			goNext(boxesHeld>0 and "GO_DROP" or "GO_BOX2",nil,0)
		end
	elseif state:sub(1,3)=="CF_" then AF.coffeeStep(cur)
	elseif state=="GO_START" then
		if not advancing then moneyAt=tick(); goNext("GO_JOB",nil,0.3) end -- ถึงแล้ว เริ่มจับเวลาเงินจากตรงนี้
	elseif state=="GO_JOB" then
		if jobTries>=jobNeed and not holdBusy then forceJob,jobTries=false,0; AF.afterJob(0.2)
		elseif hasJob() and not forceJob then jobTries=0; AF.afterJob(0.2)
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
			if running then if getChar() then setFarm(true); forceJob=true; jobNeed=CFG.JobHolds; syncUI(); if moveAt>0 then moveAt=math.max(moveAt,tick()+CFG.RespawnDelay) end else needRestart=true end end
		end
		if running and state=="GO_JOB" and not forceJob and not advancing and hasJob() then AF.afterJob(0.1) end
		money = getMoney() or money
		if money>lastMoney then moneyAt=tick() -- นับเฉพาะเงินเข้า
			if AF.moneySeen and running and state~="GO_ATM" and state~="GO_SHOP" then AF.earned+=money-lastMoney end
		end
		if getMoney() then AF.moneySeen=true end
		lastMoney=money
		local shop = state=="GO_ATM" or state=="GO_SHOP"
		if shop then moneyAt=tick() end
		if state=="GO_START" or state=="CF_START" then moneyAt=tick() end -- ระหว่างเดินมาจุดเริ่ม ไม่นับเวลา
		if running and not killing and state~="RESPAWN" and tick()-moneyAt>CFG.NoMoneyTimeout then
			moneyAt=tick(); AF.resets+=1; warn("[AF] no money timeout -> reset character"); killChar()
		end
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
			if autoRespawn and tick()-deadSince>=1 and tick()-lastRespawnReq>=2 then lastRespawnReq=tick(); task.spawn(reqServer,{"respawn"}) end
		end
	end
end)

warn("[AF] HOOD SIDE AUTOFARM v21 loaded")
;(function() task.defer(function() if AF.loadSaved then AF.loadSaved() end end) end)()
