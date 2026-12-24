-- Velvet Auto Start | SUR | standalone, run once on join

local env = type(getgenv) == "function" and getgenv() or _G
if env.VelvetAutoStartStop then env.VelvetAutoStartStop() end
local players = game:GetService("Players")
local localplr = players.LocalPlayer
while not localplr do
    players:GetPropertyChangedSignal("LocalPlayer"):Wait()
    localplr = players.LocalPlayer
end
local createMenu = (function()
-- Original Luna startup-menu sequence, owned by the current EDU session.
return function(session,localplr)
    local self={Running=true,Stops={}}
    session.StartupReady=false
    session.GameMenuBusy=true
    local clearSince=nil
    local featureState=setmetatable({}, {__newindex=function(_,key,value)
        if key=="gameMenuBusy" then session.GameMenuBusy=value end
    end})
    local engine={}
    function engine:IsRunning()return self.Owner.Running and self.Menu.Running end
    engine.Owner=session;engine.Menu=self
    function engine:OnStop(callback)table.insert(self.Menu.Stops,callback)end
    function engine:Notify(title,text)warn("[EDU "..title.."] "..tostring(text))end
    function self:Destroy()
        if not self.Running then return end
        self.Running=false
        for _,callback in ipairs(self.Stops) do pcall(callback) end
        session.GameMenuBusy=false
        session.StartupReady=false
    end
    session:Own(self)
-- Startup menu: visible Skip -> hidden -> one second -> Play; then Changelog Close.
do
    local connection,elapsed,deadline=nil,0,0
    local scanning=false
    local attempted={}
    local skipWasVisible,pendingPlay,playReadyAt=false,nil,nil
    local function stopMenu()
        if connection then connection:Disconnect();connection=nil end
        featureState.gameMenuBusy=false
    end
    local function caption(object)
        if object:IsA("TextButton") or object:IsA("TextLabel") then
            return object.Text:gsub("<[^>]+>",""):lower():match("^%s*(.-)%s*$")
        end
        return ""
    end
    local function visible(object,host)
        if not object.Parent then return false end
        local node=object
        while node and node~=host do
            if node:IsA("GuiObject") and not node.Visible then return false end
            if node:IsA("ScreenGui") and not node.Enabled then return false end
            node=node.Parent
        end
        return node==host
    end
    local function pressPlay(button,host)
        local ok,input=pcall(function()return game:GetService("UserInputService"):CreateVirtualInput()end)
        if not ok or not input then return false end
        local position,size=button.AbsolutePosition,button.AbsoluteSize
        local point=Vector2.new(position.X+size.X/2,position.Y+size.Y/2)
        local clear=false
        local okHits,hits=pcall(function()return host:GetGuiObjectsAtPosition(point.X,point.Y)end)
        if not okHits or type(hits)~="table" then
            clear=true
        else
            for _,hit in ipairs(hits) do
                if hit==button or hit:IsDescendantOf(button) then clear=true;break end
                if hit:IsA("GuiButton") or hit.Active then break end
            end
        end
        assert(clear,"Nút Play đang bị UI khác che; đóng UI đó rồi chạy lại script.")
        local down,downError=pcall(function()input:SendMouseButton(point,Enum.UserInputType.MouseButton1,true,0)end)
        -- Always pair the release, including when input injection throws.
        local up,upError=pcall(function()input:SendMouseButton(point,Enum.UserInputType.MouseButton1,false,0)end)
        assert(down and up,tostring(downError or upError))
        return true
    end
    local function scanMenu()
        local host=localplr:FindFirstChild("PlayerGui")
        if not host then clearSince=nil;session.StartupReady=false;return end
        local roots,buttons={},{play={},close={},skip={}}
        for _,object in ipairs(host:GetDescendants()) do
            if not visible(object,host) then continue end
            local root=object
            while root.Parent and root.Parent~=host do root=root.Parent end
            roots[root]=roots[root] or {}
            local text=caption(object)
            roots[root][text]=true
            local kind=text
            if text=="skip intro" or object.Name:lower()=="skip" then kind="skip" end
            if kind~="play" and kind~="close" and kind~="skip" then continue end
            roots[root][kind]=true
            local button=object
            while button and button~=root and not button:IsA("GuiButton") do button=button.Parent end
            if button and button:IsA("GuiButton") and (kind=="play" or button.Active) and button.AbsoluteSize.X>0 and button.AbsoluteSize.Y>0 then
                buttons[kind][button]=root
            end
        end
        local candidates,skips,knownPlay={},{},{}
        for button,root in pairs(buttons.skip) do
            local name=root.Name:lower()
            if not root:GetAttribute("LunaUIOwner") and (name=="menugui" or name:find("intro",1,true)
                or name:find("loading",1,true) or (roots[root].help and roots[root].gamemodes)) then
                skips[#skips+1]=button
            end
        end
        local isSkip=#skips>0
        if isSkip then
            skipWasVisible=true;pendingPlay=nil;playReadyAt=nil
            candidates=skips
        else
            if skipWasVisible then skipWasVisible=false;playReadyAt=os.clock()+1 end
            for button,root in pairs(buttons.close) do if roots[root].changelogs then table.insert(candidates,button) end end
        end
        if #candidates==0 then
            for button,root in pairs(buttons.play) do
                -- Observed in the user's intro report: PlayerGui.MenuGUI.Play.
                -- Other buttons may carry a Play caption; do not select Help/Gamemodes.
                if root.Name=="MenuGUI" then
                    if button.Name=="Play" and button.Parent==root then knownPlay[#knownPlay+1]=button end
                elseif roots[root].help and roots[root].gamemodes then table.insert(candidates,button) end
            end
            if #knownPlay>0 then candidates=knownPlay end
        end
        local loadingMenu=false
        for root,texts in pairs(roots) do
            local name=root.Name:lower()
            if (name=="menugui" or name:find("intro",1,true) or name:find("loading",1,true))
                and (texts.play or texts.skip) then loadingMenu=true;break end
        end
        featureState.gameMenuBusy=#candidates>0 or loadingMenu
        -- Seeing no actionable button once is not proof that the intro finished.
        -- Wait for the menu to stay clear and for the real character to be ready.
        local char=localplr.Character
        local hum=char and char:FindFirstChildOfClass("Humanoid")
        local root=char and char:FindFirstChild("HumanoidRootPart")
        local ready=#candidates==0 and not loadingMenu and char and char:IsDescendantOf(workspace)
            and hum and hum.Health>0 and root and root:IsA("BasePart")
        if ready then
            clearSince=clearSince or os.clock()
            session.StartupReady=os.clock()-clearSince>=.75
        else clearSince=nil;session.StartupReady=false end
        if #candidates~=1 then pendingPlay=nil;return end
        local button=candidates[1]
        local isPlay=not isSkip and buttons.play[button]~=nil
        if isPlay then
            if pendingPlay~=button then
                pendingPlay=button;playReadyAt=math.max(playReadyAt or 0,os.clock()+1)
            end
            if os.clock()<playReadyAt then return end
        else pendingPlay=nil end
        local attempt=attempted[button]
        if attempt then
            if not attempt.Warned and os.clock()-attempt.At>=5 then
                attempt.Warned=true
                engine:Notify("Skip / Play / Close","Đã thử bấm nhưng menu vẫn còn hiện. Anh bấm thủ công hoặc chạy lại script để thử lại.")
            end
            return
        end
        if (isPlay or isSkip) and type(getconnections)=="function" then
            local known,hasBound=true,false
            for _,name in ipairs({"MouseButton1Click","MouseButton1Down","MouseButton1Up","Activated"}) do
                local ok,list=pcall(getconnections,button[name])
                if not ok or type(list)~="table" then known=false;break end
                for _,item in ipairs(list) do if item.Enabled~=false then hasBound=true;break end end
            end
            -- A button can replicate before its LocalScript attaches the input handler.
            if known and not hasBound then return end
        end
        if (isPlay or isSkip) and type(host.GetGuiObjectsAtPosition)=="function" then
            local p,z=button.AbsolutePosition,button.AbsoluteSize
            local clear=false
            local okHits,hits=pcall(host.GetGuiObjectsAtPosition,host,p.X+z.X/2,p.Y+z.Y/2)
            if not okHits or type(hits)~="table" then
                clear=true
            else
                for _,hit in ipairs(hits) do
                    if hit==button or hit:IsDescendantOf(button) then clear=true;break end
                    if hit:IsA("GuiButton") or hit.Active then break end
                end
            end
            -- No input was sent. Poll again if a temporary overlay moves away.
            if not clear then return end
        end
        attempted[button]={At=os.clock()}
        local ok,err=pcall(function()
            -- The user's MenuGUI.Play report has a bound MouseButton1Click handler.
            -- Native input can return successfully without activating a GUI button.
            if type(firesignal)=="function" and type(getconnections)=="function" then
                local got,list=pcall(getconnections,button.MouseButton1Click)
                if got and type(list)=="table" then
                    for _,item in ipairs(list) do
                        if item.Enabled~=false then
                            firesignal(button.MouseButton1Click)
                            return
                        end
                    end
                end
            end
            if (isPlay or isSkip) and pressPlay(button,host) then return end
            assert(type(firesignal)=="function","Executor chưa cung cấp firesignal để bấm menu.")
            local signal=button.MouseButton1Click
            if type(getconnections)=="function" then
                local function hasListeners(event)
                    for _,item in ipairs(getconnections(event)) do if item.Enabled~=false then return true end end
                    return false
                end
                if not hasListeners(signal) then
                    if (isPlay or isSkip) and (hasListeners(button.MouseButton1Down) or hasListeners(button.MouseButton1Up)) then
                        local position,size=button.AbsolutePosition,button.AbsoluteSize
                        local x,y=position.X+size.X/2,position.Y+size.Y/2
                        if hasListeners(button.MouseButton1Down) then firesignal(button.MouseButton1Down,x,y) end
                        if hasListeners(button.MouseButton1Up) then firesignal(button.MouseButton1Up,x,y) end
                        return
                    end
                    if hasListeners(button.Activated) then firesignal(button.Activated,nil,1);return end
                end
            end
            firesignal(signal)
        end)
        if not ok then engine:Notify("Skip / Play / Close",tostring(err).." Anh bấm nút game thủ công nhé.") end
    end
    local scanErrors,scanErrorWarned=0,false
    local function startMenu()
        stopMenu();attempted={};elapsed=0;deadline=os.clock()+60
        skipWasVisible,pendingPlay,playReadyAt=false,nil,nil
        scanErrors=0;scanErrorWarned=false
        connection=game:GetService("RunService").Heartbeat:Connect(function(dt)
            if not engine:IsRunning() then stopMenu();return end
            if scanning then return end
            if os.clock()>=deadline then
                if session.StartupReady then stopMenu();return end
                deadline=os.clock()+60
                engine:Notify("Skip / Play","Menu chưa xong: vẫn chờ, chưa cho TP. Anh có thể bấm nút game thủ công.")
            end
            elapsed+=dt;if elapsed<.25 then return end;elapsed=0
            scanning=true
            local ok,err=pcall(scanMenu)
            scanning=false
            if not engine:IsRunning() then return end
            if not ok then
                scanErrors+=1
                featureState.gameMenuBusy=false
                elapsed=-.75
                if not scanErrorWarned then scanErrorWarned=true;engine:Notify("Play / Close",tostring(err)) end
                if scanErrors>=2 then
                    local char=localplr.Character
                    local hum=char and char:FindFirstChildOfClass("Humanoid")
                    local root=char and char:FindFirstChild("HumanoidRootPart")
                    if char and char:IsDescendantOf(workspace) and hum and hum.Health>0 and root and root:IsA("BasePart") then
                        session.StartupReady=true
                        stopMenu()
                    end
                end
            elseif session.StartupReady then stopMenu() end
        end)
    end
    startMenu()
    engine:OnStop(stopMenu)
end


return self
end
end)()
local session = {Running=true}
function session:Own(menu)
    self.menu=menu
end
local function stop()
    session.Running=false
    if session.menu then session.menu:Destroy() end
    if env.VelvetAutoStartStop==stop then env.VelvetAutoStartStop=nil end
end
env.VelvetAutoStartStop=stop
createMenu(session,localplr)
