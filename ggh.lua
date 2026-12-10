local ggh = {Version = "1.0"}

-- key system settings: change them from your own script before calling ggh:Load()
ggh.KeySystem = {
	Enabled    = true,                                    -- turn the key system on / off
	Mode       = "server",                                -- "server" (worker.js) | "local" (LocalKeys below, for testing only)
	Api        = "https://key-system.YOURNAME.workers.dev", -- your worker URL, no trailing slash
	GetKeyUrl  = nil,                                     -- nil = Api .. "/getkey?hwid=<hwid>"
	Discord    = nil,                                     -- "https://discord.gg/..." shows a copy button
	SaveFile   = "ggh_key.txt",                           -- where the remembered key is stored
	MaxFails   = 5,                                       -- wrong keys in a row before the lockout
	Lockout    = 30,                                      -- lockout seconds
	AutoFormat = true,                                    -- XXXX-XXXX-XXXX-XXXX while typing
	LocalKeys  = {},                                      -- local mode: {["ABCD-EFGH-IJKL-MNOP"] = {expires = nil}}  (nil = lifetime, or a unix time)
}

local function runKeySystem(CONFIG, onDone)
local Players = game:GetService("Players")
local TS = game:GetService("TweenService")
local UIS = game:GetService("UserInputService")
local Http = game:GetService("HttpService")
while not Players.LocalPlayer do task.wait() end
local LP = Players.LocalPlayer
local okH, HUI = pcall(function() return gethui and gethui() end)
if not (okH and HUI) then HUI = game:GetService("CoreGui") end
local G = getgenv and getgenv() or _G
if G.__KeySystem and G.__KeySystem.Destroy then pcall(G.__KeySystem.Destroy) end

-- ===== theme (reads the same file as the hub, so the colours match) =====
local PRESETS = {
	Dark     = {bg = "101012", card = "1F1F23", stroke = "333338", text = "F4F4F5", muted = "A1A1AA", primary = "71717A", secondary = "5F5F68"},
	Midnight = {bg = "0D111A", card = "1A2232", stroke = "2C374D", text = "E6EAF2", muted = "8D99AE", primary = "4F6D9E", secondary = "445E8A"},
	Indigo   = {bg = "11111C", card = "1F1F33", stroke = "34344F", text = "EAEAF4", muted = "9797B0", primary = "6366A8", secondary = "565993"},
	Rose     = {bg = "171113", card = "2A1F23", stroke = "443338", text = "F5ECEE", muted = "B09CA2", primary = "A8616F", secondary = "945360"},
	Plant    = {bg = "0F1411", card = "1D2721", stroke = "303F36", text = "ECF3EE", muted = "94A79B", primary = "5B8A6C", secondary = "4D775D"},
	Sky      = {bg = "0E1418", card = "1C272F", stroke = "2F404C", text = "EAF2F6", muted = "91A5B2", primary = "4E86A3", secondary = "43748E"},
	Amber    = {bg = "16130E", card = "29231A", stroke = "43392A", text = "F5F0E6", muted = "AEA28E", primary = "A87F45", secondary = "926E3B"},
	Crimson  = {bg = "160F10", card = "291C1E", stroke = "432E31", text = "F5EBEC", muted = "B09A9D", primary = "9E4B52", secondary = "894047"},
}
local presetName, customP, customS = "Dark", nil, nil
pcall(function()
	local t = Http:JSONDecode(readfile("ggh_settings.json"))
	presetName, customP, customS = t.preset or "Dark", t.primary, t.secondary
end)
local P = PRESETS[presetName] or PRESETS.Dark
local function hex(h, fb) local ok, c = pcall(Color3.fromHex, tostring(h or "")) return ok and c or Color3.fromHex(fb) end
local C = {bg = hex(P.bg, "101012"), card = hex(P.card, "1F1F23"), stroke = hex(P.stroke, "333338"), text = hex(P.text, "F4F4F5"), muted = hex(P.muted, "A1A1AA"),
	p1 = hex(customP or P.primary, P.primary), p2 = hex(customS or P.secondary, P.secondary)}
local WHITE = Color3.new(1, 1, 1)
local GREEN, RED, AMBER = Color3.fromRGB(48, 209, 88), Color3.fromRGB(255, 69, 58), Color3.fromRGB(255, 159, 10)
local function onAccent() return (0.3 * C.p1.R + 0.59 * C.p1.G + 0.11 * C.p1.B) > 0.6 and Color3.new(0.08, 0.08, 0.08) or WHITE end
local function face(w) return Font.new("rbxasset://fonts/families/Montserrat.json", w or Enum.FontWeight.Regular) end
local MED, SEMI, BOLD = Enum.FontWeight.Medium, Enum.FontWeight.SemiBold, Enum.FontWeight.Bold

-- ===== helpers =====
local alive, conns, Gui, finished = true, {}, nil, false
local function conn(sig, f) local c = sig:Connect(function(...) pcall(f, ...) end) conns[#conns + 1] = c return c end
local function destroy()
	if not alive then return end
	alive = false
	for _, c in ipairs(conns) do pcall(c.Disconnect, c) end
	if Gui then pcall(Gui.Destroy, Gui) end
	if not finished then finished = true task.defer(onDone, nil) end -- closed without a valid key
	if G.__KeySystem and G.__KeySystem.Destroy == destroy then G.__KeySystem = nil end
end
G.__KeySystem = {Destroy = destroy}
local function inst(cls, props, parent)
	local i = Instance.new(cls)
	for k, v in pairs(props or {}) do i[k] = v end
	if parent then i.Parent = parent end
	return i
end
local function corner(p, r) inst("UICorner", {CornerRadius = r == "pill" and UDim.new(1, 0) or UDim.new(0, r or 8)}, p) end
local function rim(p, t) return inst("UIStroke", {Color = WHITE, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Transparency = t or 0.8}, p) end
local function tween(i, t, props, style, dir)
	local tw = TS:Create(i, TweenInfo.new(t, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end
local function pressable(b)
	local sc = inst("UIScale", {}, b)
	conn(b.MouseButton1Down, function() tween(sc, 0.08, {Scale = 0.96}) end)
	conn(b.MouseButton1Up, function() tween(sc, 0.25, {Scale = 1}, Enum.EasingStyle.Back) end)
	conn(b.MouseLeave, function() tween(sc, 0.2, {Scale = 1}) end)
end
local function copy(text) local f = setclipboard or toclipboard or (Clipboard and Clipboard.set) if f then return pcall(f, text) end return false end

-- ===== HWID =====
local function getHWID()
	local ok, id = pcall(function()
		return (gethwid and gethwid()) or (get_hwid and get_hwid()) or game:GetService("RbxAnalyticsService"):GetClientId()
	end)
	if ok and id and tostring(id) ~= "" then return tostring(id) end
	return "UNKNOWN"
end
local HWID = getHWID()
local function maskedHWID() return #HWID > 14 and (HWID:sub(1, 8) .. "••••" .. HWID:sub(-4)) or HWID end

-- ===== server / local check =====
local req = (syn and syn.request) or (http and http.request) or http_request or request or (fluxus and fluxus.request)
local function post(path, body)
	if not req then return nil, "Your executor has no HTTP request function." end
	local ok, res = pcall(req, {Url = CONFIG.Api .. path, Method = "POST", Headers = {["Content-Type"] = "application/json"}, Body = Http:JSONEncode(body)})
	if not ok or type(res) ~= "table" then return nil, "Could not reach the server." end
	local ok2, data = pcall(Http.JSONDecode, Http, res.Body or "")
	if not ok2 or type(data) ~= "table" then return nil, "The server sent a bad answer." end
	return data
end
local function normalize(k) return (tostring(k or ""):gsub("%s", ""):upper()) end
local function formatKey(t)
	t = t:upper():gsub("[^%w]", "")
	t = t:sub(1, 16)
	local out = {}
	for i = 1, #t, 4 do out[#out + 1] = t:sub(i, i + 3) end
	return table.concat(out, "-")
end
-- returns {ok, msg, left, expires}
local function validate(key)
	key = normalize(key)
	if CONFIG.Mode == "local" then
		local e = CONFIG.LocalKeys[key]
		if not e then return {ok = false, msg = "Invalid key."} end
		if e.hwid and e.hwid ~= HWID then return {ok = false, msg = "This key is bound to another device."} end
		if e.expires and os.time() > e.expires then return {ok = false, msg = "This key has expired."} end
		return {ok = true, msg = "Key valid.", left = e.expires and (e.expires - os.time()) or nil, expires = e.expires}
	end
	local nonce = Http:GenerateGUID(false)
	local data, err = post("/check", {key = key, hwid = HWID, nonce = nonce})
	if not data then return {ok = false, msg = err} end
	if data.nonce ~= nonce then return {ok = false, msg = "Invalid server response."} end -- a replayed / fake answer
	return {ok = data.ok == true, msg = data.message or (data.ok and "Key valid." or "Invalid key."), left = data.left, expires = data.expires, code = data.code}
end
local function fmtLeft(s)
	if not s then return "Lifetime" end
	if s <= 0 then return "expired" end
	local d, h, m = math.floor(s / 86400), math.floor(s % 86400 / 3600), math.floor(s % 3600 / 60)
	if d > 0 then return d .. "d " .. h .. "h" elseif h > 0 then return h .. "h " .. m .. "m" end
	return math.max(m, 1) .. "m"
end
local function getKeyLink() return CONFIG.GetKeyUrl or (CONFIG.Api .. "/getkey?hwid=" .. Http:UrlEncode(HWID)) end

-- ===== saved key =====
local function readSaved() local ok, k = pcall(function() return isfile and isfile(CONFIG.SaveFile) and readfile(CONFIG.SaveFile) end) return ok and k and normalize(k) ~= "" and normalize(k) or nil end
local function writeSaved(k) pcall(function() if k then writefile(CONFIG.SaveFile, k) elseif isfile and isfile(CONFIG.SaveFile) and delfile then delfile(CONFIG.SaveFile) end end) end

local function finish(key, res)
	local info = {key = key, hwid = HWID, left = res.left, expires = res.expires, t0 = os.time(), saveFile = CONFIG.SaveFile}
	G.KeyInfo = info
	finished = true
	destroy()
	onDone(info)
end

-- ===== window =====
local function buildUI(initialMsg)
	Gui = inst("ScreenGui", {Name = "KS" .. math.random(1e5, 1e6), ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 1000, IgnoreGuiInset = true}, HUI)
	local dim = inst("Frame", {BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), BorderSizePixel = 0}, Gui)
	tween(dim, 0.4, {BackgroundTransparency = 0.45})
	local win = inst("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(440, 340),
		BackgroundColor3 = C.bg, BackgroundTransparency = 0.06, BorderSizePixel = 0, Active = true}, Gui)
	corner(win, 16) rim(win, 0.75)
	inst("UIGradient", {Rotation = 90, Color = ColorSequence.new({ColorSequenceKeypoint.new(0, C.bg:Lerp(WHITE, 0.12)), ColorSequenceKeypoint.new(0.4, C.bg:Lerp(WHITE, 0.04)), ColorSequenceKeypoint.new(1, C.bg)})}, win)
	local sc = inst("UIScale", {}, win)
	local cam = workspace.CurrentCamera
	local base = math.clamp(math.min(cam.ViewportSize.X / 500, cam.ViewportSize.Y / 400), 0.55, 1)
	sc.Scale = base * 0.9
	tween(sc, 0.4, {Scale = base}, Enum.EasingStyle.Back)

	-- header: accent bar, title, subtitle, close
	local header = inst("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 72), Active = true}, win)
	local bar = inst("Frame", {Position = UDim2.fromOffset(22, 22), Size = UDim2.fromOffset(3, 30), BackgroundColor3 = WHITE, BorderSizePixel = 0}, header)
	corner(bar, "pill") inst("UIGradient", {Rotation = 90, Color = ColorSequence.new(C.p1, C.p2)}, bar)
	inst("TextLabel", {Text = CONFIG.Name, FontFace = face(BOLD), TextSize = 17, TextColor3 = C.text, BackgroundTransparency = 1, Position = UDim2.fromOffset(36, 18),
		Size = UDim2.new(1, -90, 0, 22), TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd}, header)
	inst("TextLabel", {Text = "Key System  ·  enter your key to continue", FontFace = face(MED), TextSize = 12, TextColor3 = C.muted, BackgroundTransparency = 1,
		Position = UDim2.fromOffset(36, 41), Size = UDim2.new(1, -90, 0, 16), TextXAlignment = Enum.TextXAlignment.Left}, header)
	local x = inst("TextButton", {Text = "", AutoButtonColor = false, BackgroundColor3 = WHITE, BackgroundTransparency = 0.88, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 20), Size = UDim2.fromOffset(30, 30)}, header)
	corner(x, "pill") rim(x, 0.8) pressable(x)
	for _, r in ipairs({45, -45}) do
		local l = inst("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(12, 2), Rotation = r, BackgroundColor3 = C.text, BorderSizePixel = 0}, x)
		corner(l, "pill")
	end
	conn(x.MouseEnter, function() tween(x, 0.15, {BackgroundTransparency = 0.7}) end)
	conn(x.MouseLeave, function() tween(x, 0.2, {BackgroundTransparency = 0.88}) end)
	conn(x.Activated, function()
		tween(sc, 0.18, {Scale = base * 0.92}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		tween(dim, 0.18, {BackgroundTransparency = 1})
		task.delay(0.2, destroy)
	end)
	local div = inst("Frame", {Position = UDim2.fromOffset(22, 72), Size = UDim2.new(1, -44, 0, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 0.55, BorderSizePixel = 0}, win)
	inst("UIGradient", {Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.35), NumberSequenceKeypoint.new(1, 1)})}, div)

	-- drag by the header
	local dragging, dStart, dPos
	conn(header.InputBegan, function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging, dStart, dPos = true, i.Position, win.Position end
	end)
	conn(UIS.InputChanged, function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			local d = i.Position - dStart
			win.Position = UDim2.new(dPos.X.Scale, dPos.X.Offset + d.X / sc.Scale, dPos.Y.Scale, dPos.Y.Offset + d.Y / sc.Scale)
		end
	end)
	conn(UIS.InputEnded, function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = false end
	end)

	local function card(y, h)
		local f = inst("Frame", {Position = UDim2.fromOffset(22, y), Size = UDim2.new(1, -44, 0, h), BackgroundColor3 = WHITE, BackgroundTransparency = 0.9, BorderSizePixel = 0}, win)
		corner(f, 12) rim(f, 0.88)
		return f
	end
	local function glassBtn(parent, text, order)
		local b = inst("TextButton", {Text = text, FontFace = face(SEMI), TextSize = 13, TextColor3 = C.text, AutoButtonColor = false, BackgroundColor3 = WHITE,
			BackgroundTransparency = 0.86, BorderSizePixel = 0, LayoutOrder = order or 0}, parent)
		corner(b, "pill") rim(b, 0.7) pressable(b)
		conn(b.MouseEnter, function() tween(b, 0.18, {BackgroundTransparency = 0.76}) end)
		conn(b.MouseLeave, function() tween(b, 0.25, {BackgroundTransparency = 0.86}) end)
		return b
	end

	-- HWID card
	local hc = card(88, 50)
	inst("TextLabel", {Text = "YOUR HWID", FontFace = face(SEMI), TextSize = 10, TextColor3 = C.muted, BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 7),
		Size = UDim2.new(1, -100, 0, 12), TextXAlignment = Enum.TextXAlignment.Left}, hc)
	inst("TextLabel", {Text = maskedHWID(), FontFace = face(SEMI), TextSize = 14, TextColor3 = C.text, BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 22),
		Size = UDim2.new(1, -100, 0, 20), TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd}, hc)
	local cp = glassBtn(hc, "Copy")
	cp.AnchorPoint, cp.Position, cp.Size, cp.TextSize = Vector2.new(1, 0.5), UDim2.new(1, -10, 0.5, 0), UDim2.fromOffset(66, 28), 12
	conn(cp.Activated, function()
		local ok = copy(HWID)
		cp.Text = ok and "Copied" or "No clipboard"
		task.delay(1.5, function() if alive then cp.Text = "Copy" end end)
	end)

	-- key box
	local kc = card(148, 48)
	local kStroke = kc:FindFirstChildOfClass("UIStroke")
	local box = inst("TextBox", {Text = "", PlaceholderText = "XXXX-XXXX-XXXX-XXXX", PlaceholderColor3 = C.muted, TextColor3 = C.text, FontFace = face(SEMI), TextSize = 15,
		BackgroundTransparency = 1, ClearTextOnFocus = false, Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -32, 1, 0), TextXAlignment = Enum.TextXAlignment.Left}, kc)
	conn(box.Focused, function() tween(kStroke, 0.2, {Color = C.p1, Transparency = 0.2}) end)
	conn(box.FocusLost, function(enter)
		tween(kStroke, 0.25, {Color = WHITE, Transparency = 0.88})
		if enter and G.__KeySystem and G.__KeySystem.Submit then G.__KeySystem.Submit() end
	end)
	local formatting = false
	conn(box:GetPropertyChangedSignal("Text"), function()
		if not CONFIG.AutoFormat or formatting then return end
		local f = formatKey(box.Text)
		if f ~= box.Text then formatting = true box.Text = f formatting = false end
	end)

	-- status + indeterminate progress bar
	local status = inst("TextLabel", {Text = initialMsg or "Paste your key, or press Get Key to receive one.", FontFace = face(MED), TextSize = 12, TextColor3 = initialMsg and RED or C.muted,
		BackgroundTransparency = 1, Position = UDim2.fromOffset(22, 204), Size = UDim2.new(1, -44, 0, 18), TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd}, win)
	local track = inst("Frame", {Position = UDim2.fromOffset(22, 228), Size = UDim2.new(1, -44, 0, 3), BackgroundColor3 = WHITE, BackgroundTransparency = 0.9, BorderSizePixel = 0, ClipsDescendants = true}, win)
	corner(track, "pill")
	local fill = inst("Frame", {Size = UDim2.fromScale(0.35, 1), Position = UDim2.fromScale(-0.4, 0), BackgroundColor3 = WHITE, BorderSizePixel = 0, Visible = false}, track)
	corner(fill, "pill") inst("UIGradient", {Color = ColorSequence.new(C.p1, C.p2)}, fill)
	local function setStatus(text, kind)
		status.Text = text
		tween(status, 0.2, {TextColor3 = kind == "ok" and GREEN or kind == "err" and RED or kind == "warn" and AMBER or C.muted})
	end
	local loading = false
	local function setLoading(on)
		loading = on
		fill.Visible = on
		if on then task.spawn(function()
			while loading and alive do
				fill.Position = UDim2.fromScale(-0.4, 0)
				tween(fill, 0.8, {Position = UDim2.fromScale(1, 0)}, Enum.EasingStyle.Sine).Completed:Wait()
			end
		end) end
	end
	local function shake()
		task.spawn(function()
			local p0 = win.Position
			for _, dx in ipairs({9, -9, 6, -6, 0}) do
				if not alive then return end
				tween(win, 0.05, {Position = p0 + UDim2.fromOffset(dx, 0)}, Enum.EasingStyle.Sine).Completed:Wait()
			end
		end)
	end

	-- buttons
	local row = inst("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(22, 244), Size = UDim2.new(1, -44, 0, 40)}, win)
	inst("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder}, row)
	local getBtn = glassBtn(row, "Get Key", 1)
	getBtn.Size = UDim2.new(0.5, -5, 1, 0)
	local chk = inst("TextButton", {Text = "", AutoButtonColor = false, BackgroundColor3 = WHITE, BorderSizePixel = 0, LayoutOrder = 2, Size = UDim2.new(0.5, -5, 1, 0)}, row)
	corner(chk, "pill") pressable(chk) inst("UIGradient", {Color = ColorSequence.new(C.p1, C.p2)}, chk)
	inst("TextLabel", {Text = "Check Key", FontFace = face(SEMI), TextSize = 13, TextColor3 = onAccent(), BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2}, chk)
	conn(chk.MouseEnter, function() tween(chk, 0.18, {BackgroundTransparency = 0.12}) end)
	conn(chk.MouseLeave, function() tween(chk, 0.25, {BackgroundTransparency = 0}) end)

	-- remember checkbox + discord
	local remember = readSaved() ~= nil
	local rb = inst("TextButton", {Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Position = UDim2.fromOffset(22, 298), Size = UDim2.fromOffset(150, 26)}, win)
	local sq = inst("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromOffset(18, 18), BackgroundColor3 = WHITE, BackgroundTransparency = 0.86, BorderSizePixel = 0}, rb)
	corner(sq, 6) local sqs = rim(sq, 0.6)
	inst("UIGradient", {Color = ColorSequence.new(C.p1, C.p2)}, sq)
	local tick = inst("Frame", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1)}, sq)
	local ts = inst("UIScale", {Scale = 0}, tick)
	for _, d in ipairs({{6, -3, 2, 45}, {11, 2, 0, -45}}) do
		corner(inst("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, d[2], 0.5, d[3]), Size = UDim2.fromOffset(d[1], 2), Rotation = d[4], BackgroundColor3 = onAccent(), BorderSizePixel = 0}, tick), "pill")
	end
	inst("TextLabel", {Text = "Remember my key", FontFace = face(MED), TextSize = 12, TextColor3 = C.muted, BackgroundTransparency = 1, Position = UDim2.fromOffset(26, 0),
		Size = UDim2.new(1, -26, 1, 0), TextXAlignment = Enum.TextXAlignment.Left}, rb)
	local sqg = sq:FindFirstChildOfClass("UIGradient")
	local function paintRem()
		sqg.Enabled = remember
		sqs.Enabled = not remember
		tween(sq, 0.2, {BackgroundTransparency = remember and 0 or 0.86})
		tween(ts, 0.25, {Scale = remember and 1 or 0}, Enum.EasingStyle.Back)
	end
	paintRem()
	conn(rb.Activated, function() remember = not remember paintRem() end)
	if CONFIG.Discord and CONFIG.Discord ~= "" then
		local db = inst("TextButton", {Text = "Copy Discord invite", FontFace = face(SEMI), TextSize = 12, TextColor3 = C.p1:Lerp(WHITE, 0.35), BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -22, 0, 298), Size = UDim2.fromOffset(150, 26), TextXAlignment = Enum.TextXAlignment.Right}, win)
		conn(db.Activated, function()
			local ok = copy(CONFIG.Discord)
			setStatus(ok and "Discord invite copied." or ("Discord: " .. CONFIG.Discord), ok and "ok" or "info")
		end)
	end

	-- actions
	local busy, locked, fails = false, false, 0
	conn(getBtn.Activated, function()
		local link = getKeyLink()
		if copy(link) then setStatus("Link copied! Open it in your browser to get a key.", "ok")
		else setStatus(link, "warn") end
	end)
	local function submit()
		if busy or locked or not alive then return end
		local key = normalize(box.Text)
		if key == "" then setStatus("Enter your key first.", "warn") shake() return end
		busy = true setLoading(true) setStatus("Checking key...", "info")
		local res = validate(key)
		if not alive then return end
		setLoading(false) busy = false
		if res.ok then
			fails = 0
			if remember then writeSaved(key) else writeSaved(nil) end
			setStatus("Key valid  ·  " .. fmtLeft(res.left) .. " left. Loading...", "ok")
			task.wait(0.9)
			if not alive then return end
			tween(sc, 0.25, {Scale = base * 0.92}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			tween(dim, 0.25, {BackgroundTransparency = 1})
			task.wait(0.28)
			finish(key, res)
		else
			fails += 1
			setStatus(res.msg or "Invalid key.", "err") shake()
			if fails >= CONFIG.MaxFails then
				locked = true
				task.spawn(function()
					for i = CONFIG.Lockout, 1, -1 do
						if not alive then return end
						setStatus("Too many attempts. Try again in " .. i .. "s", "err")
						task.wait(1)
					end
					locked, fails = false, 0
					if alive then setStatus("You can try again.", "info") end
				end)
			end
		end
	end
	G.__KeySystem.Submit = function() task.spawn(submit) end
	conn(chk.Activated, function() task.spawn(submit) end)
	if readSaved() then box.Text = readSaved() end
end

-- ===== start: a saved key is checked silently first; the window only opens if that fails =====
task.spawn(function()
	local saved = readSaved()
	local msg
	if saved then
		local res = validate(saved)
		if res.ok then finish(saved, res) return end
		msg = "Saved key: " .. (res.msg or "invalid")
	end
	if alive then buildUI(msg) end
end)
end

local function buildLib(KEY, OPTS)
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local TS = game:GetService("TweenService")
local Http = game:GetService("HttpService")
local RunS = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
while not Players.LocalPlayer do task.wait() end
local LP = Players.LocalPlayer
local okHui, HUI = pcall(function() return gethui and gethui() end)
if not (okHui and HUI) then HUI = game:GetService("CoreGui") end

local G = getgenv and getgenv() or _G
if G.GGH_UI and G.GGH_UI.Unload then pcall(G.GGH_UI.Unload) end
local H = {conns = {}, insts = {}, alive = true, paused = false}
G.GGH_UI = H
H.onUnload = {} -- functions your hub can register to stop its own loops when the menu is closed (UI.onUnload)
function H.Unload()
	if not H.alive then return end
	H.alive = false
	if G.GGH_UI == H then G.GGH_UI = nil end
	for _, f in ipairs(H.onUnload) do pcall(f) end                   -- 1) your own cleanup callbacks
	for _, c in ipairs(H.conns) do pcall(c.Disconnect, c) end        -- 2) every tracked connection
	for _, i in ipairs(H.insts) do pcall(i.Destroy, i) end           -- 3) the whole ScreenGui (window, toasts, floating button, popups)
	table.clear(H.conns) table.clear(H.insts)
end

local function conn(sig, f) local c = sig:Connect(function(...) pcall(f, ...) end) H.conns[#H.conns + 1] = c return c end
local function inst(cls, p, parent) local i = Instance.new(cls) for k, v in pairs(p or {}) do i[k] = v end if parent then i.Parent = parent end return i end

-- settings table: every toggle/slider/choice reads and writes its key here
local S = {Notify = true, Demo1 = false, Demo2 = true, Speed = 50, Mode = "Normal", Items = {}, Top2 = {},
	DemoKey = "F", Quality = "Mid", Amount = 5, EspColor = "0A84FF"}
local function save() end

-- ===== UI library (glass) · themes are shared by every ggh hub =====
-- dark glassmorphism window + soft glass cards + liquid glass pills
-- C keeps the same keys the hubs already use (clay = primary accent); C.accent2 = secondary accent
local C = {}
local PRESETS = {
	{name = "Dark", bg = "101012", side = "161619", card = "1F1F23", stroke = "333338", text = "F4F4F5", muted = "A1A1AA", primary = "71717A", secondary = "5F5F68"},
	{name = "Midnight", bg = "0D111A", side = "121826", card = "1A2232", stroke = "2C374D", text = "E6EAF2", muted = "8D99AE", primary = "4F6D9E", secondary = "445E8A"},
	{name = "Indigo", bg = "11111C", side = "171726", card = "1F1F33", stroke = "34344F", text = "EAEAF4", muted = "9797B0", primary = "6366A8", secondary = "565993"},
	{name = "Rose", bg = "171113", side = "1F171A", card = "2A1F23", stroke = "443338", text = "F5ECEE", muted = "B09CA2", primary = "A8616F", secondary = "945360"},
	{name = "Plant", bg = "0F1411", side = "151C18", card = "1D2721", stroke = "303F36", text = "ECF3EE", muted = "94A79B", primary = "5B8A6C", secondary = "4D775D"},
	{name = "Sky", bg = "0E1418", side = "141C22", card = "1C272F", stroke = "2F404C", text = "EAF2F6", muted = "91A5B2", primary = "4E86A3", secondary = "43748E"},
	{name = "Amber", bg = "16130E", side = "1E1A13", card = "29231A", stroke = "43392A", text = "F5F0E6", muted = "AEA28E", primary = "A87F45", secondary = "926E3B"},
	{name = "Crimson", bg = "160F10", side = "1E1516", card = "291C1E", stroke = "432E31", text = "F5EBEC", muted = "B09A9D", primary = "9E4B52", secondary = "894047"},
}
local THEME_FILE = "ggh_settings.json"
-- every library setting lives in TH and is saved to THEME_FILE (shared by all hubs)
local DEFAULTS = {preset = "Dark", glass = 20, scale = 100, anim = true, shadow = true, confirm = true, key = "RightShift",
	font = "Montserrat", notifTime = 4, toastPos = "Bottom right"}
local TH = table.clone(DEFAULTS)
pcall(function() local t = Http:JSONDecode(readfile(THEME_FILE)) for k, v in pairs(t) do TH[k] = v end end)
TH.glass = math.clamp(tonumber(TH.glass) or 20, 20, 45) -- below 20% the glass loses its depth
TH.scale = math.clamp(tonumber(TH.scale) or 100, 70, 130)
TH.notifTime = math.clamp(tonumber(TH.notifTime) or 4, 2, 10)
if type(TH.key) ~= "string" or TH.key == "" then TH.key = "RightShift" end
if TH.float == nil then TH.float = not UIS.KeyboardEnabled end -- phones get the floating button by default
local function saveCfg() pcall(function() writefile(THEME_FILE, Http:JSONEncode(TH)) end) end
local function presetOf(n) for _, p in ipairs(PRESETS) do if p.name == n then return p end end return PRESETS[1] end
if presetOf(TH.preset).name ~= TH.preset then TH.preset, TH.primary, TH.secondary = PRESETS[1].name, nil, nil end -- an old saved theme name falls back to the first theme
local function hex(h) local ok, c = pcall(Color3.fromHex, tostring(h or "")) return ok and c or nil end
local function loadTheme()
	local p = presetOf(TH.preset)
	for _, k in ipairs({"bg", "side", "card", "stroke", "text", "muted"}) do C[k] = hex(p[k]) end
	C.clay = hex(TH.primary) or hex(p.primary)
	C.accent2 = hex(TH.secondary) or hex(p.secondary)
	C.primary, C.secondary = C.clay, C.accent2
end
loadTheme()
local WHITE = Color3.new(1, 1, 1)
-- fonts the menu can use (Settings > Appearance > Font)
local FONTS = {Montserrat = "Montserrat", Gotham = "GothamSSm", ["Source Sans"] = "SourceSansPro", Roboto = "Roboto", Ubuntu = "Ubuntu", Nunito = "Nunito", Builder = "BuilderSans"}
local FONT_NAMES = {"Montserrat", "Gotham", "Source Sans", "Roboto", "Ubuntu", "Nunito", "Builder"}
local function fam() return "rbxasset://fonts/families/" .. (FONTS[TH.font] or "Montserrat") .. ".json" end
local function face(w) return Font.new(fam(), w or Enum.FontWeight.Regular) end
local MED, SEMI, BOLD = Enum.FontWeight.Medium, Enum.FontWeight.SemiBold, Enum.FontWeight.Bold

-- every themed property is registered, so switching theme recolours the whole menu live
local themed, painters = {}, {}
local function th(i, prop, role) themed[#themed + 1] = {i, prop, role} i[prop] = C[role] return i end
local function painter(f) painters[#painters + 1] = f f() return f end
local grads = {}
local function accentGrad(parent, rot)
	local g = inst("UIGradient", {Rotation = rot or 0, Color = ColorSequence.new(C.clay, C.accent2)}, parent)
	grads[#grads + 1] = g
	return g
end
local glassParts = {} -- {instance, extra transparency}
local function glassy(i, extra) glassParts[#glassParts + 1] = {i, extra or 0} i.BackgroundTransparency = math.clamp(TH.glass / 100 + (extra or 0), 0, 0.95) return i end

local Gui = inst("ScreenGui", {Name = "GGH" .. math.random(1e5, 1e6), ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 50}, HUI)
H.insts[#H.insts + 1] = Gui
local function corner(p, r) inst("UICorner", {CornerRadius = r == "pill" and UDim.new(1, 0) or UDim.new(0, r or 8)}, p) end
-- vector icons: drawn from thin rounded bars (no font glyphs, so nothing can turn into an empty box)
local function ibar(parent, w, h, x, y, rot, role)
	local f = th(inst("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, x, 0.5, y), Size = UDim2.fromOffset(w, h), Rotation = rot,
		BorderSizePixel = 0, Active = false}, parent), "BackgroundColor3", role)
	corner(f, "pill")
	return f
end
-- chevron arrow: returns the holder and a setter ("down" / "up" / "right")
local function chevron(parent, role, dir)
	local hold = inst("Frame", {BackgroundTransparency = 1, Size = UDim2.fromOffset(14, 14), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 2, Active = false}, parent)
	local a, b = ibar(hold, 7, 2, 0, 0, 0, role), ibar(hold, 7, 2, 0, 0, 0, role)
	local function set(d)
		if d == "down" then a.Position, b.Position, a.Rotation, b.Rotation = UDim2.new(0.5, -2.5, 0.5, -1), UDim2.new(0.5, 2.5, 0.5, -1), 45, -45
		elseif d == "up" then a.Position, b.Position, a.Rotation, b.Rotation = UDim2.new(0.5, -2.5, 0.5, 1), UDim2.new(0.5, 2.5, 0.5, 1), -45, 45
		else a.Position, b.Position, a.Rotation, b.Rotation = UDim2.new(0.5, -1, 0.5, -2.5), UDim2.new(0.5, -1, 0.5, 2.5), 45, -45 end
	end
	set(dir)
	return hold, set
end
local function stroke(p, c)
	local s = inst("UIStroke", {Color = c or C.stroke, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Transparency = 0.25}, p)
	if not c then themed[#themed + 1] = {s, "Color", "stroke"} end
	return s
end
-- dark glass edge: one thin, even, light outline
local function rim(p, t)
	return inst("UIStroke", {Color = WHITE, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Transparency = t or 0.8}, p)
end
-- liquid glass: clear pill, light gathering at both rounded ends, and a crisp highlight line along the inside top edge
local function liquid(p, strong)
	p.BackgroundColor3 = WHITE
	glassy(p, strong and 0.74 or 0.82)
	local s = inst("UIStroke", {Color = WHITE, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Transparency = 0}, p)
	inst("UIGradient", {Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(0.2, 0.72), NumberSequenceKeypoint.new(0.5, 0.86),
		NumberSequenceKeypoint.new(0.8, 0.72), NumberSequenceKeypoint.new(1, 0.3)})}, s)
	-- a soft vertical sheen: the top of the glass catches more light than the bottom
	local sheen = inst("UIGradient", {Rotation = 90, Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 0.45)})}, p)
	local shine = inst("Frame", {BackgroundColor3 = WHITE, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 1), Size = UDim2.new(1, -18, 0, 1), BackgroundTransparency = 0.45, ZIndex = p.ZIndex}, p)
	inst("UIGradient", {Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.3), NumberSequenceKeypoint.new(0.7, 0.3), NumberSequenceKeypoint.new(1, 1)})}, shine)
	return s, shine, sheen
end
-- motion helpers (Settings > Window > Animations off = every tween finishes instantly)
local function tween(i, t, props, style, dir) if TH.anim == false then t = 0 end local tw = TS:Create(i, TweenInfo.new(t, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out), props) tw:Play() return tw end
local function pressable(b)
	local sc = inst("UIScale", {}, b)
	b.MouseButton1Down:Connect(function() tween(sc, 0.08, {Scale = 0.96}) end)
	b.MouseButton1Up:Connect(function() tween(sc, 0.25, {Scale = 1}, Enum.EasingStyle.Back) end)
	b.MouseLeave:Connect(function() tween(sc, 0.2, {Scale = 1}) end)
end
-- thin line that fades out at both ends (the dividers in the dark glass panel)
local function divider(parent, pos, size, vertical)
	local d = inst("Frame", {BackgroundColor3 = WHITE, BorderSizePixel = 0, Position = pos, Size = size, BackgroundTransparency = 0.55}, parent)
	inst("UIGradient", {Rotation = vertical and 90 or 0, Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.35), NumberSequenceKeypoint.new(1, 1)})}, d)
	return d
end
local function dragify(handle, frame)
	local drag, start, pos
	handle.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then drag, start, pos = true, i.Position, frame.Position end
	end)
	conn(UIS.InputChanged, function(i)
		if drag and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			local d = i.Position - start
			frame.Position = UDim2.new(pos.X.Scale, pos.X.Offset + d.X, pos.Y.Scale, pos.Y.Offset + d.Y)
		end
	end)
	conn(UIS.InputEnded, function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then drag = false end end)
end

-- ===== window (dark glassmorphism) =====
-- FIX: Anchor ثابت 0,0 — الـ Position هي الزاوية العليا اليسرى، مو المركز
-- هيج التكبير / التصغير ما يحرك التوب أبداً، وما نحتاج نبدل Anchor كل مرة
local Win = inst("Frame", {Size = UDim2.fromOffset(640, 430), AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0.5, -320, 0.5, -215), BorderSizePixel = 0, Active = true, BackgroundColor3 = WHITE}, Gui)
glassy(Win)
corner(Win, 12) rim(Win, 0.72)
-- smoked glass: a lighter grey at the top fading to near black at the bottom
local winGrad = inst("UIGradient", {Rotation = 90}, Win)
painter(function() winGrad.Color = ColorSequence.new({ColorSequenceKeypoint.new(0, C.bg:Lerp(WHITE, 0.2)), ColorSequenceKeypoint.new(0.45, C.bg:Lerp(WHITE, 0.07)), ColorSequenceKeypoint.new(1, C.bg)}) end)
-- soft drop shadow so the panel floats (a sibling behind the window that follows it)
local Shadow = inst("ImageLabel", {Image = "rbxassetid://6015897843", ImageColor3 = Color3.new(0, 0, 0), ImageTransparency = 0.78, BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Slice,
	SliceCenter = Rect.new(49, 49, 450, 450), ZIndex = 0}, Gui)
do
local function syncShadow()
	Shadow.Visible = Win.Visible and TH.shadow ~= false
	Shadow.Position = UDim2.fromOffset(Win.AbsolutePosition.X - 22, Win.AbsolutePosition.Y - 14)
	Shadow.Size = UDim2.fromOffset(Win.AbsoluteSize.X + 44, Win.AbsoluteSize.Y + 44)
end
for _, p in ipairs({"AbsolutePosition", "AbsoluteSize", "Visible"}) do conn(Win:GetPropertyChangedSignal(p), syncShadow) end
task.defer(syncShadow)
H.syncShadow = syncShadow
end

local hintLbl, confirmLbl -- the labels that name the menu key (updated when the key changes)
local Top = inst("Frame", {Size = UDim2.new(1, 0, 0, 66), BackgroundTransparency = 1}, Win)
-- header: accent bar + title with a muted hint under it, buttons centred on the right
do
	local bar = inst("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 20, 0, 33), Size = UDim2.fromOffset(4, 30), BackgroundColor3 = WHITE, BorderSizePixel = 0}, Top)
	corner(bar, "pill") accentGrad(bar, 90)
	th(inst("TextLabel", {Text = (OPTS and OPTS.Name) or "ggh", FontFace = face(BOLD), TextSize = 18, BackgroundTransparency = 1, TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(34, 13), Size = UDim2.new(1, -164, 0, 22), TextXAlignment = Enum.TextXAlignment.Left}, Top), "TextColor3", "text")
	hintLbl = th(inst("TextLabel", {Text = UIS.KeyboardEnabled and ("Drag to move  -  " .. TH.key .. " to hide") or "Drag to move", FontFace = face(MED), TextSize = 11, BackgroundTransparency = 1,
		TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(34, 35), Size = UDim2.new(1, -164, 0, 16), TextXAlignment = Enum.TextXAlignment.Left}, Top), "TextColor3", "muted")
end
-- window state: body parts (hidden while minimised), sizes, mode, scale target
local WS = {parts = {}, sizes = {normal = Vector2.new(640, 430), big = Vector2.new(780, 540)}, mode = "normal", min = false, fit = 1, anim = false, user = false}
WS.parts[1] = divider(Win, UDim2.fromOffset(20, 66), UDim2.new(1, -40, 0, 1))
-- auto size by screen
local fit = inst("UIScale", {}, Win)
local function refit(center)
	local a = Gui.AbsoluteSize
	if a.X < 1 or a.Y < 1 then a = workspace.CurrentCamera.ViewportSize end
	if not WS.user then -- ما نغير القياس اذا المستخدم حدده بإيده
		WS.sizes.normal = Vector2.new(
			math.floor(math.clamp(a.X * 0.5, 640, 780)),
			math.floor(math.clamp(a.Y * 0.65, 340, 520)))
	end
	local sz = WS.sizes[WS.mode]
	local maxScale = math.clamp(a.Y / 1080, 1, 1.3) * (TH.scale or 100) / 100 -- تكبير للشاشات العالية × قياس المستخدم من الاعدادات
	WS.fit = math.max(math.min(maxScale, (a.X - 16) / sz.X, (a.Y - 16) / sz.Y), 0.3)
	if not WS.anim then fit.Scale = WS.fit end

	local h = WS.min and 64 or sz.Y
	Win.Size = UDim2.fromOffset(sz.X, h)
	local sw, sh = sz.X * WS.fit, h * WS.fit
	local x, y
	if center then
		x, y = (a.X - sw) / 2, (a.Y - sh) / 2
	else -- نخلي النافذة داخل الشاشة
		local p = Win.Position
		x = math.clamp(p.X.Scale * a.X + p.X.Offset, 0, math.max(a.X - sw, 0))
		y = math.clamp(p.Y.Scale * a.Y + p.Y.Offset, 0, math.max(a.Y - sh, 0))
	end
	Win.Position = UDim2.fromOffset(x, y)
end
refit(true)
conn(Gui:GetPropertyChangedSignal("AbsoluteSize"), function() refit() end)
dragify(Top, Win)
-- window buttons: [settings] [fold/unfold] and [close], drawn from plain shapes (Roblox has no SVG support, so the icons are vector-style Frames)
do
	local RED = Color3.fromRGB(226, 72, 72) -- hover tint of the X button
	local function setParts(on) for _, o in ipairs(WS.parts) do o.Visible = on end end
	-- FIX: resizeTo القديم — بس Size يتغير، بدون تبديل Anchor وبدون floor وبدون RenderStepped
	-- لأن Anchor صار 0,0 التوب ثابت تلقائياً
	local foldTw, foldId = nil, 0
	local function resizeTo(size, keepTop, onDone)
		foldId += 1
		local id = foldId
		if foldTw then foldTw:Cancel() end -- pressed again in the middle of the animation: continue from where it is
		foldTw = tween(Win, 0.35, {Size = UDim2.fromOffset(size.X, size.Y)})
		foldTw.Completed:Connect(function()
			if id ~= foldId then return end -- a newer animation took over
			if H.syncShadow then H.syncShadow() end
			if onDone then onDone() end
		end)
	end
	-- one icon button: 26x26 rounded square, transparent until hovered
	local function iconButton(x, hoverCol)
		local b = inst("TextButton", {Text = "", AutoButtonColor = false, BackgroundColor3 = hoverCol, BackgroundTransparency = 1, BorderSizePixel = 0,
			AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, x, 0, 33), Size = UDim2.fromOffset(28, 28)}, Top)
		corner(b, 8)
		b.MouseEnter:Connect(function() tween(b, 0.15, {BackgroundTransparency = 0.78}) end)
		b.MouseLeave:Connect(function() tween(b, 0.2, {BackgroundTransparency = 1}) end)
		pressable(b)
		return b
	end
	local function bar(parent, w, h, rot) -- a line of the icon, coloured by the theme text colour
		local f = th(inst("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(w, h), BorderSizePixel = 0, Rotation = rot or 0}, parent), "BackgroundColor3", "text")
		corner(f, "pill")
		return f
	end
	local BtnClose = iconButton(-16, RED)
	local BtnFold = iconButton(-50, WHITE)
	local BtnGear = iconButton(-84, WHITE)

	-- settings icon: a ring with eight small teeth around it (a gear)
	local gear = inst("Frame", {BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(20, 20), Active = false}, BtnGear)
	for k = 0, 7 do
		local a = math.rad(k * 45)
		ibar(gear, 4, 5, math.cos(a) * 7.5, math.sin(a) * 7.5, k * 45 + 90, "text")
	end
	local ring = inst("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(10, 10), BackgroundTransparency = 1, BorderSizePixel = 0, Active = false}, gear)
	corner(ring, "pill")
	local ringS = inst("UIStroke", {Color = C.text, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, ring)
	themed[#themed + 1] = {ringS, "Color", "text"}
	BtnGear.Activated:Connect(function() if WS.openSettings then WS.openSettings() end end)
	WS.gear = {btn = BtnGear, icon = gear, ring = ringS}

	-- close icon: an X made of two crossed lines
	local x = inst("Frame", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Active = false}, BtnClose)
	bar(x, 13, 2, 45) bar(x, 13, 2, -45)
	-- fold icon (shown while the menu is open): a single dash
	local iconMin = inst("Frame", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1)}, BtnFold)
	bar(iconMin, 12, 2)
	-- unfold icon (shown while folded): a hollow square
	local iconMax = inst("Frame", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false}, BtnFold)
	local sq = inst("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(11, 11), BackgroundTransparency = 1, BorderSizePixel = 0}, iconMax)
	corner(sq, 3)
	local sqs = inst("UIStroke", {Color = C.text, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, sq)
	themed[#themed + 1] = {sqs, "Color", "text"}

	-- fold / unfold: the same button does both (WS.setMin lets the settings button unfold the menu)
	local function setMin(on)
		if WS.min == on then return end
		WS.min = on
		local full = WS.sizes[WS.mode]
		iconMin.Visible = not on
		iconMax.Visible = on
		if on then
			setParts(false)
			resizeTo(Vector2.new(full.X, 64), true)
		else
			resizeTo(full, true, function() if not WS.min then setParts(true) end end) -- the content comes back once the window has finished growing
		end
	end
	WS.setMin = setMin
	BtnFold.Activated:Connect(function() setMin(not WS.min) end)

	-- close confirmation: same smoked glass as the window, same pills as the menu buttons
	local Confirm = inst("TextButton", {Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 100}, Gui) -- swallows clicks meant for the menu underneath
	local card = inst("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(340, 176), BorderSizePixel = 0,
		BackgroundColor3 = WHITE, ZIndex = 101, Active = true}, Confirm)
	card.BackgroundTransparency = 0.15 corner(card, 12) rim(card, 0.72)
	local cg = inst("UIGradient", {Rotation = 90}, card)
	painter(function() cg.Color = ColorSequence.new({ColorSequenceKeypoint.new(0, C.bg:Lerp(WHITE, 0.2)), ColorSequenceKeypoint.new(0.45, C.bg:Lerp(WHITE, 0.07)), ColorSequenceKeypoint.new(1, C.bg)}) end)
	local cs = inst("UIScale", {Scale = 0.92}, card)
	-- accent badge with "!"
	local ic = inst("Frame", {Position = UDim2.fromOffset(20, 20), Size = UDim2.fromOffset(36, 36), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 102}, card)
	corner(ic, 10) accentGrad(ic, 45)
	local mark = inst("TextLabel", {Text = "!", FontFace = face(BOLD), TextSize = 20, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 103}, ic)
	painter(function() local c = C.clay mark.TextColor3 = (0.3 * c.R + 0.59 * c.G + 0.11 * c.B) > 0.6 and Color3.new(0.08, 0.08, 0.08) or WHITE end)
	th(inst("TextLabel", {Text = "Close the menu?", FontFace = face(BOLD), TextSize = 16, BackgroundTransparency = 1, ZIndex = 102,
		Position = UDim2.fromOffset(68, 20), Size = UDim2.new(1, -88, 0, 20), TextXAlignment = Enum.TextXAlignment.Left}, card), "TextColor3", "text")
	confirmLbl = th(inst("TextLabel", {Text = "This unloads the whole library. Run the script again to get it back.", FontFace = face(MED), TextSize = 12,
		BackgroundTransparency = 1, TextWrapped = true, ZIndex = 102, Position = UDim2.fromOffset(68, 42), Size = UDim2.new(1, -88, 0, 44),
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top}, card), "TextColor3", "muted")
	divider(card, UDim2.new(0, 20, 1, -66), UDim2.new(1, -40, 0, 1)).ZIndex = 102
	-- Cancel: liquid glass pill (same as the menu's buttons)
	local BtnNo = th(inst("TextButton", {Text = "Cancel", FontFace = face(SEMI), TextSize = 13, AutoButtonColor = false, BorderSizePixel = 0, ZIndex = 102,
		Position = UDim2.new(0, 20, 1, -50), Size = UDim2.new(0.5, -25, 0, 34)}, card), "TextColor3", "text")
	corner(BtnNo, "pill") liquid(BtnNo, true) pressable(BtnNo)
	BtnNo.MouseEnter:Connect(function() tween(BtnNo, 0.18, {BackgroundTransparency = math.clamp(TH.glass / 100 + 0.62, 0, 0.95)}) end)
	BtnNo.MouseLeave:Connect(function() tween(BtnNo, 0.25, {BackgroundTransparency = math.clamp(TH.glass / 100 + 0.74, 0, 0.95)}) end)
	-- Close: filled with the theme's accent gradient
	local BtnYes = inst("TextButton", {Text = "", AutoButtonColor = false, BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 102,
		Position = UDim2.new(0.5, 5, 1, -50), Size = UDim2.new(0.5, -25, 0, 34)}, card)
	corner(BtnYes, "pill") accentGrad(BtnYes, 0) pressable(BtnYes)
	-- a gradient on a button also tints its text, so the label is a separate child (the gradient doesn't reach it)
	local yesTxt = inst("TextLabel", {Text = "Close", FontFace = face(SEMI), TextSize = 13, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 103}, BtnYes)
	painter(function() local c = C.clay yesTxt.TextColor3 = (0.3 * c.R + 0.59 * c.G + 0.11 * c.B) > 0.6 and Color3.new(0.08, 0.08, 0.08) or WHITE end)
	BtnYes.MouseEnter:Connect(function() tween(BtnYes, 0.18, {BackgroundTransparency = 0.12}) end)
	BtnYes.MouseLeave:Connect(function() tween(BtnYes, 0.25, {BackgroundTransparency = 0}) end)
	local function openConfirm()
		Confirm.Visible = true
		cs.Scale = 0.92
		tween(cs, 0.28, {Scale = 1}, Enum.EasingStyle.Back)
	end
	local function closeConfirm()
		tween(cs, 0.15, {Scale = 0.92}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(0.16, function() Confirm.Visible = false end)
	end
	-- Settings > Window > "Ask before closing" off: the X hides the menu straight away
	-- closing unloads the library completely: the window fades out first, then everything is destroyed
	local closing = false
	local function closeAll()
		if closing then return end
		closing = true
		pcall(WS.setShown, false)
		pcall(closeConfirm)
		task.delay(0.25, H.Unload)
		task.delay(1, H.Unload) -- safety net: if anything above errored, the library still unloads
	end
	WS.closeAll = closeAll
	BtnClose.Activated:Connect(function() if TH.confirm == false then closeAll() else openConfirm() end end)
	BtnNo.Activated:Connect(closeConfirm)
	Confirm.Activated:Connect(closeConfirm) -- tapping the dark area also cancels
	BtnYes.Activated:Connect(function() closeConfirm() closeAll() end)
end
-- open / close motion: the panel eases in from slightly smaller and lower, and eases out the same way
-- everything in the library opens / closes the menu with WS.setShown(true / false / nil = flip)
-- a hub can still just set Win.Visible: that is caught below and animated too
do
	WS.shownTarget, WS.token = true, 0 -- what the menu is heading to, and a number that cancels older animations
	local home = Win.Position -- the resting position while an animation moves the window
	local posTw, scTw
	local function stop() if posTw then posTw:Cancel() end if scTw then scTw:Cancel() end end
	local function play(v)
		WS.token += 1
		local id = WS.token
		stop()
		if not WS.anim then home = Win.Position end
		WS.anim = true
		if v then
			Win.Visible = true
			fit.Scale = WS.fit * 0.92
			Win.Position = home + UDim2.fromOffset(0, 14)
			scTw = tween(fit, 0.32, {Scale = WS.fit}, Enum.EasingStyle.Back)
			posTw = tween(Win, 0.32, {Position = home})
			posTw.Completed:Connect(function()
				if id ~= WS.token then return end
				Win.Position, fit.Scale, WS.anim = home, WS.fit, false
			end)
		else
			scTw = tween(fit, 0.16, {Scale = WS.fit * 0.92}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			posTw = tween(Win, 0.16, {Position = home + UDim2.fromOffset(0, 14)}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			posTw.Completed:Connect(function()
				if id ~= WS.token then return end
				Win.Visible = false
				Win.Position, fit.Scale, WS.anim = home, WS.fit, false
			end)
		end
	end
	function WS.setShown(v)
		if v == nil then v = not WS.shownTarget end
		if v == WS.shownTarget and (v == Win.Visible) and not WS.anim then return end
		WS.shownTarget = v
		play(v)
	end
	-- a hub set Win.Visible itself: follow it
	conn(Win:GetPropertyChangedSignal("Visible"), function()
		if Win.Visible == WS.shownTarget then return end -- our own change, or already where we are going
		WS.shownTarget = Win.Visible
		if Win.Visible then play(true) return end
		-- hidden from outside: no fade (it is already gone), just tidy up any running animation
		WS.token += 1 stop()
		if WS.anim then Win.Position, fit.Scale, WS.anim = home, WS.fit, false end
	end)
	task.defer(function() if Win.Visible then play(true) end end)
end

-- resize grip: a corner bracket in the window's bottom-right corner; press it and drag to resize the menu
do
	local grip = inst("TextButton", {Text = "", AutoButtonColor = false, BackgroundTransparency = 1, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, 0, 1, 0), Size = UDim2.fromOffset(28, 28), ZIndex = 20}, Win)
	WS.parts[#WS.parts + 1] = grip -- hidden while the menu is folded
	-- only the bottom-right corner of a big rounded outline shows through a small clipping frame, so the bracket follows the window's own corner
	local clip = inst("Frame", {BackgroundTransparency = 1, BorderSizePixel = 0, ClipsDescendants = true, AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -5, 1, -5), Size = UDim2.fromOffset(20, 20), ZIndex = 21, Active = false}, grip)
	local arc = inst("Frame", {BackgroundTransparency = 1, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -2, 1, -2),
		Size = UDim2.fromOffset(60, 60), ZIndex = 21, Active = false}, clip)
	corner(arc, 7)
	local st = inst("UIStroke", {Color = C.muted, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, arc)
	themed[#themed + 1] = {st, "Color", "muted"}
	local resizing, startPos, startSize = false, nil, nil
	local MINW, MINH = 640, 340
	local function isPress(i) return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch end
	grip.MouseEnter:Connect(function() if not resizing then tween(st, 0.15, {Color = C.text}) end end)
	grip.MouseLeave:Connect(function() if not resizing then tween(st, 0.2, {Color = C.muted}) end end)
	grip.InputBegan:Connect(function(i)
		if not isPress(i) then return end
		resizing, startPos, startSize = true, i.Position, Vector2.new(Win.Size.X.Offset, Win.Size.Y.Offset)
		tween(st, 0.12, {Color = C.clay})
	end)
	conn(UIS.InputChanged, function(i)
		if not resizing or (i.UserInputType ~= Enum.UserInputType.MouseMovement and i.UserInputType ~= Enum.UserInputType.Touch) then return end
		local sc = math.max(fit.Scale, 0.1)
		local v = workspace.CurrentCamera.ViewportSize
		local d = i.Position - startPos
		local w = math.clamp(startSize.X + d.X / sc, MINW, math.max(MINW, (v.X - 20) / sc))
		local h = math.clamp(startSize.Y + d.Y / sc, MINH, math.max(MINH, (v.Y - 20) / sc))
		-- FIX: بس Size يتغير — قبل كان يعدل Position بنفس الوقت ويا UIScale ويسبب اهتزاز
		-- ويا Anchor 0,0 الزاوية العليا اليسرى تبقى ثابتة تلقائياً
		Win.Size = UDim2.fromOffset(w, h)
	end)
	conn(UIS.InputEnded, function(i)
		if not resizing or not isPress(i) then return end
		resizing = false
		WS.sizes[WS.mode] = Vector2.new(Win.Size.X.Offset, Win.Size.Y.Offset) -- fold / unfold returns to this size
		WS.user = true
		tween(st, 0.2, {Color = C.muted})
	end)
end

-- move grip: a straight line at the bottom centre of the window (same style as the corner grip); press it and drag to move the menu
do
	local mg = inst("TextButton", {Text = "", AutoButtonColor = false, BackgroundTransparency = 1, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, 0), Size = UDim2.fromOffset(96, 20), ZIndex = 20}, Win)
	WS.parts[#WS.parts + 1] = mg -- hidden while the menu is folded
	local line = th(inst("Frame", {AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -6), Size = UDim2.fromOffset(46, 3), BorderSizePixel = 0, ZIndex = 21, Active = false}, mg), "BackgroundColor3", "muted")
	corner(line, "pill")
	local held = false
	mg.MouseEnter:Connect(function() if not held then tween(line, 0.15, {BackgroundColor3 = C.text, Size = UDim2.fromOffset(56, 3)}) end end)
	mg.MouseLeave:Connect(function() if not held then tween(line, 0.2, {BackgroundColor3 = C.muted, Size = UDim2.fromOffset(46, 3)}) end end)
	mg.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			held = true
			tween(line, 0.12, {BackgroundColor3 = C.clay, Size = UDim2.fromOffset(56, 3)})
		end
	end)
	conn(UIS.InputEnded, function(i)
		if held and (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then
			held = false
			tween(line, 0.2, {BackgroundColor3 = C.muted, Size = UDim2.fromOffset(46, 3)})
		end
	end)
	dragify(mg, Win) -- same drag as the title bar
end

-- menu key (RightShift by default, changeable in Settings > Window) shows / hides the menu
conn(UIS.InputBegan, function(i, gp)
	if not gp and not WS.binding and i.KeyCode.Name == TH.key then WS.setShown() end
end)

-- floating button: a smoked-glass tile with a slowly turning accent ring; the icon turns from ≡ into X while the menu is open
-- drag it anywhere: when you let go it snaps to the nearest side of the screen and remembers where it was
do
	local SIZE, EDGE = 50, 12
	local fb = inst("TextButton", {Text = "", AutoButtonColor = false, BorderSizePixel = 0, BackgroundColor3 = WHITE, BackgroundTransparency = 0.1,
		Size = UDim2.fromOffset(SIZE, SIZE), ZIndex = 60, Visible = TH.float == true}, Gui)
	fb:SetAttribute("NoGlass", true)
	corner(fb, 16) pressable(fb)
	-- smoked glass, same as the window: lighter at the top
	local bg = inst("UIGradient", {Rotation = 90}, fb)
	painter(function() bg.Color = ColorSequence.new({ColorSequenceKeypoint.new(0, C.bg:Lerp(WHITE, 0.22)), ColorSequenceKeypoint.new(1, C.bg)}) end)
	-- accent ring: the theme gradient on the outline, fading out on one side so it reads as a turning light
	local ring = inst("UIStroke", {Color = WHITE, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, fb)
	local ringG = accentGrad(ring, 0)
	ringG.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.15), NumberSequenceKeypoint.new(1, 0.85)})
	conn(RunS.RenderStepped, function(dt)
		if fb.Visible and TH.anim ~= false then ringG.Rotation = (ringG.Rotation + dt * 70) % 360 end
	end)
	-- inner highlight line along the top edge (like the liquid pills)
	local shine = inst("Frame", {BackgroundColor3 = WHITE, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 2), Size = UDim2.new(1, -20, 0, 1),
		BackgroundTransparency = 0.5, ZIndex = 61, Active = false}, fb)
	inst("UIGradient", {Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.2), NumberSequenceKeypoint.new(1, 1)})}, shine)
	-- the icon: three lines that fold into an X
	local ico = inst("Frame", {BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(22, 22), ZIndex = 62, Active = false}, fb)
	local l1, l2, l3 = ibar(ico, 18, 2, 0, -6, 0, "text"), ibar(ico, 12, 2, -3, 0, 0, "text"), ibar(ico, 18, 2, 0, 6, 0, "text")
	for _, l in ipairs({l1, l2, l3}) do l.ZIndex = 63 end
	local function setIcon(open)
		tween(l1, 0.3, {Position = UDim2.new(0.5, 0, 0.5, open and 0 or -6), Rotation = open and 45 or 0, Size = UDim2.fromOffset(open and 17 or 18, 2)}, Enum.EasingStyle.Back)
		tween(l3, 0.3, {Position = UDim2.new(0.5, 0, 0.5, open and 0 or 6), Rotation = open and -45 or 0, Size = UDim2.fromOffset(open and 17 or 18, 2)}, Enum.EasingStyle.Back)
		tween(l2, 0.2, {Size = UDim2.fromOffset(open and 0 or 12, 2), BackgroundTransparency = open and 1 or 0})
	end
	setIcon(true)
	local lastIcon = true
	conn(RunS.Heartbeat, function()
		local v = WS.shownTarget ~= false
		if v ~= lastIcon then lastIcon = v setIcon(v) end
	end)
	-- hover: the glass clears a little and the ring gets thicker
	fb.MouseEnter:Connect(function() tween(fb, 0.18, {BackgroundTransparency = 0.02}) tween(ring, 0.18, {Thickness = 2.5}) end)
	fb.MouseLeave:Connect(function() tween(fb, 0.25, {BackgroundTransparency = 0.1}) tween(ring, 0.25, {Thickness = 2}) end)

	-- position: TH.floatPos = {left = true/false, y = pixels from the top}, snapped to a screen side
	local function screen() local a = Gui.AbsoluteSize if a.X < 1 then a = workspace.CurrentCamera.ViewportSize end return a end
	local function place(left, y, animate)
		local a = screen()
		y = math.clamp(y, EDGE, math.max(a.Y - SIZE - EDGE, EDGE))
		local goal = UDim2.fromOffset(left and EDGE or a.X - SIZE - EDGE, y)
		if animate then tween(fb, 0.4, {Position = goal}, Enum.EasingStyle.Back) else fb.Position = goal end
		TH.floatPos = {left = left, y = y}
	end
	local function restore() -- saved spot, or the middle of the left side ("Reset all settings" clears it)
		local fp = type(TH.floatPos) == "table" and TH.floatPos or {}
		place(fp.left ~= false, tonumber(fp.y) or screen().Y / 2 - SIZE / 2)
	end
	restore()
	WS.placeFloat = restore
	conn(Gui:GetPropertyChangedSignal("AbsoluteSize"), restore)

	-- tap = show / hide the menu, drag = move it (decided on release, so a shaky finger still counts as a tap)
	local st, sp, moved, tapInput = nil, nil, false, nil
	local function isPress(i) return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch end
	fb.InputBegan:Connect(function(i)
		if not isPress(i) or st then return end
		st, sp, moved, tapInput = i.Position, fb.Position, false, i.UserInputType
	end)
	conn(UIS.InputChanged, function(i)
		if not st or (i.UserInputType ~= Enum.UserInputType.MouseMovement and i.UserInputType ~= Enum.UserInputType.Touch) then return end
		local d = i.Position - st
		if not moved and Vector2.new(d.X, d.Y).Magnitude > 12 then moved = true end
		if moved then fb.Position = UDim2.fromOffset(sp.X.Offset + d.X, sp.Y.Offset + d.Y) end
	end)
	conn(UIS.InputEnded, function(i)
		if not st or i.UserInputType ~= tapInput then return end
		st = nil
		if moved then -- snap to the nearest side and remember it
			place(fb.Position.X.Offset + SIZE / 2 < screen().X / 2, fb.Position.Y.Offset, true)
			saveCfg()
		else
			WS.setShown()
		end
	end)
	WS.floatBtn = fb
end

-- sidebar: "MENU" list straight on the glass, active item marked by an accent bar on the window edge
-- it scrolls (clipped above the account card) once a hub has more tabs than fit
local Side = inst("ScrollingFrame", {Position = UDim2.fromOffset(0, 76), Size = UDim2.new(0, 164, 1, -150), BackgroundTransparency = 1, BorderSizePixel = 0,
	ScrollBarThickness = 2, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y}, Win)
th(Side, "ScrollBarImageColor3", "stroke")
inst("UIListLayout", {Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder}, Side)
inst("UIPadding", {PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6)}, Side)
th(inst("TextLabel", {Text = "MENU", FontFace = face(MED), TextSize = 11, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = -1,
	TextXAlignment = Enum.TextXAlignment.Left}, Side), "TextColor3", "muted").TextTransparency = 0.1
WS.parts[#WS.parts + 1] = Side
WS.parts[#WS.parts + 1] = divider(Win, UDim2.fromOffset(170, 80), UDim2.new(0, 1, 1, -96), true)
WS.parts[#WS.parts + 1] = divider(Win, UDim2.new(0, 20, 1, -70), UDim2.fromOffset(130, 1))
-- account card at the bottom, like the profile row in the glass sidebar
-- tap the name: full account info · tap the picture: the avatar, big
do
local UID = LP.UserId
local function thumb(kind, s) return "rbxthumb://type=" .. kind .. "&id=" .. tostring(UID) .. "&w=" .. s .. "&h=" .. s end
local Acc = inst("Frame", {Position = UDim2.new(0, 16, 1, -62), Size = UDim2.fromOffset(150, 48), BackgroundTransparency = 1}, Win)
WS.parts[#WS.parts + 1] = Acc
local av = inst("ImageButton", {AutoButtonColor = false, BackgroundColor3 = WHITE, BackgroundTransparency = 0.92, Size = UDim2.fromOffset(38, 38), Position = UDim2.fromOffset(0, 5),
	Image = thumb("AvatarHeadShot", 48)}, Acc)
corner(av, "pill") pressable(av)
local avRim = rim(av, 0.35)
av.MouseEnter:Connect(function() tween(avRim, 0.15, {Transparency = 0.05}) end)
av.MouseLeave:Connect(function() tween(avRim, 0.2, {Transparency = 0.35}) end)
local nameBtn = inst("TextButton", {Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Position = UDim2.fromOffset(44, 3), Size = UDim2.new(1, -44, 0, 40)}, Acc)
pressable(nameBtn)
local nm = th(inst("TextLabel", {Text = LP.DisplayName, FontFace = face(SEMI), TextSize = 13, BackgroundTransparency = 1, TextTruncate = Enum.TextTruncate.AtEnd,
	Position = UDim2.fromOffset(4, 4), Size = UDim2.new(1, -6, 0, 18), TextXAlignment = Enum.TextXAlignment.Left}, nameBtn), "TextColor3", "text")
th(inst("TextLabel", {Text = "@" .. LP.Name, FontFace = face(), TextSize = 10, BackgroundTransparency = 1, TextTruncate = Enum.TextTruncate.AtEnd,
	Position = UDim2.fromOffset(4, 22), Size = UDim2.new(1, -6, 0, 14), TextXAlignment = Enum.TextXAlignment.Left}, nameBtn), "TextColor3", "muted")
nameBtn.MouseEnter:Connect(function() tween(nm, 0.15, {TextColor3 = C.clay}) end)
nameBtn.MouseLeave:Connect(function() tween(nm, 0.2, {TextColor3 = C.text}) end)

-- popup: same smoked glass card as the close confirmation, centred, with an X in the corner
local popups = {}
local function popup(w, title)
	local ov = inst("TextButton", {Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 100}, Gui) -- tapping outside the card closes it
	ov:SetAttribute("NoGlass", true)
	local cd = inst("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(w, 200), BorderSizePixel = 0,
		BackgroundColor3 = WHITE, BackgroundTransparency = 0.15, Active = true}, ov)
	corner(cd, 14) rim(cd, 0.72)
	local g = inst("UIGradient", {Rotation = 90}, cd)
	painter(function() g.Color = ColorSequence.new({ColorSequenceKeypoint.new(0, C.bg:Lerp(WHITE, 0.2)), ColorSequenceKeypoint.new(0.45, C.bg:Lerp(WHITE, 0.07)), ColorSequenceKeypoint.new(1, C.bg)}) end)
	local sc = inst("UIScale", {Scale = 0.92}, cd)
	th(inst("TextLabel", {Text = title, FontFace = face(BOLD), TextSize = 15, BackgroundTransparency = 1, Position = UDim2.fromOffset(20, 16), Size = UDim2.new(1, -70, 0, 22),
		TextXAlignment = Enum.TextXAlignment.Left}, cd), "TextColor3", "text")
	local x = inst("TextButton", {Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.fromRGB(226, 72, 72), BackgroundTransparency = 1, BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 13), Size = UDim2.fromOffset(28, 28)}, cd)
	corner(x, 8) pressable(x)
	x.MouseEnter:Connect(function() tween(x, 0.15, {BackgroundTransparency = 0.78}) end)
	x.MouseLeave:Connect(function() tween(x, 0.2, {BackgroundTransparency = 1}) end)
	ibar(x, 13, 2, 0, 0, 45, "text") ibar(x, 13, 2, 0, 0, -45, "text")
	divider(cd, UDim2.fromOffset(20, 50), UDim2.new(1, -40, 0, 1))
	local P, tok = {ov = ov}, 0
	function P.open()
		for _, o in ipairs(popups) do if o ~= P then o.close() end end
		tok += 1
		ov.Visible = true
		-- shrink the card if the screen is too small for it (phones in landscape)
		local a = Gui.AbsoluteSize
		local s = math.min(1, (a.X - 20) / cd.Size.X.Offset, (a.Y - 20) / cd.Size.Y.Offset)
		sc.Scale = s * 0.92
		tween(sc, 0.28, {Scale = s}, Enum.EasingStyle.Back)
	end
	function P.close()
		if not ov.Visible then return end
		tok += 1
		local t = tok
		tween(sc, 0.15, {Scale = sc.Scale * 0.92}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(0.16, function() if tok == t then ov.Visible = false end end)
	end
	x.Activated:Connect(P.close)
	ov.Activated:Connect(P.close)
	popups[#popups + 1] = P
	return P, cd
end
conn(Win:GetPropertyChangedSignal("Visible"), function() if not Win.Visible then for _, p in ipairs(popups) do p.close() end end end)

-- liquid glass pill inside a popup (accent = filled with the theme gradient, like the Close button)
local function pill(parent, text, accent)
	local b = inst("TextButton", {Text = "", AutoButtonColor = false, BorderSizePixel = 0, BackgroundColor3 = WHITE}, parent)
	corner(b, "pill") pressable(b)
	local t = inst("TextLabel", {Text = text, FontFace = face(SEMI), TextSize = 12, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), TextTruncate = Enum.TextTruncate.AtEnd}, b)
	if accent then
		accentGrad(b, 0)
		painter(function() local c = C.clay t.TextColor3 = (0.3 * c.R + 0.59 * c.G + 0.11 * c.B) > 0.6 and Color3.new(0.08, 0.08, 0.08) or WHITE end)
		b.MouseEnter:Connect(function() tween(b, 0.18, {BackgroundTransparency = 0.12}) end)
		b.MouseLeave:Connect(function() tween(b, 0.25, {BackgroundTransparency = 0}) end)
	else
		th(t, "TextColor3", "text")
		liquid(b, true)
		b.MouseEnter:Connect(function() tween(b, 0.18, {BackgroundTransparency = math.clamp(TH.glass / 100 + 0.62, 0, 0.95)}) end)
		b.MouseLeave:Connect(function() tween(b, 0.25, {BackgroundTransparency = math.clamp(TH.glass / 100 + 0.74, 0, 0.95)}) end)
	end
	return b, t
end

-- ===== avatar viewer =====
local Avatar, ac = popup(320, "Avatar")
local pic = inst("ImageLabel", {BackgroundColor3 = WHITE, BackgroundTransparency = 0.94, BorderSizePixel = 0, Position = UDim2.fromOffset(20, 62),
	Size = UDim2.new(1, -40, 0, 280), ScaleType = Enum.ScaleType.Fit, Image = thumb("Avatar", 420)}, ac)
corner(pic, 12) rim(pic, 0.85)
local seg = inst("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(20, 352), Size = UDim2.new(1, -40, 0, 30)}, ac)
inst("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder}, seg)
local KINDS = {{"Full body", "Avatar"}, {"Bust", "AvatarBust"}, {"Head", "AvatarHeadShot"}}
local segs, picked = {}, 1
local function paintSeg()
	for i, s in ipairs(segs) do
		s.t.TextColor3 = i == picked and C.clay or C.text
		s.t.FontFace = face(i == picked and BOLD or SEMI)
	end
end
for i, k in ipairs(KINDS) do
	local b, t = pill(seg, k[1])
	b.LayoutOrder, b.Size = i, UDim2.new(1 / 3, -4, 1, 0)
	segs[i] = {b = b, t = t}
	b.Activated:Connect(function() picked = i pic.Image = thumb(k[2], 420) paintSeg() end)
end
painter(paintSeg)
ac.Size = UDim2.fromOffset(320, 402)
local function openAvatar() picked = 1 pic.Image = thumb("Avatar", 420) paintSeg() Avatar.open() end

-- ===== account info =====
local Info, ic = popup(340, "Account")
local big = inst("ImageButton", {AutoButtonColor = false, BackgroundColor3 = WHITE, BackgroundTransparency = 0.9, Image = thumb("AvatarHeadShot", 150),
	Position = UDim2.fromOffset(20, 64), Size = UDim2.fromOffset(56, 56)}, ic)
corner(big, "pill") rim(big, 0.35) pressable(big)
big.Activated:Connect(openAvatar) -- the picture here also opens the avatar viewer
th(inst("TextLabel", {Text = LP.DisplayName, FontFace = face(BOLD), TextSize = 16, BackgroundTransparency = 1, TextTruncate = Enum.TextTruncate.AtEnd,
	Position = UDim2.fromOffset(88, 72), Size = UDim2.new(1, -108, 0, 20), TextXAlignment = Enum.TextXAlignment.Left}, ic), "TextColor3", "text")
th(inst("TextLabel", {Text = "@" .. LP.Name, FontFace = face(MED), TextSize = 12, BackgroundTransparency = 1, TextTruncate = Enum.TextTruncate.AtEnd,
	Position = UDim2.fromOffset(88, 94), Size = UDim2.new(1, -108, 0, 16), TextXAlignment = Enum.TextXAlignment.Left}, ic), "TextColor3", "muted")
local y = 134
local function infoRow(k, v)
	local r = inst("Frame", {BackgroundColor3 = WHITE, BackgroundTransparency = 0.94, BorderSizePixel = 0, Position = UDim2.fromOffset(20, y), Size = UDim2.new(1, -40, 0, 28)}, ic)
	corner(r, 10)
	th(inst("TextLabel", {Text = k, FontFace = face(MED), TextSize = 12, BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(0.45, 0, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left}, r), "TextColor3", "muted")
	local val = th(inst("TextLabel", {Text = tostring(v), FontFace = face(SEMI), TextSize = 12, BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 0), Size = UDim2.new(0.55, -12, 1, 0), TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.AtEnd}, r), "TextColor3", "text")
	y += 32
	return val
end
local verified = false pcall(function() verified = LP.HasVerifiedBadge end)
infoRow("User ID", UID)
infoRow("Account age", LP.AccountAge .. (LP.AccountAge == 1 and " day" or " days"))
infoRow("Joined", os.date("%d %b %Y", os.time() - LP.AccountAge * 86400))
infoRow("Membership", LP.MembershipType == Enum.MembershipType.Premium and "Premium" or "Standard")
infoRow("Verified badge", verified and "Yes" or "No")
local country = infoRow("Country", "...")
infoRow("Language", LP.LocaleId ~= "" and LP.LocaleId or "Unknown")
task.spawn(function()
	local ok, c = pcall(function() return game:GetService("LocalizationService"):GetCountryRegionForPlayerAsync(LP) end)
	country.Text = ok and c or "Unknown"
end)
-- copy buttons (the label says "Copied" for a moment so you know it worked)
y += 6
local btns = inst("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(20, y), Size = UDim2.new(1, -40, 0, 32)}, ic)
inst("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder}, btns)
local function copyBtn(order, text, value, accent)
	local b, t = pill(btns, text, accent)
	b.LayoutOrder, b.Size = order, UDim2.new(0.5, -4, 1, 0)
	b.Activated:Connect(function()
		local ok = pcall(function() (setclipboard or toclipboard)(value) end)
		t.Text = ok and "Copied!" or "Not supported"
		task.delay(1.2, function() t.Text = text end)
	end)
end
copyBtn(1, "Copy User ID", tostring(UID))
copyBtn(2, "Copy profile link", "https://www.roblox.com/users/" .. UID .. "/profile", true)
ic.Size = UDim2.fromOffset(340, y + 32 + 20)

nameBtn.Activated:Connect(Info.open)
av.Activated:Connect(openAvatar)
end
local Pages = inst("Frame", {Position = UDim2.fromOffset(184, 80), Size = UDim2.new(1, -198, 1, -94), BackgroundTransparency = 1}, Win)
WS.parts[#WS.parts + 1] = Pages

local UI = {refresh = {}, el = {}, repaint = {}}
local tabs = {}
local function paintTabs()
	for _, o in ipairs(tabs) do
		local on = o.page.Visible
		o.btn.TextColor3 = on and C.text or C.muted
		o.btn.FontFace = face(on and SEMI or MED)
		o.bar.Visible = on
		o.chev.Visible = on
	end
	if WS.paintGear then WS.paintGear() end -- the settings button lights up while its page is open
end
function UI.tab(name, order)
	local btn = inst("TextButton", {Text = name, FontFace = face(MED), TextSize = 13, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34),
		AutoButtonColor = false, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = order or #tabs + 1}, Side)
	inst("UIPadding", {PaddingLeft = UDim.new(0, 8)}, btn)
	-- the accent bar sits on the window's left edge (inside the scroll area so it isn't clipped)
	local bar = inst("Frame", {BackgroundColor3 = WHITE, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, -14, 0.5, 0), Size = UDim2.fromOffset(3, 22), Visible = false}, btn)
	accentGrad(bar, 90)
	local chev = chevron(btn, "text", "right")
	chev.AnchorPoint, chev.Position, chev.Size, chev.Visible = Vector2.new(1, 0.5), UDim2.new(1, 0, 0.5, -1), UDim2.fromOffset(16, 20), false
	local page = inst("ScrollingFrame", {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 2,
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, Visible = false}, Pages)
	th(page, "ScrollBarImageColor3", "stroke")
	inst("UIListLayout", {Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder}, page)
	-- a little room on every side so the cards' outlines are never clipped by the scroll area
	inst("UIPadding", {PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 9), PaddingBottom = UDim.new(0, 8), PaddingTop = UDim.new(0, 3)}, page)
	local t = setmetatable({page = page, btn = btn, bar = bar, chev = chev, n = 0}, {__index = UI.el})
	local function select()
		if page.Visible then return end
		for _, o in ipairs(tabs) do o.page.Visible = false end
		page.Visible = true
		paintTabs()
		-- the new page glides up into place and the accent bar grows in
		page.Position = UDim2.fromOffset(0, 12)
		tween(page, 0.35, {Position = UDim2.new()})
		bar.Size = UDim2.fromOffset(3, 0)
		tween(bar, 0.3, {Size = UDim2.fromOffset(3, 22)}, Enum.EasingStyle.Back)
		chev.Position = UDim2.new(1, -8, 0.5, -1)
		tween(chev, 0.3, {Position = UDim2.new(1, 0, 0.5, -1)})
	end
	t.select = select -- lets code open a tab (the settings button uses it)
	btn.MouseButton1Click:Connect(select)
	btn.MouseEnter:Connect(function() if not page.Visible then tween(btn, 0.15, {TextColor3 = C.text}) end end)
	btn.MouseLeave:Connect(function() if not page.Visible then tween(btn, 0.2, {TextColor3 = C.muted}) end end)
	tabs[#tabs + 1] = t
	if #tabs == 1 then select() else paintTabs() end
	return t
end

-- ===== content (soft glassmorphism cards) =====
-- rounded translucent card with a soft tonal gradient, tinted by the ambient theme colour on the left
local function card(f)
	f.BackgroundColor3 = WHITE
	glassy(f, 0.22)
	corner(f, 14)
	rim(f, 0.9)
	local g = inst("UIGradient", {Rotation = 0}, f)
	painter(function() g.Color = ColorSequence.new(C.card:Lerp(C.clay, 0.05), C.card) end)
	-- the card brightens a touch under the mouse
	f.MouseEnter:Connect(function() tween(f, 0.18, {BackgroundTransparency = math.clamp(TH.glass / 100 + 0.14, 0, 0.95)}) end)
	f.MouseLeave:Connect(function() tween(f, 0.25, {BackgroundTransparency = math.clamp(TH.glass / 100 + 0.22, 0, 0.95)}) end)
	return f
end
local function host(t) return t.cur or t.page end -- inside the open section, or straight on the page
local function row(t, h)
	t.n += 1
	return card(inst("Frame", {Size = UDim2.new(1, 0, 0, h or 40), BorderSizePixel = 0, LayoutOrder = t.n}, host(t)))
end
-- press and hold a label that is cut off: whatever covers it hides and the full text shows; let go and everything comes back
function UI.peek(row, l)
	l.InputBegan:Connect(function(i)
		if i.UserInputType ~= Enum.UserInputType.MouseButton1 and i.UserInputType ~= Enum.UserInputType.Touch then return end
		if UI.peeking then return end
		local s = math.max(fit.Scale, 0.1)
		local TextS = game:GetService("TextService")
		local ok, sz = pcall(TextS.GetTextSize, TextS, (l.Text:gsub("<[^>]+>", "")), l.TextSize, Enum.Font.GothamMedium, Vector2.new(1e4, 100))
		if not (ok and sz.X > l.AbsoluteSize.X / s + 1) then return end -- not cut off: nothing to reveal
		UI.peeking = true
		local old = l.Size
		local lp, ls = l.AbsolutePosition, l.AbsoluteSize
		local right = row.AbsolutePosition.X + row.AbsoluteSize.X - 16 * s
		local hidden = {}
		for _, c in ipairs(row:GetChildren()) do
			if c:IsA("GuiObject") and c ~= l and c.Visible and not c:GetAttribute("txt") then
				local cp, cs = c.AbsolutePosition, c.AbsoluteSize
				if cp.X < right and cp.X + cs.X > lp.X and cp.Y < lp.Y + ls.Y and cp.Y + cs.Y > lp.Y then c.Visible = false hidden[#hidden + 1] = c end
			end
		end
		tween(l, 0.15, {Size = UDim2.new(1, -32, old.Y.Scale, old.Y.Offset)})
		local c
		c = conn(UIS.InputEnded, function(e)
			if e.UserInputType ~= Enum.UserInputType.MouseButton1 and e.UserInputType ~= Enum.UserInputType.Touch then return end
			c:Disconnect() UI.peeking = false
			for _, h in ipairs(hidden) do if h.Parent then h.Visible = true end end
			tween(l, 0.15, {Size = old})
		end)
	end)
end
local function lbl(parent, text, rightPad)
	local l = th(inst("TextLabel", {Text = text, FontFace = face(MED), TextSize = 13, BackgroundTransparency = 1, TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -(rightPad or 32), 1, 0), TextXAlignment = Enum.TextXAlignment.Left}, parent), "TextColor3", "text")
	l:SetAttribute("txt", true)
	UI.peek(parent, l)
	return l
end
-- collapsible section: tap the header to fold / unfold everything under it (until the next section)
-- T:section("Name")        open
-- T:section("Name", true)  starts folded
-- T:sectionEnd()           what comes after goes back straight on the page
function UI.el:section(text, collapsed)
	self.n += 1
	local wrap = inst("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = self.n}, self.page)
	inst("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder}, wrap)
	local head = inst("TextButton", {Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 1}, wrap)
	local l = th(inst("TextLabel", {Text = string.upper(text), FontFace = face(MED), TextSize = 11, BackgroundTransparency = 1, TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(4, 8), Size = UDim2.new(1, -34, 0, 20), TextXAlignment = Enum.TextXAlignment.Left}, head), "TextColor3", "muted")
	local ch = chevron(head, "muted", "down")
	ch.Position = UDim2.new(1, -12, 0, 18)
	ch.Rotation = collapsed and -90 or 0 -- the down arrow turns to point right while folded
	local clip = inst("Frame", {BackgroundTransparency = 1, ClipsDescendants = true, Size = UDim2.new(1, 0, 0, 0), LayoutOrder = 2}, wrap)
	-- a 2px inset so the cards' outlines are not cut by the clipping
	local body = inst("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(2, 2), Size = UDim2.new(1, -4, 0, 0), AutomaticSize = Enum.AutomaticSize.Y}, clip)
	local lay = inst("UIListLayout", {Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder}, body)
	-- one number (0 folded … 1 open) drives the height, so it always matches the content, even while a dropdown inside grows
	local p = inst("NumberValue", {Value = collapsed and 0 or 1}, wrap)
	local function upd()
		local h = lay.AbsoluteContentSize.Y / math.max(fit.Scale, 0.1)
		clip.Size = UDim2.new(1, 0, 0, math.floor((h + 6) * p.Value + 0.5))
		clip.Visible = p.Value > 0.001
	end
	lay:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(upd)
	fit:GetPropertyChangedSignal("Scale"):Connect(upd)
	p.Changed:Connect(upd)
	upd()
	local open = not collapsed
	local S_ = {body = body}
	function S_.set(on)
		if on == open then return end
		open = on
		if not on and UI.openChoice and UI.openChoice.f and UI.openChoice.f:IsDescendantOf(body) then UI.openChoice.close() end
		tween(ch, 0.25, {Rotation = on and 0 or -90})
		tween(p, on and 0.32 or 0.24, {Value = on and 1 or 0})
	end
	function S_.toggle() S_.set(not open) end
	head.MouseButton1Click:Connect(S_.toggle)
	head.MouseEnter:Connect(function() tween(l, 0.15, {TextColor3 = C.text}) end)
	head.MouseLeave:Connect(function() tween(l, 0.2, {TextColor3 = C.muted}) end)
	self.cur = body -- the next elements go inside this section
	return S_
end
function UI.el:sectionEnd() self.cur = nil end

-- sub-tabs: a pill bar at the top of the tab; the selected one is marked by a sliding accent pill
-- local Home = T:subtab("Home")  then  Home:toggle(...), Home:section(...) like a normal tab
local function onAccent() local c = C.clay return (0.3 * c.R + 0.59 * c.G + 0.11 * c.B) > 0.6 and Color3.new(0.08, 0.08, 0.08) or WHITE end
function UI.el:subtab(name)
	local t = self.parent or self -- a sub-tab of a sub-tab goes on the same bar
	if not t.subBar then
		t.subs = {}
		local bar = inst("Frame", {Size = UDim2.new(1, 0, 0, 36), LayoutOrder = -10000, BorderSizePixel = 0, BackgroundColor3 = WHITE}, t.page)
		corner(bar, "pill") glassy(bar, 0.8) rim(bar, 0.85)
		-- ElasticBehavior Never: the bar stops exactly at the first / last sub-tab, no bounce past them
		local sc = inst("ScrollingFrame", {Position = UDim2.fromOffset(4, 4), Size = UDim2.new(1, -8, 1, -8), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 0,
			ScrollingDirection = Enum.ScrollingDirection.X, ElasticBehavior = Enum.ElasticBehavior.Never, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.None,
			ScrollingEnabled = false}, bar)
		local ind = inst("Frame", {BackgroundColor3 = WHITE, BorderSizePixel = 0, Size = UDim2.new(0, 0, 1, 0), ZIndex = 1}, sc)
		corner(ind, "pill") accentGrad(ind, 0)
		local rowF = inst("Frame", {BackgroundTransparency = 1, Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, ZIndex = 2}, sc)
		local rowLay = inst("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Center}, rowF)
		local holder = inst("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = -9999}, t.page)

		-- arrows at both ends: only shown when the sub-tabs don't fit, dimmed when there is nothing more that way
		local function arrow(left)
			local a = inst("TextButton", {Text = "", AutoButtonColor = false, BackgroundColor3 = WHITE, BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false,
				AnchorPoint = Vector2.new(left and 0 or 1, 0.5), Position = left and UDim2.new(0, 4, 0.5, 0) or UDim2.new(1, -4, 0.5, 0), Size = UDim2.fromOffset(24, 24)}, bar)
			corner(a, "pill") pressable(a)
			local ic = chevron(a, "text", "right")
			ic.Position, ic.Rotation = UDim2.fromScale(0.5, 0.5), left and 180 or 0
			a.MouseEnter:Connect(function() if a:GetAttribute("on") then tween(a, 0.15, {BackgroundTransparency = 0.85}) end end)
			a.MouseLeave:Connect(function() tween(a, 0.2, {BackgroundTransparency = 1}) end)
			return a, ic
		end
		local aL, icL = arrow(true)
		local aR, icR = arrow(false)

		local B = {sc = sc, ind = ind, row = rowF, holder = holder}
		local function scale() return math.max(fit.Scale, 0.1) end
		local function maxX() return math.max(sc.AbsoluteCanvasSize.X - sc.AbsoluteWindowSize.X, 0) / scale() end
		local function paintArrows()
			local x, m = sc.CanvasPosition.X, maxX()
			local canL, canR = x > 0.5, x < m - 0.5
			aL:SetAttribute("on", canL) aR:SetAttribute("on", canR)
			for _, f in ipairs(icL:GetChildren()) do tween(f, 0.15, {BackgroundTransparency = canL and 0 or 0.75}) end
			for _, f in ipairs(icR:GetChildren()) do tween(f, 0.15, {BackgroundTransparency = canR and 0 or 0.75}) end
		end
		local function refresh()
			local s = scale()
			local contentW = rowLay.AbsoluteContentSize.X / s
			local full = bar.AbsoluteSize.X / s - 8
			local over = contentW > full + 1 -- scrolling only when it is needed
			sc.Position = over and UDim2.fromOffset(30, 4) or UDim2.fromOffset(4, 4)
			sc.Size = over and UDim2.new(1, -60, 1, -8) or UDim2.new(1, -8, 1, -8)
			sc.CanvasSize = UDim2.fromOffset(contentW, 0)
			sc.ScrollingEnabled = over
			aL.Visible, aR.Visible = over, over
			if not over then sc.CanvasPosition = Vector2.new(0, 0) end
			task.defer(paintArrows)
		end
		-- scroll so a sub-tab is fully in view, never past the last one
		local scrollTw
		local function goTo(x, instant)
			x = math.clamp(x, 0, maxX())
			if scrollTw then scrollTw:Cancel() end
			if instant then sc.CanvasPosition = Vector2.new(x, 0) else scrollTw = tween(sc, 0.3, {CanvasPosition = Vector2.new(x, 0)}) end
		end
		function B.show(btn, instant)
			if not sc.ScrollingEnabled then return end
			local s = scale()
			local x = (btn.AbsolutePosition.X - rowF.AbsolutePosition.X) / s
			local w, view, cur = btn.AbsoluteSize.X / s, sc.AbsoluteWindowSize.X / s, sc.CanvasPosition.X
			if x < cur then goTo(x - 4, instant) elseif x + w > cur + view then goTo(x + w - view + 4, instant) end
		end
		aL.Activated:Connect(function() goTo(sc.CanvasPosition.X - sc.AbsoluteWindowSize.X / scale() * 0.7) end)
		aR.Activated:Connect(function() goTo(sc.CanvasPosition.X + sc.AbsoluteWindowSize.X / scale() * 0.7) end)
		-- mouse wheel over the bar scrolls it sideways
		sc.InputChanged:Connect(function(i)
			if i.UserInputType == Enum.UserInputType.MouseWheel and sc.ScrollingEnabled then goTo(sc.CanvasPosition.X - i.Position.Z * 60) end
		end)
		rowLay:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(refresh)
		bar:GetPropertyChangedSignal("AbsoluteSize"):Connect(refresh)
		fit:GetPropertyChangedSignal("Scale"):Connect(refresh)
		sc:GetPropertyChangedSignal("CanvasPosition"):Connect(paintArrows)
		task.defer(refresh)
		t.subBar = B
		painter(function() for _, o in ipairs(t.subs) do o.btn.TextColor3 = (t.subSel == o) and onAccent() or C.muted end end)
	end
	local B = t.subBar
	local i = #t.subs + 1
	local btn = inst("TextButton", {Text = name, FontFace = face(SEMI), TextSize = 12, AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.new(0, 0, 1, 0),
		AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = i, TextColor3 = C.muted}, B.row)
	inst("UIPadding", {PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14)}, btn)
	pressable(btn)
	local pg = inst("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Visible = false, LayoutOrder = i}, B.holder)
	inst("UIListLayout", {Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder}, pg)
	local pad = inst("UIPadding", {}, pg)
	local s = setmetatable({page = pg, n = 0, scroller = t.page, parent = t, btn = btn}, {__index = UI.el})
	t.subs[i] = s
	local function moveInd(instant)
		local sc = math.max(fit.Scale, 0.1)
		local goal = {Position = UDim2.fromOffset((btn.AbsolutePosition.X - B.row.AbsolutePosition.X) / sc, 0), Size = UDim2.new(0, btn.AbsoluteSize.X / sc, 1, 0)}
		if instant then B.ind.Position, B.ind.Size = goal.Position, goal.Size else tween(B.ind, 0.32, goal) end
	end
	local function select(instant)
		if t.subSel == s and not instant then return end
		if UI.openChoice then UI.openChoice.close() end
		t.subSel = s
		for _, o in ipairs(t.subs) do
			o.page.Visible = o == s
			tween(o.btn, 0.2, {TextColor3 = o == s and onAccent() or C.muted})
		end
		moveInd(instant)
		B.show(btn, instant) -- bring it into view if the bar is scrolled
		-- the new sub-page glides up into place
		pad.PaddingTop = UDim.new(0, 12)
		tween(pad, 0.3, {PaddingTop = UDim.new(0, 0)})
	end
	btn.MouseButton1Click:Connect(function() select() end)
	btn.MouseEnter:Connect(function() if t.subSel ~= s then tween(btn, 0.15, {TextColor3 = C.text}) end end)
	btn.MouseLeave:Connect(function() if t.subSel ~= s then tween(btn, 0.2, {TextColor3 = C.muted}) end end)
	btn:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() if t.subSel == s then moveInd(true) end end)
	btn:GetPropertyChangedSignal("AbsolutePosition"):Connect(function() if t.subSel == s then moveInd(true) end end)
	if i == 1 then select(true) end
	return s
end
local function desc(f, l, text, rightPad)
	if not text then return end
	l.Position, l.Size = UDim2.fromOffset(16, 7), UDim2.new(1, -rightPad, 0, 18)
	local dl = th(inst("TextLabel", {Text = text, FontFace = face(), TextSize = 11, BackgroundTransparency = 1, TextWrapped = true,
		Position = UDim2.fromOffset(16, 26), Size = UDim2.new(1, -rightPad, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top}, f), "TextColor3", "muted")
	dl:SetAttribute("txt", true)
	f.AutomaticSize = Enum.AutomaticSize.Y
	inst("UIPadding", {PaddingBottom = UDim.new(0, 10)}, f)
	return dl
end
-- liquid glass switch; when on it fills with the accent and glows
-- store (optional): the table the key lives in (S by default; the settings page uses TH)
function UI.el:toggle(text, key, cb, d, store)
	store = store or S
	local f = row(self, d and 58) desc(f, lbl(f, text, 78), d, 78)
	local sw = inst("Frame", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.5, 0), Size = UDim2.fromOffset(42, 24), BorderSizePixel = 0}, f)
	if d then sw.AnchorPoint, sw.Position = Vector2.new(1, 0), UDim2.new(1, -16, 0, 9) end
	corner(sw, "pill")
	local edge, shine, sheen = liquid(sw)
	local g = accentGrad(sw, 0)
	local glow = inst("UIStroke", {Color = C.clay, Thickness = 3, Transparency = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, sw)
	themed[#themed + 1] = {glow, "Color", "clay"}
	local knob = inst("Frame", {AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.fromOffset(18, 18), Position = UDim2.new(0, 3, 0.5, 0), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 2}, sw)
	corner(knob, "pill")
	local first = true
	local function paint()
		local on = store[key] and true or false
		sheen.Enabled, g.Enabled, edge.Enabled, shine.Visible = not on, on, not on, not on
		local t = first and 0 or 0.22
		tween(sw, t, {BackgroundTransparency = on and 0 or math.clamp(TH.glass / 100 + 0.82, 0, 0.95)})
		tween(glow, t + 0.1, {Transparency = 1})
		-- the knob stretches a little while it slides, like a drop of liquid
		if not first then
			tween(knob, 0.1, {Size = UDim2.fromOffset(24, 18)}).Completed:Connect(function() tween(knob, 0.18, {Size = UDim2.fromOffset(18, 18)}) end)
		end
		tween(knob, t + 0.06, {Position = on and UDim2.new(0, 21, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)})
		first = false
	end
	inst("TextButton", {Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 0}, f).MouseButton1Click:Connect(function()
		store[key] = not store[key] paint() if cb then cb(store[key]) end
	end)
	paint()
	UI.refresh[#UI.refresh + 1] = function() paint() if cb then cb(store[key]) end end
	UI.repaint[#UI.repaint + 1] = paint
	return paint
end
-- slim track with a glowing accent fill (like the progress ring in the soft glass widget)
function UI.el:slider(text, key, min, max, step, cb, d, store)
	store = store or S
	local dy = d and 26 or 0
	local f = row(self, 56 + dy)
	local l = lbl(f, text, 116) l.Size = UDim2.new(1, -116, 0, 32) -- keeps clear of the value on the right
	desc(f, l, d, 116)
	local val = th(inst("TextLabel", {FontFace = face(SEMI), TextSize = 13, BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 0), Size = UDim2.fromOffset(80, 32), TextXAlignment = Enum.TextXAlignment.Right}, f), "TextColor3", "text")
	local bar = inst("Frame", {Position = UDim2.new(0, 16, 0, 38 + dy), Size = UDim2.new(1, -32, 0, 4), BackgroundColor3 = WHITE, BackgroundTransparency = 0.86, BorderSizePixel = 0}, f)
	corner(bar, "pill")
	local fill = inst("Frame", {Size = UDim2.fromScale(0, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0}, bar)
	corner(fill, "pill") accentGrad(fill, 0)
	local knob = inst("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(1, 0.5), Size = UDim2.fromOffset(14, 14), BackgroundColor3 = WHITE, BorderSizePixel = 0}, fill)
	corner(knob, "pill")
	themed[#themed + 1] = {inst("UIStroke", {Color = C.clay, Thickness = 3, Transparency = 0.55}, knob), "Color", "clay"}
	local hit = inst("TextButton", {Text = "", BackgroundTransparency = 1, Position = UDim2.new(0, 8, 0, 28 + dy), Size = UDim2.new(1, -16, 0, 22)}, f)
	local function paint() fill.Size = UDim2.fromScale(math.clamp((store[key] - min) / (max - min), 0, 1), 1) val.Text = tostring(store[key]) end
	local dragging = false
	local function set(x)
		local a = math.clamp((x - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1)
		local v = math.floor((min + (max - min) * a) / step + 0.5) * step
		if step < 1 then v = tonumber(string.format("%.2f", v)) end
		store[key] = v paint() if cb then cb(v) end
	end
	hit.MouseButton1Down:Connect(function(x) dragging = true (self.scroller or self.page).ScrollingEnabled = false set(x) end)
	conn(UIS.InputChanged, function(i) if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then set(i.Position.X) end end)
	conn(UIS.InputEnded, function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = false (self.scroller or self.page).ScrollingEnabled = true end end)
	paint()
	UI.refresh[#UI.refresh + 1] = paint
	return paint
end
-- liquid glass pill that cycles through the options
-- dropdown: the button itself grows downward and shows the options inside it (the card grows with it and pushes what's below)
conn(Win:GetPropertyChangedSignal("Visible"), function() if not Win.Visible and UI.openChoice then UI.openChoice.close() end end)
function UI.el:choice(text, key, opts, cb, d, store, multi) -- multi: nil = one, true = many, number = max
	store = store or S
	if multi and type(store[key]) ~= "table" then store[key] = {store[key]} end
	local function isSel(o)
		if multi then return table.find(store[key], o) ~= nil end
		return store[key] == o
	end
	local BASE, TOP, ITEM, GAP = d and 58 or 40, d and 8 or 7, 28, 2
	local f = row(self, d and 58)
	local name = lbl(f, text, 156)
	local dl = desc(f, name, d, 156)
	if not d then name.Size = UDim2.new(1, -156, 0, BASE) end -- the label stays in the top 40px while the card grows
	local b = inst("TextButton", {Text = "", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, TOP), Size = UDim2.fromOffset(132, 26), AutoButtonColor = false}, f)
	local cr = inst("UICorner", {CornerRadius = UDim.new(1, 0)}, b)
	liquid(b) pressable(b)
	local head = th(inst("TextLabel", {FontFace = face(MED), TextSize = 12, BackgroundTransparency = 1, TextTruncate = Enum.TextTruncate.AtEnd, TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -34, 0, 26), ZIndex = 2}, b), "TextColor3", "text")
	local arrowIc, setArrow = chevron(b, "muted", "down")
	arrowIc.Position = UDim2.new(1, -15, 0, 13)
	-- the option list lives inside the grown button
	local cont = inst("ScrollingFrame", {AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, TOP + 26), Size = UDim2.fromOffset(132, 0), BackgroundTransparency = 1, BorderSizePixel = 0,
		ScrollBarThickness = 2, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ClipsDescendants = true, Visible = false, ZIndex = 2}, f)
	inst("UIListLayout", {Padding = UDim.new(0, GAP), SortOrder = Enum.SortOrder.LayoutOrder}, cont)
	inst("UIPadding", {PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6)}, cont)
	local target = math.min(#opts, 6) * (ITEM + GAP) - GAP + 8 -- list height + bottom margin
	-- one number drives the button, the list and the card height, so they always move together
	local hv = inst("NumberValue", {Value = 0}, f)
	local curW, textW, open = 132, 110, false
	local function layout()
		local v = hv.Value
		b.Size = UDim2.fromOffset(curW, 26 + v)
		cont.Size = UDim2.fromOffset(curW, math.max(v - 8, 0))
		if not d then f.Size = UDim2.new(1, 0, 0, BASE + v) end -- with a description the card sizes itself
	end
	hv.Changed:Connect(layout)
	local WinScale = fit -- the menu's UIScale (declared before this local function shadows the name)
	local function fit()
		local maxW = f.AbsoluteSize.X > 0 and math.floor(f.AbsoluteSize.X / math.max(WinScale.Scale, 0.1) * 0.6) or 260
		curW = math.clamp(textW + 28, 132, math.clamp(maxW, 132, 170)) -- the button never gets wider than 170, long names are cut with ...
		name.Size = UDim2.new(1, -(curW + 30), name.Size.Y.Scale, name.Size.Y.Offset)
		if dl then dl.Size = UDim2.new(1, -(curW + 30), 0, 0) end -- the description wraps before the button
		layout()
	end
	local items = {}
	local function paint()
		if multi then
			local names = {}
			for _, v in ipairs(store[key]) do names[#names + 1] = tostring(v) end
			head.Text = #names > 0 and table.concat(names, ", ") or "None"
		else
			head.Text = tostring(store[key])
		end
		setArrow(open and "up" or "down")
		local ok, sz = pcall(game:GetService("TextService").GetTextSize, game:GetService("TextService"), head.Text, 12, Enum.Font.GothamMedium, Vector2.new(2000, 26))
		textW = ok and sz.X + 20 or 110
		for _, e in ipairs(items) do
			local sel = isSel(e.o)
			e.t.TextColor3 = sel and C.clay or C.text
			e.t.FontFace = face(sel and SEMI or MED)
			e.ck.Visible = sel
			e.it.BackgroundTransparency = sel and 0.88 or 1
			e.sel = sel
		end
		fit()
	end
	local function setOpen(on)
		if on == open then return end
		open = on
		if on then
			if UI.openChoice then UI.openChoice.close() end
			UI.openChoice = {close = function() setOpen(false) end, f = f}
			cont.Visible = true
			tween(cr, 0.25, {CornerRadius = UDim.new(0, 14)})
			tween(hv, 0.3, {Value = target})
		else
			if UI.openChoice and UI.openChoice.f == f then UI.openChoice = nil end
			tween(cr, 0.25, {CornerRadius = UDim.new(1, 0)})
			tween(hv, 0.22, {Value = 0}).Completed:Connect(function() if not open then cont.Visible = false end end)
		end
		paint()
	end
	for i, o in ipairs(opts) do
		local it = inst("TextButton", {Text = "", AutoButtonColor = false, BackgroundColor3 = WHITE, BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, ITEM), LayoutOrder = i, ZIndex = 3}, cont)
		corner(it, "pill")
		local t = th(inst("TextLabel", {Text = tostring(o), FontFace = face(MED), TextSize = 12, BackgroundTransparency = 1, TextTruncate = Enum.TextTruncate.AtEnd, TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -36, 1, 0), ZIndex = 4}, it), "TextColor3", "text")
		local ck = inst("Frame", {BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 0),
			Size = UDim2.fromOffset(16, ITEM), Visible = false, ZIndex = 4, Active = false}, it)
		ibar(ck, 5, 2, -2.5, 1, 45, "clay") ibar(ck, 10, 2, 2.3, -0.6, -45, "clay")
		local e = {it = it, t = t, ck = ck, o = o}
		items[i] = e
		it.MouseEnter:Connect(function() if not e.sel then tween(it, 0.15, {BackgroundTransparency = 0.92}) end end)
		it.MouseLeave:Connect(function() if not e.sel then tween(it, 0.2, {BackgroundTransparency = 1}) end end)
		it.Activated:Connect(function()
			if not multi then store[key] = o setOpen(false) if cb then cb(o) end return end
			local adding = not isSel(o)
			if adding and type(multi) == "number" and #store[key] >= multi then return end -- reached the limit
			local picked = {}
			for _, v in ipairs(opts) do -- keeps the same order as the options
				local keep = isSel(v)
				if v == o then keep = adding end
				if keep then picked[#picked + 1] = v end
			end
			store[key] = picked
			paint()
			if cb then cb(table.clone(picked)) end
		end)
	end
	b.MouseButton1Click:Connect(function() setOpen(not open) end)
	f:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	paint()
	UI.refresh[#UI.refresh + 1] = paint
	UI.repaint[#UI.repaint + 1] = paint
	return paint
end
function UI.el:multi(text, key, opts, cb, d, max, store)
	return self:choice(text, key, opts, cb, d, store, max or true)
end
function UI.el:button(text, fn, d)
	self.n += 1
	local b = th(inst("TextButton", {Text = d and (text .. "\n<font size=\"11\" transparency=\"0.4\">" .. d:gsub("<(%s)", "&lt;%1") .. "</font>") or text, RichText = true, FontFace = face(SEMI),
		TextSize = 13, Size = UDim2.new(1, 0, 0, d and 50 or 38), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, AutoButtonColor = false, LayoutOrder = self.n}, host(self)), "TextColor3", "text")
	inst("UIPadding", {PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 18), PaddingRight = UDim.new(0, 18)}, b)
	corner(b, "pill")
	local _, shine = liquid(b, true) pressable(b)
	-- the padding shifts children too: put the top shine back on the edge
	shine.Position, shine.Size = UDim2.new(0.5, 0, 0, -7), UDim2.new(1, 18, 0, 1)
	b.MouseEnter:Connect(function() tween(b, 0.18, {BackgroundTransparency = math.clamp(TH.glass / 100 + 0.62, 0, 0.95)}) end)
	b.MouseLeave:Connect(function() tween(b, 0.25, {BackgroundTransparency = math.clamp(TH.glass / 100 + 0.74, 0, 0.95)}) end)
	b.MouseButton1Click:Connect(function() task.spawn(fn) end)
	return b
end
function UI.el:input(text, placeholder, cb)
	local f = row(self) lbl(f, text, 204)
	local box = th(th(inst("TextBox", {PlaceholderText = placeholder, Text = "", FontFace = face(MED), TextSize = 12,
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(170, 26), ClearTextOnFocus = false, TextTruncate = Enum.TextTruncate.AtEnd, ClipsDescendants = true}, f), "TextColor3", "text"), "PlaceholderColor3", "muted")
	corner(box, "pill") liquid(box)
	inst("UIPadding", {PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10)}, box)
	box.FocusLost:Connect(function(enter) if cb then cb(box.Text, enter) end end)
	return box
end
function UI.el:label(text)
	self.n += 1
	local f = card(inst("Frame", {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BorderSizePixel = 0, LayoutOrder = self.n}, host(self)))
	inst("UIPadding", {PaddingTop = UDim.new(0, 11), PaddingBottom = UDim.new(0, 11), PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16)}, f)
	local l = th(inst("TextLabel", {Text = text, RichText = true, FontFace = face(), TextSize = 13, BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, LineHeight = 1.2}, f), "TextColor3", "text")
	return function(s) l.Text = s end
end
function UI.el:list(h)
	local f = row(self, h)
	local sc = th(inst("ScrollingFrame", {Size = UDim2.new(1, -10, 1, -10), Position = UDim2.fromOffset(5, 5), BackgroundTransparency = 1, BorderSizePixel = 0,
		ScrollBarThickness = 2, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y}, f), "ScrollBarImageColor3", "stroke")
	inst("UIListLayout", {Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder}, sc)
	return sc
end
-- ===== extra elements =====
local TextS = game:GetService("TextService")
local function textW(t, size) local ok, v = pcall(TextS.GetTextSize, TextS, t, size or 12, Enum.Font.GothamMedium, Vector2.new(2000, 40)) return ok and v.X or 60 end
-- tightRow: a row with a description gets exactly the height its text needs (no extra empty space at the bottom)
local function tightRow(f, dl, minH)
	if not dl then return end
	f.AutomaticSize = Enum.AutomaticSize.None
	for _, c in ipairs(f:GetChildren()) do if c:IsA("UIPadding") then c:Destroy() end end
	local function upd()
		local sc = math.max(fit.Scale, 0.1)
		f.Size = UDim2.new(1, 0, 0, math.max(minH or 44, 26 + dl.AbsoluteSize.Y / sc + 9))
	end
	dl:GetPropertyChangedSignal("AbsoluteSize"):Connect(upd)
	fit:GetPropertyChangedSignal("Scale"):Connect(upd)
	upd()
end
local function isKey(i) return i.UserInputType == Enum.UserInputType.Keyboard end

-- keybind: a pill showing the key. Click it, then press a key (Esc = cancel, Backspace = none).
-- cb() runs every time that key is pressed (not while typing in a text box); onChange(name) when the key is changed
-- T:keybind("Fly", "FlyKey", function() ... end, "desc", function(newKey) end)
function UI.el:keybind(text, key, cb, d, onChange)
	if type(S[key]) ~= "string" then S[key] = "" end
	local f = row(self, d and 58) tightRow(f, desc(f, lbl(f, text, 150), d, 150), 44)
	local b = inst("TextButton", {Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(80, 26)}, f)
	if d then b.AnchorPoint, b.Position = Vector2.new(1, 0), UDim2.new(1, -14, 0, 8) end
	corner(b, "pill") liquid(b) pressable(b)
	local t = inst("TextLabel", {FontFace = face(SEMI), TextSize = 12, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2, TextTruncate = Enum.TextTruncate.AtEnd}, b)
	local binding = false
	local function paint()
		t.Text = binding and "Press a key..." or (S[key] ~= "" and S[key] or "None")
		t.TextColor3 = binding and C.clay or (S[key] ~= "" and C.text or C.muted)
		tween(b, 0.2, {Size = UDim2.fromOffset(math.clamp(textW(t.Text) + 28, 64, 140), 26)})
	end
	b.MouseButton1Click:Connect(function()
		if binding or WS.binding then return end
		binding, WS.binding = true, true
		paint()
		local c
		c = conn(UIS.InputBegan, function(i)
			if not isKey(i) then return end
			c:Disconnect()
			if i.KeyCode == Enum.KeyCode.Backspace then S[key] = ""
			elseif i.KeyCode ~= Enum.KeyCode.Escape then S[key] = i.KeyCode.Name end
			binding = false
			task.defer(function() WS.binding = false end) -- this key press must not trigger anything else
			paint() save()
			if onChange then onChange(S[key]) end
		end)
	end)
	conn(UIS.InputBegan, function(i, gp)
		if gp or binding or WS.binding or not isKey(i) or S[key] == "" then return end
		if i.KeyCode.Name == S[key] and cb then cb() end
	end)
	paint()
	UI.refresh[#UI.refresh + 1] = paint
	UI.repaint[#UI.repaint + 1] = paint
	return paint
end

-- segmented: a row of options with a sliding accent pill (a one-choice picker that shows every option at once)
-- T:segmented("Mode", "Mode", {"Low", "Mid", "High"}, function(v) end)
function UI.el:segmented(text, key, opts, cb)
	local n = #opts
	local f = row(self, 80)
	lbl(f, text, 32).Size = UDim2.new(1, -32, 0, 34)
	local bar = inst("Frame", {Position = UDim2.fromOffset(14, 36), Size = UDim2.new(1, -28, 0, 32), BackgroundColor3 = WHITE, BorderSizePixel = 0}, f)
	corner(bar, "pill") glassy(bar, 0.82) rim(bar, 0.88)
	local ind = inst("Frame", {BackgroundColor3 = WHITE, BorderSizePixel = 0, Size = UDim2.new(1 / n, -6, 1, -6)}, bar)
	corner(ind, "pill") accentGrad(ind, 0)
	local btns = {}
	local function idx() return table.find(opts, S[key]) or 1 end
	local function paint(instant)
		local i = idx()
		local goal = UDim2.new((i - 1) / n, 3, 0, 3)
		if instant then ind.Position = goal else tween(ind, 0.3, {Position = goal}) end
		for j, b in ipairs(btns) do
			b.TextColor3 = j == i and onAccent() or C.muted
			b.FontFace = face(j == i and SEMI or MED)
		end
	end
	for j, o in ipairs(opts) do
		local b = inst("TextButton", {Text = tostring(o), FontFace = face(MED), TextSize = 12, AutoButtonColor = false, BackgroundTransparency = 1, TextTruncate = Enum.TextTruncate.AtEnd,
			Position = UDim2.fromScale((j - 1) / n, 0), Size = UDim2.fromScale(1 / n, 1), ZIndex = 2}, bar)
		btns[j] = b
		b.MouseButton1Click:Connect(function()
			if S[key] == o then return end
			S[key] = o paint() if cb then cb(o) end
		end)
		b.MouseEnter:Connect(function() if idx() ~= j then tween(b, 0.15, {TextColor3 = C.text}) end end)
		b.MouseLeave:Connect(function() if idx() ~= j then tween(b, 0.2, {TextColor3 = C.muted}) end end)
	end
	if S[key] == nil then S[key] = opts[1] end
	paint(true)
	UI.refresh[#UI.refresh + 1] = function() paint() end
	UI.repaint[#UI.repaint + 1] = function() paint(true) end
	return paint
end

-- stepper: [ - value + ]; tap to step once, hold to keep going
-- T:stepper("Amount", "Amount", 0, 10, 1, function(v) end)
function UI.el:stepper(text, key, min, max, step, cb, d)
	S[key] = tonumber(S[key]) or min
	local f = row(self, d and 58) desc(f, lbl(f, text, 150), d, 150)
	local box = inst("Frame", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(118, 28), BorderSizePixel = 0}, f)
	if d then box.AnchorPoint, box.Position = Vector2.new(1, 0), UDim2.new(1, -14, 0, 8) end
	corner(box, "pill") liquid(box)
	local val = th(inst("TextLabel", {FontFace = face(SEMI), TextSize = 13, BackgroundTransparency = 1, Position = UDim2.fromOffset(30, 0), Size = UDim2.new(1, -60, 1, 0), ZIndex = 2}, box), "TextColor3", "text")
	local minus, plus
	local function paint()
		val.Text = tostring(S[key])
		for _, f2 in ipairs(minus.ico:GetChildren()) do f2.BackgroundTransparency = S[key] <= min and 0.7 or 0 end
		for _, f2 in ipairs(plus.ico:GetChildren()) do f2.BackgroundTransparency = S[key] >= max and 0.7 or 0 end
	end
	local function change(dir)
		local v = math.clamp(S[key] + dir * step, min, max)
		if step < 1 then v = tonumber(string.format("%.2f", v)) end
		if v == S[key] then return end
		S[key] = v paint() if cb then cb(v) end
	end
	local function sbtn(dir)
		local b = inst("TextButton", {Text = "", AutoButtonColor = false, BackgroundColor3 = WHITE, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 2,
			AnchorPoint = Vector2.new(dir < 0 and 0 or 1, 0.5), Position = UDim2.new(dir < 0 and 0 or 1, dir < 0 and 2 or -2, 0.5, 0), Size = UDim2.fromOffset(24, 24)}, box)
		corner(b, "pill") pressable(b)
		local ico = inst("Frame", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Active = false}, b)
		ibar(ico, 10, 2, 0, 0, 0, "text").ZIndex = 3
		if dir > 0 then ibar(ico, 2, 10, 0, 0, 0, "text").ZIndex = 3 end
		b.MouseEnter:Connect(function() tween(b, 0.15, {BackgroundTransparency = 0.85}) end)
		b.MouseLeave:Connect(function() tween(b, 0.2, {BackgroundTransparency = 1}) end)
		-- hold: one step now, then repeats faster after a short pause
		local hold = 0
		b.MouseButton1Down:Connect(function()
			hold += 1
			local id = hold
			change(dir)
			task.delay(0.4, function()
				while hold == id and b.Parent and H.alive do change(dir) task.wait(0.07) end
			end)
		end)
		local function release() hold += 1 end
		b.MouseButton1Up:Connect(release) b.MouseLeave:Connect(release)
		return {b = b, ico = ico}
	end
	minus, plus = sbtn(-1), sbtn(1)
	paint()
	UI.refresh[#UI.refresh + 1] = paint
	return paint
end

-- progress: a read-only bar for things the hub tracks (farm progress, cooldowns...)
-- local set = T:progress("Farming", 0, 100)   then   set(40)  or  set(40, "Farming (wave 2)")
function UI.el:progress(text, value, max)
	max = max or 100
	local f = row(self, 56)
	local l = lbl(f, text, 90) l.Size = UDim2.new(1, -90, 0, 32)
	local pct = th(inst("TextLabel", {FontFace = face(SEMI), TextSize = 13, BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 0), Size = UDim2.fromOffset(60, 32), TextXAlignment = Enum.TextXAlignment.Right}, f), "TextColor3", "text")
	local bar = inst("Frame", {Position = UDim2.new(0, 16, 0, 38), Size = UDim2.new(1, -32, 0, 6), BackgroundColor3 = WHITE, BackgroundTransparency = 0.86, BorderSizePixel = 0}, f)
	corner(bar, "pill")
	local fill = inst("Frame", {Size = UDim2.fromScale(0, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0}, bar)
	corner(fill, "pill") accentGrad(fill, 0)
	local function set(v, newText)
		local r = math.clamp((tonumber(v) or 0) / max, 0, 1)
		tween(fill, 0.35, {Size = UDim2.fromScale(r, 1)})
		pct.Text = math.floor(r * 100 + 0.5) .. "%"
		if newText then l.Text = newText end
	end
	set(value or 0)
	return set
end

-- paragraph: a card with a bold title and wrapped text (rich text works)
-- local set = T:paragraph("Title", "Body")   then   set("New title", "New body")
function UI.el:paragraph(title, body)
	self.n += 1
	local f = card(inst("Frame", {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BorderSizePixel = 0, LayoutOrder = self.n}, host(self)))
	inst("UIPadding", {PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 12), PaddingLeft = UDim.new(0, 18), PaddingRight = UDim.new(0, 16)}, f)
	-- small accent bar on the left, like the window title (outside the text column, so the list layout doesn't move it)
	local acc = inst("Frame", {BackgroundColor3 = WHITE, BorderSizePixel = 0, Position = UDim2.new(0, -10, 0, 2), Size = UDim2.new(0, 3, 1, -4)}, f)
	corner(acc, "pill") accentGrad(acc, 90)
	local col = inst("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y}, f)
	inst("UIListLayout", {Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder}, col)
	local tl = th(inst("TextLabel", {Text = title, FontFace = face(BOLD), TextSize = 13, BackgroundTransparency = 1, RichText = true, LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left}, col), "TextColor3", "text")
	local bl = th(inst("TextLabel", {Text = body or "", FontFace = face(), TextSize = 12, BackgroundTransparency = 1, RichText = true, LayoutOrder = 2, LineHeight = 1.15,
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left}, col), "TextColor3", "muted")
	return function(t, b) if t then tl.Text = t end if b then bl.Text = b end end
end

-- ===== 5 NEW ELEMENTS =====
-- checkbox: a glass square with a tick   T:checkbox("Auto save", "AutoSave", function(v) end, "desc")
function UI.el:checkbox(text, key, cb, d, store)
	store = store or S
	local f = row(self, d and 58) tightRow(f, desc(f, lbl(f, text, 60), d, 60), 44)
	local box = inst("Frame", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.5, 0), Size = UDim2.fromOffset(22, 22), BorderSizePixel = 0, BackgroundColor3 = WHITE}, f)
	if d then box.AnchorPoint, box.Position = Vector2.new(1, 0), UDim2.new(1, -16, 0, 9) end
	corner(box, 7)
	local edge, shine, sheen = liquid(box)
	local g = accentGrad(box, 45)
	local tick = inst("Frame", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2, Active = false}, box)
	local ts = inst("UIScale", {Scale = 0}, tick)
	local function bar(w, x, y, rot)
		local b = inst("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, x, 0.5, y), Size = UDim2.fromOffset(w, 2), Rotation = rot, BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 2}, tick)
		corner(b, "pill")
	end
	bar(6, -3, 2, 45) bar(11, 2, 0, -45)
	local first = true
	local function paint()
		local on = store[key] and true or false
		sheen.Enabled, g.Enabled, edge.Enabled, shine.Visible = not on, on, not on, not on
		tween(box, first and 0 or 0.2, {BackgroundTransparency = on and 0 or math.clamp(TH.glass / 100 + 0.82, 0, 0.95)})
		tween(ts, first and 0 or 0.25, {Scale = on and 1 or 0}, Enum.EasingStyle.Back)
		first = false
	end
	inst("TextButton", {Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 0}, f).MouseButton1Click:Connect(function()
		store[key] = not store[key] paint() if cb then cb(store[key]) end
	end)
	paint()
	UI.refresh[#UI.refresh + 1] = function() paint() if cb then cb(store[key]) end end
	UI.repaint[#UI.repaint + 1] = paint
	return paint
end

-- status: a read-only pill with a coloured dot   local set = T:status("Connection", "Online", Color3.fromRGB(48,209,88))   then   set("Offline", Color3.fromRGB(255,59,48))
function UI.el:status(text, value, col)
	local f = row(self)
	lbl(f, text, 170)
	local pill = inst("Frame", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(80, 26), BorderSizePixel = 0, BackgroundColor3 = WHITE}, f)
	corner(pill, "pill") liquid(pill)
	local dot = inst("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0), Size = UDim2.fromOffset(8, 8), BorderSizePixel = 0, BackgroundColor3 = col or C.clay, ZIndex = 2}, pill)
	corner(dot, "pill")
	local t = th(inst("TextLabel", {FontFace = face(SEMI), TextSize = 12, BackgroundTransparency = 1, Position = UDim2.fromOffset(26, 0), Size = UDim2.new(1, -34, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 2}, pill), "TextColor3", "text")
	local function set(v, c)
		t.Text = tostring(v)
		if c then tween(dot, 0.25, {BackgroundColor3 = c}) end
		tween(pill, 0.2, {Size = UDim2.fromOffset(math.clamp(textW(t.Text) + 44, 64, 200), 26)})
	end
	set(value or "-", col)
	return set
end

-- buttonRow: 2-4 buttons side by side   T:buttonRow({{"Save", function() end}, {"Load", function() end}})
function UI.el:buttonRow(list)
	self.n += 1
	local f = inst("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 38), LayoutOrder = self.n}, host(self))
	inst("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder}, f)
	local n = #list
	local out = {}
	for i, it in ipairs(list) do
		local b = th(inst("TextButton", {Text = it[1], FontFace = face(SEMI), TextSize = 13, AutoButtonColor = false, BorderSizePixel = 0, LayoutOrder = i,
			Size = UDim2.new(1 / n, -8 * (n - 1) / n, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd}, f), "TextColor3", "text")
		corner(b, "pill") liquid(b, true) pressable(b)
		b.MouseEnter:Connect(function() tween(b, 0.18, {BackgroundTransparency = math.clamp(TH.glass / 100 + 0.62, 0, 0.95)}) end)
		b.MouseLeave:Connect(function() tween(b, 0.25, {BackgroundTransparency = math.clamp(TH.glass / 100 + 0.74, 0, 0.95)}) end)
		b.MouseButton1Click:Connect(function() if it[2] then task.spawn(it[2]) end end)
		out[i] = b
	end
	return out
end

-- numberbox: a text box that only accepts numbers (clamped to min/max)   T:numberbox("Delay", "Delay", 0, 10, function(v) end)
function UI.el:numberbox(text, key, min, max, cb, d, store)
	store = store or S
	store[key] = tonumber(store[key]) or min or 0
	local f = row(self, d and 58) tightRow(f, desc(f, lbl(f, text, 120), d, 120), 44)
	local box = th(inst("TextBox", {FontFace = face(SEMI), TextSize = 12, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(90, 26),
		ClearTextOnFocus = false, BackgroundColor3 = WHITE, BorderSizePixel = 0, Text = ""}, f), "TextColor3", "text")
	if d then box.AnchorPoint, box.Position = Vector2.new(1, 0), UDim2.new(1, -14, 0, 8) end
	corner(box, "pill") liquid(box)
	local function paint() box.Text = tostring(store[key]) end
	box.FocusLost:Connect(function()
		local v = tonumber(box.Text)
		if v then
			if min then v = math.max(v, min) end
			if max then v = math.min(v, max) end
			if v ~= store[key] then store[key] = v if cb then cb(v) end end
		end
		paint()
	end)
	paint()
	UI.refresh[#UI.refresh + 1] = paint
	return paint
end

-- radio: a vertical list, one option selected   T:radio("Difficulty", "Diff", {"Easy", "Normal", "Hard"}, function(v) end)
function UI.el:radio(text, key, opts, cb, store)
	store = store or S
	if store[key] == nil then store[key] = opts[1] end
	local f = row(self, 38 + #opts * 30 + 6)
	lbl(f, text, 32).Size = UDim2.new(1, -32, 0, 38)
	local items = {}
	local function paint()
		for j, o in ipairs(opts) do
			local on = store[key] == o
			local it = items[j]
			it.txt.TextColor3 = on and C.text or C.muted
			tween(it.dot, 0.22, {Size = on and UDim2.fromOffset(8, 8) or UDim2.fromOffset(0, 0)}, Enum.EasingStyle.Back)
			tween(it.ring, 0.2, {Color = on and C.clay or WHITE, Transparency = on and 0 or 0.6})
		end
	end
	for j, o in ipairs(opts) do
		local b = inst("TextButton", {Text = "", AutoButtonColor = false, BackgroundColor3 = WHITE, BackgroundTransparency = 1, BorderSizePixel = 0,
			Position = UDim2.fromOffset(10, 38 + (j - 1) * 30), Size = UDim2.new(1, -20, 0, 28)}, f)
		corner(b, "pill")
		local circle = inst("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 8, 0.5, 0), Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1, BorderSizePixel = 0}, b)
		corner(circle, "pill")
		local ring = inst("UIStroke", {Color = WHITE, Thickness = 1.5, Transparency = 0.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, circle)
		local dot = inst("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(0, 0), BackgroundColor3 = WHITE, BorderSizePixel = 0}, circle)
		corner(dot, "pill") accentGrad(dot, 45)
		local t = inst("TextLabel", {Text = tostring(o), FontFace = face(MED), TextSize = 12, BackgroundTransparency = 1, Position = UDim2.fromOffset(36, 0),
			Size = UDim2.new(1, -36, 1, 0), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.muted}, b)
		items[j] = {txt = t, dot = dot, ring = ring}
		b.MouseEnter:Connect(function() tween(b, 0.15, {BackgroundTransparency = 0.9}) end)
		b.MouseLeave:Connect(function() tween(b, 0.2, {BackgroundTransparency = 1}) end)
		b.MouseButton1Click:Connect(function()
			if store[key] == o then return end
			store[key] = o paint() if cb then cb(o) end
		end)
	end
	paint()
	UI.refresh[#UI.refresh + 1] = paint
	UI.repaint[#UI.repaint + 1] = paint
	return paint
end
-- ===== end of new elements =====
do -- T:toggle("Fly", function(v) end)  ->  the text is used as the key
	for _, name in ipairs({"toggle", "checkbox"}) do
		local orig = UI.el[name]
		UI.el[name] = function(self, text, key, ...)
			if type(key) == "function" then return orig(self, text, text, key, ...) end
			return orig(self, text, key, ...)
		end
	end
end

-- colour picker: a pill with the colour + hex. It opens a panel with a saturation/brightness square, a rainbow hue bar,
-- quick colours and a hex box.   T:colorpicker("ESP colour", "EspColor", function(c3) end)   (S[key] keeps the hex, e.g. "FF3B30")
local QUICK = {"FF3B30", "FF9500", "FFD60A", "30D158", "00E0D0", "0A84FF", "BF5AF2",
	"FF6FAE", "FF8A80", "C6FF3D", "5CFFA8", "5CE1FF", "8FB0FF", "E58CFF",
	"7A0F1A", "7A3E0B", "6B5A00", "0E5A2A", "0B5560", "14307A", "3D1070"}
function UI.el:colorpicker(text, key, cb, d, store)
	store = store or S
	if not hex(store[key]) then store[key] = "FFFFFF" end
	local hsv = {h = 0, s = 0, v = 100} -- h 0-360, s 0-100, v 0-100
	local function cur() return hex(store[key]) or WHITE end
	local function readHSV()
		local h, s, v = cur():ToHSV()
		hsv.h, hsv.s, hsv.v = math.floor(h * 360 + 0.5) % 360, math.floor(s * 100 + 0.5), math.floor(v * 100 + 0.5)
	end
	readHSV()

	local f = row(self, 40)
	lbl(f, text, 170).Size = UDim2.new(1, -170, 0, 40) -- stays in the top 40px while the card grows

	-- header pill: current colour + hex, click to open / close
	local b = inst("TextButton", {Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 7), Size = UDim2.fromOffset(132, 26)}, f)
	corner(b, "pill") liquid(b) pressable(b)
	local dot = inst("Frame", {Position = UDim2.fromOffset(8, 5), Size = UDim2.fromOffset(16, 16), BorderSizePixel = 0, BackgroundColor3 = cur(), ZIndex = 2}, b)
	corner(dot, "pill") rim(dot, 0.5)
	local head = th(inst("TextLabel", {FontFace = face(MED), TextSize = 12, BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(30, 0), Size = UDim2.new(1, -50, 1, 0), ZIndex = 2}, b), "TextColor3", "text")
	local arrow, setArrow = chevron(b, "muted", "down")
	arrow.Position = UDim2.new(1, -15, 0.5, 0)

	local body = inst("Frame", {BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, 0, 0, 0), ClipsDescendants = true, Visible = false}, f)

	-- square: saturation left -> right, brightness bottom -> top
	local SQ = 120
	local sv = inst("Frame", {Position = UDim2.fromOffset(16, 8), Size = UDim2.fromOffset(SQ, SQ), BackgroundColor3 = Color3.fromHSV(0, 1, 1), BorderSizePixel = 0, Active = true}, body)
	corner(sv, 10) rim(sv, 0.7)
	local white = inst("Frame", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 2, Active = false}, sv)
	corner(white, 10)
	inst("UIGradient", {Transparency = NumberSequence.new(0, 1)}, white)
	local black = inst("Frame", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 3, Active = false}, sv)
	corner(black, 10)
	inst("UIGradient", {Rotation = 90, Transparency = NumberSequence.new(1, 0)}, black)
	local mk = inst("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(14, 14), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 5, Active = false}, sv)
	corner(mk, "pill")
	inst("UIStroke", {Color = WHITE, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, mk)
	local mkOut = inst("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 5, Active = false}, mk)
	corner(mkOut, "pill")
	inst("UIStroke", {Color = Color3.new(0, 0, 0), Thickness = 1, Transparency = 0.55, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, mkOut)

	-- hue bar: a smooth rainbow
	local hb = inst("Frame", {Position = UDim2.fromOffset(146, 8), Size = UDim2.fromOffset(14, SQ), BackgroundColor3 = WHITE, BorderSizePixel = 0, Active = true}, body)
	corner(hb, "pill")
	local kps = {}
	for i = 0, 6 do kps[#kps + 1] = ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(i == 6 and 0 or i / 6, 1, 1)) end
	inst("UIGradient", {Rotation = 90, Color = ColorSequence.new(kps)}, hb)
	local hk = inst("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(20, 8), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 3, Active = false}, hb)
	corner(hk, "pill")
	inst("UIStroke", {Color = Color3.new(0, 0, 0), Thickness = 1, Transparency = 0.55, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, hk)

	-- quick colours + hex box
	local sw = inst("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(176, 8), Size = UDim2.new(1, -192, 0, 90)}, body)
	inst("UIGridLayout", {CellSize = UDim2.fromOffset(26, 26), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder}, sw)
	local box = th(th(inst("TextBox", {Text = "", PlaceholderText = "#RRGGBB", FontFace = face(SEMI), TextSize = 12, Position = UDim2.fromOffset(176, 104),
		Size = UDim2.new(1, -192, 0, 26), ClearTextOnFocus = false, ClipsDescendants = true, BorderSizePixel = 0,
		TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center}, body), "TextColor3", "text"), "PlaceholderColor3", "muted")
	inst("UISizeConstraint", {MaxSize = Vector2.new(218, 26)}, box)
	corner(box, "pill")
	liquid(box)

	-- everything on screen follows hsv / the stored colour
	local function paintAll()
		local c = cur()
		dot.BackgroundColor3 = c
		head.Text = "#" .. c:ToHex():upper()
		box.Text = head.Text
		sv.BackgroundColor3 = Color3.fromHSV((hsv.h % 360) / 360, 1, 1)
		mk.Position = UDim2.fromScale(hsv.s / 100, 1 - hsv.v / 100)
		hk.Position = UDim2.fromScale(0.5, hsv.h / 360)
	end
	local function push(c)
		store[key] = c:ToHex():upper()
		if cb then cb(c) end
	end
	local function fromHSV() push(Color3.fromHSV((hsv.h % 360) / 360, hsv.s / 100, hsv.v / 100)) paintAll() end
	local function setColor(c) push(c) readHSV() paintAll() end
	for i, h in ipairs(QUICK) do
		local bt = inst("TextButton", {Text = "", AutoButtonColor = false, BackgroundColor3 = hex(h), BorderSizePixel = 0, LayoutOrder = i}, sw)
		corner(bt, "pill") rim(bt, 0.5) pressable(bt)
		bt.MouseButton1Click:Connect(function() setColor(hex(h)) end)
	end
	box.FocusLost:Connect(function()
		local c = hex((box.Text:gsub("#", "")))
		if c then setColor(c) else paintAll() end
	end)

	-- dragging (ratios only, so the menu's scale doesn't matter)
	local drag = nil
	local page = self.scroller or self.page -- the page scrolls on touch drags, so it is locked while a colour is being dragged
	local function pickSV(p)
		hsv.s = math.floor(math.clamp((p.X - sv.AbsolutePosition.X) / math.max(sv.AbsoluteSize.X, 1), 0, 1) * 100 + 0.5)
		hsv.v = math.floor((1 - math.clamp((p.Y - sv.AbsolutePosition.Y) / math.max(sv.AbsoluteSize.Y, 1), 0, 1)) * 100 + 0.5)
		fromHSV()
	end
	local function pickHue(p)
		hsv.h = math.floor(math.clamp((p.Y - hb.AbsolutePosition.Y) / math.max(hb.AbsoluteSize.Y, 1), 0, 1) * 360 + 0.5)
		fromHSV()
	end
	local function isPress(i) return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch end
	sv.InputBegan:Connect(function(i) if isPress(i) then drag = "sv" page.ScrollingEnabled = false pickSV(i.Position) end end)
	hb.InputBegan:Connect(function(i) if isPress(i) then drag = "hue" page.ScrollingEnabled = false pickHue(i.Position) end end)
	conn(UIS.InputChanged, function(i)
		if i.UserInputType ~= Enum.UserInputType.MouseMovement and i.UserInputType ~= Enum.UserInputType.Touch then return end
		if drag == "sv" then pickSV(i.Position) elseif drag == "hue" then pickHue(i.Position) end
	end)
	conn(UIS.InputEnded, function(i) if isPress(i) then drag = nil page.ScrollingEnabled = true end end)

	-- open / close: one number drives the card height and the body, like the dropdown
	local TARGET, open = 138, false
	local hv = inst("NumberValue", {Value = 0}, f)
	hv.Changed:Connect(function()
		f.Size = UDim2.new(1, 0, 0, 40 + hv.Value)
		body.Size = UDim2.new(1, 0, 0, hv.Value)
	end)
	local function setOpen(on)
		if on == open then return end
		open = on
		setArrow(on and "up" or "down")
		drag = nil page.ScrollingEnabled = true
		if on then
			if UI.openChoice then UI.openChoice.close() end
			UI.openChoice = {close = function() setOpen(false) end, f = f}
			body.Visible = true
			tween(hv, 0.3, {Value = TARGET})
		else
			if UI.openChoice and UI.openChoice.f == f then UI.openChoice = nil end
			tween(hv, 0.22, {Value = 0}).Completed:Connect(function() if not open then body.Visible = false end end)
		end
	end
	b.MouseButton1Click:Connect(function() setOpen(not open) end)

	paintAll()
	local function refresh() readHSV() paintAll() end
	UI.refresh[#UI.refresh + 1] = refresh
	return refresh
end

local function listItem(sc, text, btnText, fn, order)
	local f = inst("Frame", {Size = UDim2.new(1, -6, 0, 32), BorderSizePixel = 0, LayoutOrder = order or 0, BackgroundColor3 = WHITE, BackgroundTransparency = 0.94}, sc)
	corner(f, 12)
	th(inst("TextLabel", {Text = text, FontFace = face(), TextSize = 12, BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -100, 1, 0), TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd}, f), "TextColor3", "text")
	if btnText then
		local b = th(inst("TextButton", {Text = btnText, FontFace = face(SEMI), TextSize = 12, BackgroundColor3 = WHITE, AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -5, 0.5, 0), Size = UDim2.fromOffset(80, 24), AutoButtonColor = true}, f), "TextColor3", "bg")
		corner(b, "pill") accentGrad(b, 0)
		b.MouseButton1Click:Connect(function() task.spawn(fn) end)
	end
	return f
end

-- ===== notifications (soft glass cards) =====
local Toasts = inst("Frame", {AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -14, 1, -14), Size = UDim2.fromOffset(250, 500), BackgroundTransparency = 1}, Gui)
local toastLay = inst("UIListLayout", {Padding = UDim.new(0, 8), HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Bottom, SortOrder = Enum.SortOrder.LayoutOrder}, Toasts)
-- corner of the screen the notifications stack in (Settings > Notifications > Position)
local function placeToasts()
	local p = TH.toastPos or "Bottom right"
	local left, top = p:find("left") ~= nil, p:find("Top") ~= nil
	Toasts.AnchorPoint = Vector2.new(left and 0 or 1, top and 0 or 1)
	Toasts.Position = UDim2.new(left and 0 or 1, left and 14 or -14, top and 0 or 1, top and 14 or -14)
	toastLay.HorizontalAlignment = left and Enum.HorizontalAlignment.Left or Enum.HorizontalAlignment.Right
	toastLay.VerticalAlignment = top and Enum.VerticalAlignment.Top or Enum.VerticalAlignment.Bottom
end
placeToasts()
local function toastDX() return (TH.toastPos or ""):find("left") and -40 or 40 end -- they slide in from their own screen edge
local toastN = 0
-- one small card per notification: slides in from the edge, same glass as the menu
local function toastCard(title, text, col)
	toastN += 1
	local holder = inst("Frame", {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = toastN}, Toasts)
	local f = inst("Frame", {Size = UDim2.new(1, 0, 0, 0), Position = UDim2.fromOffset(toastDX(), 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = WHITE, BackgroundTransparency = 1, BorderSizePixel = 0}, holder)
	corner(f, 10) local st = rim(f, 0.78)
	inst("UIGradient", {Rotation = 90, Color = ColorSequence.new(C.bg:Lerp(WHITE, 0.14), C.bg)}, f)
	inst("UIPadding", {PaddingTop = UDim.new(0, 9), PaddingBottom = UDim.new(0, 10), PaddingLeft = UDim.new(0, 28), PaddingRight = UDim.new(0, 12)}, f)
	-- the padding moves children too, so the dot sits at a negative x to land in the left margin, level with the title
	local dot = inst("Frame", {Size = UDim2.fromOffset(8, 8), Position = UDim2.fromOffset(-18, 4), BackgroundColor3 = col or C.clay, BorderSizePixel = 0}, f)
	corner(dot, "pill")
	inst("UIStroke", {Color = col or C.clay, Thickness = 2, Transparency = 0.65}, dot)
	local lbl = inst("TextLabel", {Text = "<b>" .. title .. "</b>\n<font color=\"#" .. C.muted:ToHex() .. "\">" .. text .. "</font>", RichText = true, FontFace = face(), TextSize = 12, LineHeight = 1.1,
		TextColor3 = C.text, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left}, f)
	tween(f, 0.4, {Position = UDim2.new(), BackgroundTransparency = math.clamp(TH.glass / 100, 0, 0.6)}, Enum.EasingStyle.Back)
	local closed = false
	local function close()
		if closed then return end closed = true
		tween(f, 0.3, {Position = UDim2.fromOffset(toastDX(), 0), BackgroundTransparency = 1}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		for _, x in ipairs(f:GetDescendants()) do
			if x:IsA("TextLabel") then tween(x, 0.25, {TextTransparency = 1}) elseif x:IsA("UIStroke") then tween(x, 0.25, {Transparency = 1}) elseif x:IsA("Frame") then tween(x, 0.25, {BackgroundTransparency = 1}) end
		end
		task.delay(0.35, function() if holder.Parent then holder:Destroy() end end)
	end
	return lbl, close, st
end
local function notify(title, text, col)
	if not S.Notify then return end
	local _, close = toastCard(title, text, col)
	task.delay(TH.notifTime or 4, close)
end
UI.notify = notify -- call it inside any element's callback, or don't
UI.onUnload = function(f) H.onUnload[#H.onUnload + 1] = f end -- runs when the menu is closed (stop your loops here)
UI.unload = function() if WS.closeAll then WS.closeAll() else H.Unload() end end
H.notify = notify

-- ===== trackers / panels the hub adds itself =====
-- anything a hub puts in the GUI (stat panels, timers, warnings) gets the same glass, outline, corners and font
do
local libOwn = {[Win] = true, [Shadow] = true, [Toasts] = true}
local function glassify(o)
	if libOwn[o] or not o:IsA("GuiObject") or o:GetAttribute("NoGlass") or o:GetAttribute("Glassed") then return end
	o:SetAttribute("Glassed", true)
	local function refont(d)
		if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then pcall(function() d.FontFace = Font.new(fam(), d.FontFace.Weight, d.FontFace.Style) end) end
	end
	refont(o)
	for _, d in ipairs(o:GetDescendants()) do refont(d) end
	o.DescendantAdded:Connect(function(d) task.defer(refont, d) end)
	if o.BackgroundTransparency >= 0.95 then return end
	o.BackgroundColor3 = WHITE
	glassy(o, 0.04)
	if o:IsA("Frame") then
		-- smoked glass, lighter at the top
		local g = inst("UIGradient", {Rotation = 90}, o)
		painter(function() g.Color = ColorSequence.new(C.bg:Lerp(WHITE, 0.16), C.bg) end)
	else
		-- text panels: a gradient would also tint the text, so these get the flat glass tone
		painter(function() o.BackgroundColor3 = C.bg:Lerp(WHITE, 0.1) end)
	end
	local c = o:FindFirstChildOfClass("UICorner")
	if c then c.CornerRadius = UDim.new(0, 14) else corner(o, 14) end
	for _, s in ipairs(o:GetChildren()) do if s:IsA("UIStroke") then s:Destroy() end end
	rim(o, 0.8)
end
conn(Gui.ChildAdded, function(c) task.defer(glassify, c) end)
task.defer(function() for _, c in ipairs(Gui:GetChildren()) do glassify(c) end end)
end

-- ===== theme =====
local function applyTheme()
	loadTheme()
	for _, t in ipairs(themed) do pcall(function() t[1][t[2]] = C[t[3]] end) end
	for _, g in ipairs(grads) do g.Color = ColorSequence.new(C.clay, C.accent2) end
	for _, gp in ipairs(glassParts) do gp[1].BackgroundTransparency = math.clamp(TH.glass / 100 + gp[2], 0, 0.95) end
	for _, f in ipairs(painters) do pcall(f) end
	paintTabs()
	for _, f in ipairs(UI.repaint) do pcall(f) end
	saveCfg()
end
H.applyTheme = applyTheme

-- ===== settings page (opened by the gear in the header; it is not listed in the sidebar) =====
task.defer(function()
	local ST = UI.tab("Settings", 999)
	ST.btn.Visible = false

	-- ---------- Appearance ----------
	local T = ST:subtab("Appearance")
	T:section("Preset")
	local names = {} for _, p in ipairs(PRESETS) do names[#names + 1] = p.name end
	local repaintPickers = {}
	local pPreset = T:choice("Theme", "preset", names, function()
		TH.primary, TH.secondary = nil, nil -- a new preset brings its own accents
		applyTheme()
		for _, f in ipairs(repaintPickers) do f() end
	end, "Shared by all my hubs: pick it once and every hub uses it.", TH)
	local pGlass = T:slider("Glass (transparency %)", "glass", 20, 45, 1, function() applyTheme() end, nil, TH)

	-- colour pickers: click to open a panel (same expanding style as the dropdown)
	-- inside: saturation/brightness square + rainbow hue bar (smooth, built from gradients like WindUI) + quick colours + hex box
	local function picker(label, key)
		T:section(label)
		local hsv = {h = 0, s = 0, v = 100} -- h 0-360, s 0-100, v 0-100
		local function cur() return key == "primary" and C.clay or C.accent2 end
		local function readHSV()
			local h, s, v = cur():ToHSV()
			hsv.h, hsv.s, hsv.v = math.floor(h * 360 + 0.5) % 360, math.floor(s * 100 + 0.5), math.floor(v * 100 + 0.5)
		end
		readHSV()

		local f = row(T, 40)
		lbl(f, "Colour", 170).Size = UDim2.new(1, -170, 0, 40) -- stays in the top 40px while the card grows

		-- header pill: shows the current colour + hex, click to open / close
		local b = inst("TextButton", {Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 7), Size = UDim2.fromOffset(132, 26)}, f)
		corner(b, "pill") liquid(b) pressable(b)
		local dot = inst("Frame", {Position = UDim2.fromOffset(8, 5), Size = UDim2.fromOffset(16, 16), BorderSizePixel = 0, BackgroundColor3 = cur(), ZIndex = 2}, b)
		corner(dot, "pill") rim(dot, 0.5)
		local head = th(inst("TextLabel", {FontFace = face(MED), TextSize = 12, BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
			Position = UDim2.fromOffset(30, 0), Size = UDim2.new(1, -50, 1, 0), ZIndex = 2}, b), "TextColor3", "text")
		local arrow, setArrow = chevron(b, "muted", "down")
		arrow.Position = UDim2.new(1, -15, 0.5, 0)

		-- body: grows under the header
		local body = inst("Frame", {BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, 0, 0, 0), ClipsDescendants = true, Visible = false}, f)

		-- square: saturation left -> right, brightness bottom -> top (a hue-coloured base, a white fade and a black fade on top)
		local SQ = 120
		local sv = inst("Frame", {Position = UDim2.fromOffset(16, 8), Size = UDim2.fromOffset(SQ, SQ), BackgroundColor3 = Color3.fromHSV(0, 1, 1), BorderSizePixel = 0, Active = true}, body)
		corner(sv, 10) rim(sv, 0.7)
		local white = inst("Frame", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 2, Active = false}, sv)
		corner(white, 10)
		inst("UIGradient", {Transparency = NumberSequence.new(0, 1)}, white)
		local black = inst("Frame", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 3, Active = false}, sv)
		corner(black, 10)
		inst("UIGradient", {Rotation = 90, Transparency = NumberSequence.new(1, 0)}, black)
		local mk = inst("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(14, 14), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 5, Active = false}, sv)
		corner(mk, "pill")
		inst("UIStroke", {Color = WHITE, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, mk)
		local mkOut = inst("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 5, Active = false}, mk)
		corner(mkOut, "pill")
		inst("UIStroke", {Color = Color3.new(0, 0, 0), Thickness = 1, Transparency = 0.55, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, mkOut)

		-- hue bar: a smooth rainbow
		local hb = inst("Frame", {Position = UDim2.fromOffset(146, 8), Size = UDim2.fromOffset(14, SQ), BackgroundColor3 = WHITE, BorderSizePixel = 0, Active = true}, body)
		corner(hb, "pill")
		local kps = {}
		for i = 0, 6 do kps[#kps + 1] = ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(i == 6 and 0 or i / 6, 1, 1)) end
		inst("UIGradient", {Rotation = 90, Color = ColorSequence.new(kps)}, hb)
		local hk = inst("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(20, 8), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 3, Active = false}, hb)
		corner(hk, "pill")
		inst("UIStroke", {Color = Color3.new(0, 0, 0), Thickness = 1, Transparency = 0.55, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, hk)

		-- quick colours
		local sw = inst("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(176, 8), Size = UDim2.new(1, -192, 0, 90)}, body)
		inst("UIGridLayout", {CellSize = UDim2.fromOffset(26, 26), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder}, sw)
		local QUICK = {
	-- فاقعة
	"FF3B30", "FF9500", "FFD60A", "30D158", "00E0D0", "0A84FF", "BF5AF2",
	-- فاتحة وساطعة
	"FF6FAE", "FF8A80", "C6FF3D", "5CFFA8", "5CE1FF", "8FB0FF", "E58CFF",
	-- غامقة
	"7A0F1A", "7A3E0B", "6B5A00", "0E5A2A", "0B5560", "14307A", "3D1070",
}

		-- hex box: liquid glass pill (same style as the header pill and the menu buttons)
		-- as wide as the quick-colour grid (7 x 26 + 6 x 6 = 218) so it lines up under the circles
		local box = th(th(inst("TextBox", {Text = "", PlaceholderText = "#RRGGBB", FontFace = face(SEMI), TextSize = 12, Position = UDim2.fromOffset(176, 104),
			Size = UDim2.new(1, -192, 0, 26), ClearTextOnFocus = false, ClipsDescendants = true, BorderSizePixel = 0,
			TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center}, body), "TextColor3", "text"), "PlaceholderColor3", "muted")
		inst("UISizeConstraint", {MaxSize = Vector2.new(218, 26)}, box)
		corner(box, "pill")
		local boxEdge = liquid(box)
		local boxEdgeGrad = boxEdge:FindFirstChildOfClass("UIGradient")
		local BOX_IDLE, BOX_HOVER = 0.82, 0.7
		local boxFocused = false
		box.MouseEnter:Connect(function() if not boxFocused then tween(box, 0.18, {BackgroundTransparency = math.clamp(TH.glass / 100 + BOX_HOVER, 0, 0.95)}) end end)
		box.MouseLeave:Connect(function() if not boxFocused then tween(box, 0.25, {BackgroundTransparency = math.clamp(TH.glass / 100 + BOX_IDLE, 0, 0.95)}) end end)
		-- while typing: the edge lights up in the theme accent
		box.Focused:Connect(function()
			boxFocused = true
			if boxEdgeGrad then boxEdgeGrad.Enabled = false end
			tween(boxEdge, 0.18, {Color = C.clay, Thickness = 1.5})
			tween(box, 0.18, {BackgroundTransparency = math.clamp(TH.glass / 100 + 0.62, 0, 0.95)})
		end)
		box.FocusLost:Connect(function()
			boxFocused = false
			tween(boxEdge, 0.22, {Color = WHITE, Thickness = 1}).Completed:Connect(function() if not boxFocused and boxEdgeGrad then boxEdgeGrad.Enabled = true end end)
			tween(box, 0.25, {BackgroundTransparency = math.clamp(TH.glass / 100 + BOX_IDLE, 0, 0.95)})
		end)

		-- everything on screen follows hsv
		local function paintAll()
			local c = cur()
			dot.BackgroundColor3 = c
			head.Text = "#" .. c:ToHex():upper()
			box.Text = head.Text
			sv.BackgroundColor3 = Color3.fromHSV((hsv.h % 360) / 360, 1, 1)
			mk.Position = UDim2.fromScale(hsv.s / 100, 1 - hsv.v / 100)
			hk.Position = UDim2.fromScale(0.5, hsv.h / 360)
		end
		local function push(c)
			TH[key] = c:ToHex()
			applyTheme()
		end
		local function fromHSV() push(Color3.fromHSV((hsv.h % 360) / 360, hsv.s / 100, hsv.v / 100)) paintAll() end
		local function setColor(c) push(c) readHSV() paintAll() end

		for i, h in ipairs(QUICK) do
			local bt = inst("TextButton", {Text = "", AutoButtonColor = false, BackgroundColor3 = hex(h), BorderSizePixel = 0, LayoutOrder = i}, sw)
			corner(bt, "pill") rim(bt, 0.5) pressable(bt)
			bt.MouseButton1Click:Connect(function() setColor(hex(h)) end)
		end
		box.FocusLost:Connect(function()
			local c = hex((box.Text:gsub("#", "")))
			if c then setColor(c) else paintAll() end
		end)

		-- dragging (ratios only, so the menu's scale doesn't matter)
		local drag = nil
		local page = T.scroller or T.page -- the page scrolls on touch drags, so it is locked while a colour is being dragged
		local function pickSV(p)
			hsv.s = math.floor(math.clamp((p.X - sv.AbsolutePosition.X) / math.max(sv.AbsoluteSize.X, 1), 0, 1) * 100 + 0.5)
			hsv.v = math.floor((1 - math.clamp((p.Y - sv.AbsolutePosition.Y) / math.max(sv.AbsoluteSize.Y, 1), 0, 1)) * 100 + 0.5)
			fromHSV()
		end
		local function pickHue(p)
			hsv.h = math.floor(math.clamp((p.Y - hb.AbsolutePosition.Y) / math.max(hb.AbsoluteSize.Y, 1), 0, 1) * 360 + 0.5)
			fromHSV()
		end
		local function isPress(i) return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch end
		sv.InputBegan:Connect(function(i) if isPress(i) then drag = "sv" page.ScrollingEnabled = false pickSV(i.Position) end end)
		hb.InputBegan:Connect(function(i) if isPress(i) then drag = "hue" page.ScrollingEnabled = false pickHue(i.Position) end end)
		conn(UIS.InputChanged, function(i)
			if i.UserInputType ~= Enum.UserInputType.MouseMovement and i.UserInputType ~= Enum.UserInputType.Touch then return end
			if drag == "sv" then pickSV(i.Position) elseif drag == "hue" then pickHue(i.Position) end
		end)
		conn(UIS.InputEnded, function(i) if isPress(i) then drag = nil page.ScrollingEnabled = true end end)

		-- open / close: one number drives the card height and the body, like the dropdown
		local TARGET, open = 138, false
		local hv = inst("NumberValue", {Value = 0}, f)
		hv.Changed:Connect(function()
			f.Size = UDim2.new(1, 0, 0, 40 + hv.Value)
			body.Size = UDim2.new(1, 0, 0, hv.Value)
		end)
		local function setOpen(on)
			if on == open then return end
			open = on
			setArrow(on and "up" or "down")
			drag = nil page.ScrollingEnabled = true
			if on then
				if UI.openChoice then UI.openChoice.close() end
				UI.openChoice = {close = function() setOpen(false) end, f = f}
				body.Visible = true
				tween(hv, 0.3, {Value = TARGET})
			else
				if UI.openChoice and UI.openChoice.f == f then UI.openChoice = nil end
				tween(hv, 0.22, {Value = 0}).Completed:Connect(function() if not open then body.Visible = false end end)
			end
		end
		b.MouseButton1Click:Connect(function() setOpen(not open) end)

		paintAll()
		repaintPickers[#repaintPickers + 1] = function() readHSV() paintAll() end
	end

	picker("Primary colour", "primary")
	picker("Secondary colour", "secondary")
	T:button("Reset to preset colours", function() TH.primary, TH.secondary = nil, nil applyTheme() for _, f in ipairs(repaintPickers) do f() end end)

	-- the helpers below re-apply every setting (used by "Reset all settings")
	local paints = {pPreset, pGlass}
	local function keep(p) paints[#paints + 1] = p return p end
	local function applyFont()
		for _, d in ipairs(Gui:GetDescendants()) do
			if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then pcall(function() d.FontFace = Font.new(fam(), d.FontFace.Weight, d.FontFace.Style) end) end
		end
	end
	local function paintKey()
		hintLbl.Text = UIS.KeyboardEnabled and ("Drag to move  -  " .. TH.key .. " to hide") or "Drag to move"
	end

	T:section("Font")
	keep(T:choice("Font", "font", FONT_NAMES, function() applyFont() saveCfg() end, "Changes the font of the whole menu.", TH))

	-- ---------- Window ----------
	local W = ST:subtab("Window")
	W:section("Size")
	keep(W:slider("Menu scale (%)", "scale", 70, 130, 5, function() refit() saveCfg() end, "Makes the whole menu bigger or smaller.", TH))
	W:button("Center the menu", function() refit(true) end)
	W:button("Reset size and position", function()
		WS.user, WS.mode = false, "normal"
		refit(true)
		if WS.min then WS.setMin(false) end
	end)
	W:section("Behaviour")
	keep(W:toggle("Animations", "anim", function() saveCfg() end, "Off: everything changes instantly.", TH))
	keep(W:toggle("Drop shadow", "shadow", function() if H.syncShadow then H.syncShadow() end saveCfg() end, nil, TH))
	keep(W:toggle("Ask before closing", "confirm", function() saveCfg() end, "Asks before X unloads the library.", TH))
	keep(W:toggle("Floating button", "float", function(v) if WS.floatBtn then WS.floatBtn.Visible = v end saveCfg() end,
		"A small round button that shows / hides the menu. Drag it anywhere (handy on phones).", TH))
	W:section("Menu key")
	local kb
	local function kbText() return "Menu key:  " .. TH.key .. "    (click to change)" end
	kb = W:button(kbText(), function()
		if WS.binding then return end
		WS.binding = true
		kb.Text = "Press any key...    (Esc = cancel)"
		local c
		c = conn(UIS.InputBegan, function(i)
			if i.UserInputType ~= Enum.UserInputType.Keyboard then return end
			c:Disconnect()
			if i.KeyCode ~= Enum.KeyCode.Escape then TH.key = i.KeyCode.Name saveCfg() end
			kb.Text = kbText()
			paintKey()
			task.defer(function() WS.binding = false end) -- the same key press must not also hide the menu
		end)
	end)
	keep(function() kb.Text = kbText() end)

	-- ---------- Notifications ----------
	local N = ST:subtab("Notifications")
	N:section("Notifications")
	keep(N:toggle("Show notifications", "Notify", nil, nil, S))
	keep(N:slider("Duration (seconds)", "notifTime", 2, 10, 1, function() saveCfg() end, nil, TH))
	keep(N:choice("Position", "toastPos", {"Bottom right", "Top right", "Bottom left", "Top left"}, function() placeToasts() saveCfg() end, nil, TH))
	N:button("Send a test notification", function() notify("Test", "This is how notifications look.", C.clay) end)

	-- ---------- Advanced ----------
	local A = ST:subtab("Advanced")
	A:section("Settings file")
	A:label("Every setting here is saved to <b>" .. THEME_FILE .. "</b> and shared by all hubs that use this library.")
	A:button("Reset all settings", function()
		for k in pairs(TH) do TH[k] = nil end
		for k, v in pairs(DEFAULTS) do TH[k] = v end
		TH.float = not UIS.KeyboardEnabled
		WS.user = false
		applyTheme() applyFont() refit(true) placeToasts() paintKey()
		if H.syncShadow then H.syncShadow() end
		if WS.floatBtn then WS.floatBtn.Visible = TH.float end
		if WS.placeFloat then WS.placeFloat() end
		for _, f in ipairs(repaintPickers) do pcall(f) end
		for _, f in ipairs(paints) do pcall(f) end
		notify("Settings", "Everything is back to default.", C.clay)
	end, "Theme, colours, size, key and notifications go back to default.")
	A:section("Menu")
	A:button("Unload the menu", function() WS.closeAll() end, "Removes the menu completely (run the script again to get it back).")
	if KEY then
		A:section("License")
		local function fmtLeft(s)
			if not s then return "Lifetime" end
			local d, h, m = math.floor(s / 86400), math.floor(s % 86400 / 3600), math.floor(s % 3600 / 60)
			if d > 0 then return d .. "d " .. h .. "h" elseif h > 0 then return h .. "h " .. m .. "m" end
			return math.max(m, 1) .. "m"
		end
		local setLic = A:status("Key", "...", Color3.fromRGB(48, 209, 88))
		local function lic()
			local left = KEY.left and (KEY.left - (os.time() - KEY.t0)) or nil
			if left and left <= 0 then
				notify("License", "Your key has expired.", C.clay)
				task.wait(2)
				WS.closeAll()
				return
			end
			setLic(fmtLeft(left), left and left < 3600 and Color3.fromRGB(255, 159, 10) or Color3.fromRGB(48, 209, 88))
		end
		task.spawn(function() while H.alive do lic() task.wait(30) end end)
		A:label("Key: <b>" .. KEY.key:sub(1, 4) .. "-****-****-" .. KEY.key:sub(-4) .. "</b>   HWID: <b>" .. (#KEY.hwid > 14 and (KEY.hwid:sub(1, 8) .. "..." .. KEY.hwid:sub(-4)) or KEY.hwid) .. "</b>")
		A:buttonRow({
			{"Copy HWID", function() local f = setclipboard or toclipboard if f then f(KEY.hwid) notify("License", "HWID copied.", C.clay) end end},
			{"Forget saved key", function()
				pcall(function() if delfile then delfile(KEY.saveFile) else writefile(KEY.saveFile, "") end end)
				notify("License", "Saved key removed.", C.clay)
			end},
		})
	end

	-- ---------- the gear button ----------
	-- opens the settings page; pressed again it goes back to the tab you were on
	local prev
	function WS.openSettings()
		WS.setShown(true)
		if WS.min then WS.setMin(false) end
		if ST.page.Visible then
			local back = (prev and prev ~= ST) and prev or tabs[1]
			if back and back ~= ST then back.select() end
		else
			for _, o in ipairs(tabs) do if o.page.Visible then prev = o end end
			ST.select()
		end
	end
	function WS.paintGear()
		local on = ST.page.Visible
		local col = on and C.clay or C.text
		for _, f in ipairs(WS.gear.icon:GetChildren()) do if f:IsA("Frame") then f.BackgroundColor3 = col end end
		WS.gear.ring.Color = col
		tween(WS.gear.icon, 0.45, {Rotation = on and 90 or 0}, Enum.EasingStyle.Back)
	end
	paintTabs()
end)
-- end of UI library

-- ===== public api (what your script gets back from ggh:Load) =====
local api = {S = S, C = C, UI = UI, Key = KEY}
local function args(self, ...) if self == api then return ... end return self, ... end -- works as ui:tab() and ui.tab()
function api.tab(...) local name, order = args(...) return UI.tab(name, order) end
function api.notify(...) local title, text, col = args(...) UI.notify(title, text, col or C.clay) end
function api.show(...) WS.setShown(true) end
function api.hide(...) WS.setShown(false) end
function api.toggle(...) WS.setShown() end
function api.unload(...) UI.unload() end
function api.onUnload(...) local f = args(...) UI.onUnload(f) end
return api
end

-- ggh:Load({Name = "My Hub", KeySystem = true/false})   ->  ui   (KeySystem in the table overrides Enabled)
function ggh.Load(a, b)
	local opts = (a == ggh) and b or a
	if type(opts) ~= "table" then opts = {} end
	local KS = ggh.KeySystem
	local on = KS.Enabled
	if opts.KeySystem ~= nil then on = opts.KeySystem and true or false end
	local KEY
	if on then
		local cfg = setmetatable({Name = opts.Name or "ggh"}, {__index = KS})
		local done, info = false, nil
		runKeySystem(cfg, function(i) info, done = i, true end)
		while not done do task.wait() end
		if not info then return nil end
		KEY = info
	end
	return buildLib(KEY, opts)
end

return ggh
