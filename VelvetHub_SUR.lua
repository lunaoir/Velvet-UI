-- Velvet Auto Start | SUR | standalone, run once on join
if game.PlaceId ~= 8540168650 then return end
local env = type(getgenv) == "function" and getgenv() or _G
if env.VelvetAutoStartStop then env.VelvetAutoStartStop() end
local players = game:GetService("Players")
local localplr = players.LocalPlayer
while not localplr do
    players:GetPropertyChangedSignal("LocalPlayer"):Wait()
    localplr = players.LocalPlayer
end
local function notify(title, message)
    warn("[Velvet Auto Start] " .. title .. " - " .. message)
end

-- Startup menu: visible Skip -> hidden -> one second -> Play; then Changelog Close.
do
    local connection,elapsed,deadline=nil,0,0
    local attempted={}
    local skipWasVisible,pendingPlay,playReadyAt=false,nil,nil
    local function stopMenu()
        if connection then connection:Disconnect();connection=nil end
        if env.VelvetAutoStartStop == stopMenu then env.VelvetAutoStartStop=nil end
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
        for _,hit in ipairs(host:GetGuiObjectsAtPosition(point.X,point.Y)) do
            if hit==button or hit:IsDescendantOf(button) then clear=true;break end
            if hit:IsA("GuiButton") or hit.Active then break end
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
        if not host then return end
        local roots,buttons={},{play={},close={},skip={}}
        for _,object in ipairs(host:GetDescendants()) do
            if not visible(object,host) then continue end
            local root=object
            while root.Parent and root.Parent~=host do root=root.Parent end
            roots[root]=roots[root] or {}
            local text=caption(object)
            roots[root][text]=true
            local kind=text
            if text=="start" and root.Name=="MenuGUI" then kind="play" end
            if text=="skip intro" or object.Name:lower()=="skip" then kind="skip" end
            if kind~="play" and kind~="close" and kind~="skip" then continue end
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
            for button,root in pairs(buttons.close) do if roots[root].changelogs or roots[root].changelog then table.insert(candidates,button) end end
        end
        if #candidates==0 then
            for button,root in pairs(buttons.play) do
                -- Observed in the user's intro report: PlayerGui.MenuGUI.Play.
                -- Other buttons may carry a Play caption; do not select Help/Gamemodes.
                if root.Name=="MenuGUI" then
                    if (button.Name=="Play" or button.Name=="Start") and button.Parent==root then knownPlay[#knownPlay+1]=button end
                elseif roots[root].help and roots[root].gamemodes then table.insert(candidates,button) end
            end
            if #knownPlay>0 then candidates=knownPlay end
        end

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
                notify("Skip / Play / Close","Đã thử bấm nhưng menu vẫn còn hiện. Anh bấm thủ công hoặc chạy lại script để thử lại.")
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
            for _,hit in ipairs(host:GetGuiObjectsAtPosition(p.X+z.X/2,p.Y+z.Y/2)) do
                if hit==button or hit:IsDescendantOf(button) then clear=true;break end
                if hit:IsA("GuiButton") or hit.Active then break end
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
        if ok and buttons.close[button] and not visible(button,host) then stopMenu() end
        if not ok then notify("Skip / Play / Close",tostring(err).." Anh bấm nút game thủ công nhé.") end
    end
    local function startMenu()
        stopMenu();attempted={};elapsed=0;deadline=os.clock()+60
        skipWasVisible,pendingPlay,playReadyAt=false,nil,nil
        connection=game:GetService("RunService").Heartbeat:Connect(function(dt)
            if env.VelvetAutoStartStop ~= stopMenu or os.clock()>=deadline then stopMenu();return end
            elapsed+=dt;if elapsed<.25 then return end;elapsed=0
            local ok,err=pcall(scanMenu)
            if not ok then stopMenu();notify("Play / Close",tostring(err)) end
        end)
    end
    startMenu()
    env.VelvetAutoStartStop=stopMenu

end
