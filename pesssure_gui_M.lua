-- PAWSSURE GUI for Matcha. The menu moved out and got her own place. Still visits every day.
--
-- How to use her in any script:
--
--   loadstring(readfile("pawssure_gui.lua"))()      -- Matcha throws away what a file returns, so she waits in _G
--   local settings = { font = "System", textSize = 13, fly = false, speed = 5, keyMenu = 0x4D, keyUp = 0x26,
--       keyDown = 0x28, keyLeft = 0x25, keyRight = 0x27, keySelect = 0x0D }
--   local gui = _G.PawssureGui.new({ settings = settings, title = "My script" })
--   gui.addTab("Main", function()
--       gui.toggleRow(gui.rowY(1), "Fly", "fly")               -- flips settings.fly
--       gui.stepperRow(gui.rowY(2), "Speed", "speed", 1, 1, 50, "%.0f")
--       gui.footButton(gui.CARD_X, 90, "Hello", function() print("hi cutie") end)
--   end)
--   while true do gui.update() task.wait(0.01) end           -- gui.remove() when you're done with her
--
-- She only redraws when something changed. Changed a setting yourself? Say gui.dirty = true.

local Gui = { VERSION = 1 }

-- ~ sizes (she's exactly this tall, stop asking) ~

local MENU_W, MENU_H = 600, 394
local TITLE_H = 26                      -- strip you can drag the menu by, like a scruff
local PANEL_X, PANEL_W = 8, 584         -- black panels inside the frame, goth gf arc
local TABS_Y, TABS_H = 26, 32
local BODY_Y, BODY_H = 63, 323
local CARD_X, CARD_W = 14, 572
local CARD_H, CARD_STEP = 26, 31        -- personal space between the rows. She has boundaries now.
local FOOT_Y = 358                      -- the buttons at the very bottom (yes, bottoms)
local REPEAT_DELAY, REPEAT_RATE = 0.35, 0.07 -- holding an arrow key

-- ~ colours ~

function Gui.rgb(r, g, b)
    return { r = r, g = g, b = b, value = Color3.fromRGB(r, g, b) }
end
local rgb = Gui.rgb

function Gui.colors() -- good old blue
    return {
        frame  = Color3.fromRGB(44, 96, 144),
        line   = Color3.fromRGB(50, 105, 165),
        rivet  = Color3.fromRGB(8, 14, 22),
        panel  = Color3.fromRGB(6, 7, 9),
        card   = Color3.fromRGB(27, 28, 30),
        box    = Color3.fromRGB(0, 0, 0),
        bar    = Color3.fromRGB(54, 64, 88),
        split  = Color3.fromRGB(105, 118, 135),
        text   = Color3.fromRGB(182, 214, 255),
        dim    = Color3.fromRGB(105, 130, 165),
        offBox = Color3.fromRGB(26, 0, 0),
        onBox  = Color3.fromRGB(38, 102, 76),
        cover  = Color3.fromRGB(0, 0, 0),
        edge   = Color3.fromRGB(14, 34, 56),
        title  = Color3.fromRGB(182, 214, 255), -- text on the frame, and the block in the switches
    }
end

-- Makes a whole outfit out of two colours: first the frame, then the text ({ r, g, b } each).
-- shade = how dark the frame gets, so you can still read what's on it.
function Gui.sew(main, text, shade)
    local function mix(part, plus) -- a bit of the main colour on top of something dark
        return Color3.fromRGB(math.floor(plus + main[1] * part), math.floor(plus + main[2] * part), math.floor(plus + main[3] * part))
    end
    local function lighter(white, dark)
        local function one(v) return math.floor((v + (255 - v) * white) * (dark or 1)) end
        return Color3.fromRGB(one(text[1]), one(text[2]), one(text[3]))
    end
    return {
        frame = mix(shade, 0), line = mix(0.72, 0), rivet = mix(0.06, 2), panel = mix(0.015, 5), card = mix(0.05, 23),
        box = Color3.fromRGB(0, 0, 0), bar = mix(0.32, 6), split = mix(0.5, 10), text = lighter(0.18), dim = lighter(0.18, 0.68),
        offBox = mix(0.1, 0), onBox = mix(0.74, 0), cover = Color3.fromRGB(0, 0, 0), edge = mix(0.2, 0), title = lighter(0.72),
    }
end

local PRESETS = {
    rgb(255, 50, 50),   rgb(255, 100, 0),  rgb(255, 170, 40),  rgb(255, 230, 60),
    rgb(150, 255, 60),  rgb(60, 220, 100), rgb(40, 230, 200),  rgb(80, 200, 255),
    rgb(60, 110, 255),  rgb(120, 80, 255), rgb(190, 110, 255), rgb(255, 80, 230),
    rgb(255, 120, 190), rgb(255, 255, 255), rgb(160, 160, 160), rgb(120, 75, 40),
}

local SLIDERS = {
    { key = "r", name = "Red",   color = Color3.fromRGB(170, 60, 70) },
    { key = "g", name = "Green", color = Color3.fromRGB(60, 150, 90) },
    { key = "b", name = "Blue",  color = Color3.fromRGB(65, 110, 200) },
}

-- ~ fonts (it's called an aesthetic) ~

-- Matcha's built-in fonts; any your version doesn't have get left out, sorry bestie
local FONTS = {}
for _, name in ipairs({ "UI", "System", "SystemBold", "ProximaSoftBold", "Monospace", "Minecraft", "Pixel", "Fortnite" }) do
    local ok, font = pcall(function() return Drawing.Fonts[name] end)
    if ok and font ~= nil then
        FONTS[#FONTS + 1] = { name = name, font = font }
    end
end

-- ~ the menu herself ~

-- options: settings (needed: font, textSize, keyMenu, keyUp, keyDown, keyLeft, keyRight, keySelect), title (text or function)
-- and if you like: binds (list of { setting = ... }, so two keys swap), pools (put her drawings in your own list), offsetX, offsetY (mouse)
-- Later you can also give her: gui.save() after every change, gui.cover(key) -> text for options that are locked,
-- gui.corner() -> text on the right of the title, gui.extra() to draw on top, gui.onKeys() for your own hotkeys.
function Gui.new(options)
    local settings, C = options.settings, Gui.colors()
    local gui = {
        open = true, x = 80, y = 120, page = 1, buttons = {}, tabs = {}, dirty = true,
        colors = C, settings = settings, title = options.title, pools = options.pools or {}, binds = options.binds or {},
        W = MENU_W, H = MENU_H, BODY_Y = BODY_Y, BODY_H = BODY_H, CARD_X = CARD_X, CARD_W = CARD_W,
        CARD_H = CARD_H, CARD_STEP = CARD_STEP, FOOT_Y = FOOT_Y,
    }

    -- ~ drawing pools (no swimming, the fur takes hours to dry) ~

    function gui.newPool(kind, setup)
        local pool = { kind = kind, setup = setup, used = 0, items = {} }
        gui.pools[#gui.pools + 1] = pool
        return pool
    end

    -- Set pool.used = 0 first, take() what you need, then hideUnused(). Forget the first one and they multiply.
    function gui.take(pool)
        pool.used = pool.used + 1
        local d = pool.items[pool.used]
        if not d then
            d = Drawing.new(pool.kind)
            d.Visible = false
            pcall(pool.setup, d)
            pool.items[pool.used] = d
        end
        return d
    end
    local take = gui.take

    function gui.hideUnused(pool)
        -- Anyone past last time's count is already hiding under the blanket
        for i = pool.used + 1, math.min(pool.last or 0, #pool.items) do
            pool.items[i].Visible = false
        end
        pool.last = pool.used
    end

    local rects = gui.newPool("Square", function(d) d.Filled = true end)
    local texts = gui.newPool("Text", function(d)
        d.Center = false
        d.Outline = false
        d.ZIndex = 1000
    end)

    function gui.currentFont()
        for i, entry in ipairs(FONTS) do
            if entry.name == settings.font then return i, entry end
        end
        return 1, FONTS[1]
    end

    function gui.changeFont(step)
        if #FONTS == 0 then return end
        local i = gui.currentFont()
        settings.font = FONTS[(i - 1 + step) % #FONTS + 1].name
    end

    local fontOf = {} -- text drawing -> name of the font it's already wearing
    function gui.applyFont(d)
        if fontOf[d] == settings.font then return end
        fontOf[d] = settings.font
        local _, entry = gui.currentFont()
        if entry then pcall(function() d.Font = entry.font end) end
    end

    local sizeOf = {} -- same trick for the size
    function gui.sizeText(d, size)
        if sizeOf[d] == size then return end
        sizeOf[d] = size
        pcall(function() d.Size = size end)
    end

    -- New clothes: any colours from gui.colors, or a whole outfit from Gui.sew
    function gui.dressUp(outfit)
        for part, color in pairs(outfit) do C[part] = color end
        gui.dirty = true
    end

    -- ~ little pieces ~

    -- Shapes are always drawn back to front, layering is everything in fashion
    -- round = how soft the corners are, alpha = 1 is solid and 0 is see-through. Curves are always welcome here.
    function gui.rect(x, y, w, h, color, z, round, alpha)
        local d = take(rects)
        d.Position = Vector2.new(gui.x + x, gui.y + y)
        d.Size = Vector2.new(w, h)
        d.Color = color
        d.Transparency = alpha or 1
        pcall(function()
            d.Rounding = math.min(round or 0, w / 2, h / 2)
            d.ZIndex = 900 + z
        end)
        d.Visible = true
    end
    local rect = gui.rect

    function gui.bordered(x, y, w, h, color, z, round)
        round = round or (h >= 24 and 5 or 4)
        rect(x, y, w, h, C.line, z, round)
        rect(x + 1, y + 1, w - 2, h - 2, color, z + 1, round - 1)
    end
    local bordered = gui.bordered

    -- room = how wide the text may get. Bigger sizes shrink until they fit, nobody gets to spill out of her corset.
    -- (Matcha calls it Size. We called her FontSize for months and she just ignored us. Deadnaming, basically.)
    function gui.label(x, y, str, color, centered, z, room)
        str = tostring(str)
        local size = settings.textSize
        if size > 13 then
            room = room or (centered and 2 * math.min(x, MENU_W - x) - 12 or MENU_W - 14 - x)
            size = math.max(13, math.min(size, math.floor(room / math.max(1, #str) / 0.54)))
        end
        local d = take(texts)
        d.Text = str
        d.Center = centered == true
        gui.applyFont(d)
        gui.sizeText(d, size)
        -- Positions are laid out for size 13 text, so other sizes get kept on the same middle line.
        -- Matcha centres centred text vertically too. Took me ages to notice. I'm just a girl.
        if centered then y = y + 6 else y = y + math.floor((13 - size) / 2) end
        d.Position = Vector2.new(gui.x + x, gui.y + y)
        d.Color = color or C.text
        pcall(function() d.ZIndex = 900 + (z or 100) end)
        d.Visible = true
        return d
    end
    local label = gui.label

    -- held = keep calling the action while the mouse is dragged (sliders). You can also set area.adjust(direction)
    -- for the left/right keys, area.right() for right click, and area.top to win from dragging the title bar.
    function gui.clickArea(x, y, w, h, action, held)
        local b = { x = x, y = y, w = w, h = h, action = action, held = held }
        gui.buttons[#gui.buttons + 1] = b
        return b
    end
    local clickArea = gui.clickArea

    function gui.button(x, y, w, str, action)
        bordered(x, y, w, 18, C.box, 4)
        label(x + w / 2, y + 3, str, C.text, true, nil, w - 6)
        clickArea(x, y, w, 18, action)
    end

    -- The taller buttons along the bottom of the menu
    function gui.footButton(x, w, str, action)
        bordered(x, FOOT_Y, w, 22, C.box, 4)
        label(x + w / 2, FOOT_Y + 5, str, C.text, true, nil, w - 8)
        clickArea(x, FOOT_Y, w, 22, action)
    end

    -- Sliding switch: block on the left = off, on the right = on. Yes, a switch. We contain multitudes.
    function gui.switch(x, y, on)
        bordered(x - 4, y, 44, 18, on and C.onBox or C.offBox, 4)
        rect(on and x + 19 or x - 2, y + 2, 19, 14, C.title, 6, 3)
    end

    function gui.swatch(x, y, color) -- color comes from Gui.rgb
        bordered(x, y, 34, 18, color.value, 4)
    end

    function gui.card(y)
        bordered(CARD_X, y, CARD_W, CARD_H, C.card, 3)
    end

    function gui.rowY(n) -- where row 1, 2, 3... goes (9 fit above the bottom buttons)
        return BODY_Y + 5 + (n - 1) * CARD_STEP
    end

    -- A bar you can drag, amount goes from 0 to 1. set(amount) for the mouse, adjust(direction) for the arrow keys.
    function gui.slider(x, y, w, amount, color, set, adjust)
        bordered(x, y + 7, w, 12, C.bar, 4)
        rect(x + 1, y + 8, math.max(1, (w - 2) * amount), 10, color or C.text, 6, 3)
        return function() -- call this when the rest of the row is drawn, so the order of the buttons stays yours
            local area = clickArea(x - 6, y, w + 12, CARD_H, function(mouseX) set((mouseX - x) / w) end, true)
            area.adjust = adjust
        end
    end

    -- Black panel with a dark rim, so it looks sunk into the frame. Depth! Like me after 2 AM.
    function gui.panel(y, h)
        rect(PANEL_X - 1, y - 1, PANEL_W + 2, h + 2, C.edge, 1, 7)
        rect(PANEL_X, y, PANEL_W, h, C.panel, 2, 6)
    end

    function gui.shorten(str, max)
        if #str > max then return string.sub(str, 1, max - 2) .. ".." end
        return str
    end

    -- ~ rows (each one is about a key in your settings) ~

    -- Locked options: the row keeps her own card, name and switch, and a dark see-through cover goes on top.
    -- first = how many buttons there were before this row. Hers get taken away again, so no means no.
    local function coverUp(x, y, w, key, first)
        local note = gui.cover and gui.cover(key)
        if not note then return end
        for i = #gui.buttons, first + 1, -1 do gui.buttons[i] = nil end
        rect(x + 1, y + 1, w - 2, CARD_H - 2, C.cover, 102, 4, 0.86)
        label(x + w / 2, y + 6, note, C.text, true, 103, w - 10)
    end

    -- A row with a switch, and a colour bar if you give her a colour (and what to do when it's clicked)
    function gui.toggleRow(y, str, key, color, pickColor)
        gui.card(y)
        label(CARD_X + 10, y + 6, str, nil, false, nil, CARD_W - 112)
        gui.switch(CARD_X + CARD_W - 46, y + 4, settings[key])
        if color then
            gui.swatch(CARD_X + CARD_W - 92, y + 4, color)
            clickArea(CARD_X + CARD_W - 96, y, 42, CARD_H, pickColor)
        end
        clickArea(CARD_X, y, CARD_W, CARD_H, function() settings[key] = not settings[key] end)
    end

    function gui.stepperRow(y, str, key, step, min, max, format)
        local first = #gui.buttons
        gui.card(y)
        label(CARD_X + 10, y + 6, str, nil, false, nil, CARD_W - 180)
        gui.button(CARD_X + CARD_W - 130, y + 4, 24, "-", function()
            settings[key] = math.max(min, settings[key] - step)
        end)
        bordered(CARD_X + CARD_W - 100, y + 4, 62, 18, C.box, 4)
        label(CARD_X + CARD_W - 69, y + 7, string.format(format, settings[key]), C.text, true, nil, 58)
        gui.button(CARD_X + CARD_W - 32, y + 4, 24, "+", function()
            settings[key] = math.min(max, settings[key] + step)
        end)
        coverUp(CARD_X, y, CARD_W, key, first)
    end

    -- Two little cards side by side, like the game's settings. They were roommates.
    function gui.togglePair(y, leftText, leftKey, rightText, rightKey)
        local gap = 6 -- leaving room for the holy spirit
        local w = (CARD_W - gap) / 2
        local function half(x, str, key)
            local first = #gui.buttons
            bordered(x, y, w, CARD_H, C.card, 3)
            label(x + 10, y + 6, str, nil, false, nil, w - 64)
            gui.switch(x + w - 46, y + 4, settings[key])
            clickArea(x, y, w, CARD_H, function() settings[key] = not settings[key] end)
            coverUp(x, y, w, key, first)
        end
        half(CARD_X, leftText, leftKey)
        half(CARD_X + w + gap, rightText, rightKey)
    end

    -- ~ colour picker ~

    -- gui.picking = { title, get, set, reset } opens her, with colours from Gui.rgb. Done or another tab closes her.
    local function drawPicker()
        local picking = gui.picking
        local color = picking.get()

        local y = BODY_Y + 5
        gui.card(y)
        label(CARD_X + 10, y + 6, gui.shorten(picking.title, 36))
        bordered(CARD_X + CARD_W - 130, y + 4, 122, 18, color.value, 4)
        y = y + CARD_STEP + 4

        for _, slider in ipairs(SLIDERS) do
            local amount = color[slider.key]
            gui.card(y)
            label(CARD_X + 10, y + 6, slider.name)
            local function setAmount(new)
                local c = picking.get()
                local parts = { r = c.r, g = c.g, b = c.b }
                parts[slider.key] = math.max(0, math.min(255, new))
                picking.set(rgb(parts.r, parts.g, parts.b))
            end
            local finish = gui.slider(CARD_X + 60, y, CARD_W - 128, amount / 255, slider.color,
                function(part) setAmount(math.floor(part * 255 + 0.5)) end,
                function(direction) setAmount(picking.get()[slider.key] + direction * 5) end)
            bordered(CARD_X + CARD_W - 52, y + 4, 44, 18, C.box, 4)
            label(CARD_X + CARD_W - 30, y + 7, tostring(amount), C.text, true)
            finish()
            y = y + CARD_STEP
        end

        y = y + 6
        for i, preset in ipairs(PRESETS) do
            local pw = (CARD_W - 7 * 5) / 8
            local px = CARD_X + ((i - 1) % 8) * (pw + 5)
            local py = y + math.floor((i - 1) / 8) * 39
            bordered(px, py, pw, 34, preset.value, 4)
            clickArea(px, py, pw, 34, function() picking.set(preset) end)
        end

        gui.footButton(CARD_X, 60, "Reset", picking.reset)
        gui.footButton(CARD_X + CARD_W - 60, 60, "Done", function() gui.picking = nil end)
    end

    -- ~ tabs and frame ~

    -- draw() puts the rows on the page. target = what gui.tab is while she's open (her title if you don't care)
    function gui.addTab(title, draw, target)
        local tab = { title = title, draw = draw, target = target or title }
        tab.weight = #title * 6 + 20 -- longer names get wider tabs, take up space queen
        gui.tabs[#gui.tabs + 1] = tab
        if gui.tab == nil then gui.tab = tab.target end
        return tab
    end

    -- For pages behind a tab: goes there, and puts the arrow keys on the first thing of that page
    function gui.goToPage(page)
        gui.page = page
        if gui.selected then gui.selected = #gui.tabs + 1 end
    end

    local function drawTabs()
        gui.panel(TABS_Y, TABS_H)
        local total = 0
        for _, tab in ipairs(gui.tabs) do total = total + tab.weight end
        local before -- was the tab to the left the selected one?
        local x = PANEL_X
        for i, tab in ipairs(gui.tabs) do
            local w = tab.weight / total * PANEL_W
            local selected = gui.tab == tab.target
            if selected then
                rect(x + 3, TABS_Y + 3, w - 6, TABS_H - 6, C.bar, 3, 4)
                rect(x + 12, TABS_Y + TABS_H - 6, w - 24, 2, C.text, 4, 1)
            end
            if i > 1 and not selected and not before then rect(x - 1, TABS_Y + 8, 2, TABS_H - 16, C.split, 3, 1) end
            before = selected
            label(x + w / 2, TABS_Y + 9, tab.title, selected and C.text or C.dim, true, nil, w - 6)
            clickArea(x, TABS_Y, w, TABS_H, function()
                gui.tab = tab.target
                gui.page = 1
                gui.picking = nil
            end)
            x = x + w
        end
    end

    local function drawFrame()
        rect(-4, -2, MENU_W + 8, MENU_H + 8, C.cover, -3, 13, 0.3) -- soft shadow, she's floating
        rect(-1, -1, MENU_W + 2, MENU_H + 2, C.edge, -2, 10)
        rect(0, 0, MENU_W, MENU_H, C.frame, 0, 9)
        for i = 0, 8 do
            local x = 10 + i * (MENU_W - 23) / 8
            rect(x, 2, 3, 3, C.rivet, 1, 1)
            rect(x, MENU_H - 5, 3, 3, C.rivet, 1, 1)
        end
        for i = 1, 6 do
            local y = i * MENU_H / 7
            rect(2, y, 3, 3, C.rivet, 1, 1)
            rect(MENU_W - 5, y, 3, 3, C.rivet, 1, 1)
        end
        local name = gui.title
        if type(name) == "function" then name = name() end
        local title = label(14, 7, name or "", C.title)
        gui.sizeText(title, settings.textSize + 3)
        title.Position = Vector2.new(title.Position.X, title.Position.Y - 2)
        if gui.corner then gui.corner() end
    end

    -- Outline around whatever the arrow keys have their paws on
    local function drawSelection()
        if not gui.selected then return end
        gui.selected = math.max(1, math.min(gui.selected, #gui.buttons))
        local b = gui.buttons[gui.selected]
        if not b then return end
        local white = Color3.fromRGB(255, 255, 255)
        rect(b.x + 1, b.y + 1, b.w - 2, b.h - 2, white, 8, 4, 0.1) -- a little glow
        rect(b.x + 4, b.y, b.w - 8, 2, white, 9)
        rect(b.x + 4, b.y + b.h - 2, b.w - 8, 2, white, 9)
        rect(b.x, b.y + 4, 2, b.h - 8, white, 9)
        rect(b.x + b.w - 2, b.y + 4, 2, b.h - 8, white, 9)
        for i = 0, 3 do -- and the four corners, so she's properly round
            local right, low = i % 2 == 1, i > 1
            rect(right and b.x + b.w - 4 or b.x + 1, low and b.y + b.h - 4 or b.y + 1, 3, 3, white, 9, 1)
        end
    end

    function gui.draw()
        rects.used, texts.used = 0, 0
        gui.buttons = {}

        if gui.open then
            drawFrame()
            drawTabs()
            gui.panel(BODY_Y, BODY_H)
            if gui.picking then
                drawPicker()
            else
                for _, tab in ipairs(gui.tabs) do
                    if tab.target == gui.tab then tab.draw(tab.target) end
                end
            end
            if gui.extra then gui.extra() end
            drawSelection()
        end

        gui.hideUnused(rects)
        gui.hideUnused(texts)
    end

    -- ~ input (paws on keyboard) ~

    local function saveSoon()
        if gui.save then gui.save() end
    end

    local function keyDown(code)
        return iskeypressed(code)
    end

    local function mouseDown()
        if ismouse1pressed then return ismouse1pressed() end
        return iskeypressed(0x01)
    end

    local function getMouse()
        gui.mouse = gui.mouse or game:GetService("Players").LocalPlayer:GetMouse()
        return gui.mouse.X + (options.offsetX or 0), gui.mouse.Y + (options.offsetY or 0)
    end

    -- Shows where the script thinks the mouse is. Prey drive engaged.
    local cursor = Drawing.new("Circle")
    cursor.Visible = false
    pcall(function()
        cursor.Radius = 3
        cursor.Filled = true
        cursor.Color = Color3.fromRGB(255, 255, 255)
        cursor.ZIndex = 1010
    end)

    local wasKey, wasMouse, wasRight = false, false, false
    local dragX, dragY
    local heldArea, heldX -- slider being dragged. A drag slider. Work.
    local nextPress = {} -- setting -> when holding it counts as another press
    local swallowed = {} -- keys that were just bound: ignored until let go

    function gui.keyActive(code)
        local down = keyDown(code)
        if swallowed[code] then
            if not down then swallowed[code] = nil end
            return false
        end
        return down and true or false
    end

    local function pressed(setting)
        if not gui.keyActive(settings[setting]) then
            nextPress[setting] = nil
            return false
        end
        local now = os.clock()
        if not nextPress[setting] then
            nextPress[setting] = now + REPEAT_DELAY
            return true
        end
        if setting ~= "keySelect" and now >= nextPress[setting] then
            nextPress[setting] = now + REPEAT_RATE
            return true
        end
        return false
    end

    -- gui.binding = "keyMenu" waits for a new key for that setting. Left and right click can't be bound, consent matters.
    local function updateBinding()
        local first = not gui.bindIgnore
        if first then gui.bindIgnore = {} end -- keys already held when binding started
        for code = 0x04, 0xFE do
            local sidedModifier = code >= 0xA0 and code <= 0xA5 -- same as Shift, Ctrl and Alt, just being specific about it
            if not sidedModifier then
                if not keyDown(code) then
                    gui.bindIgnore[code] = nil
                elseif first then
                    gui.bindIgnore[code] = true
                elseif not gui.bindIgnore[code] then
                    if code ~= 0x1B then -- Esc cancels, no questions asked
                        local old = settings[gui.binding]
                        for _, bind in ipairs(gui.binds) do -- already used? swap the two, like hoodies
                            if settings[bind.setting] == code then settings[bind.setting] = old end
                        end
                        settings[gui.binding] = code
                        saveSoon()
                    end
                    swallowed[code] = true
                    gui.binding = nil
                    gui.dirty = true
                    return
                end
            end
        end
    end

    -- Selects the closest button in the given direction
    local function moveSelection(dx, dy)
        local from = gui.buttons[gui.selected or 0]
        if not from then
            for i, tab in ipairs(gui.tabs) do -- first press: start on the current tab
                if tab.target == gui.tab then gui.selected = i end
            end
            return
        end
        local fx, fy = from.x + from.w / 2, from.y + from.h / 2
        local best, bestScore
        for i, b in ipairs(gui.buttons) do
            local ox, oy = b.x + b.w / 2 - fx, b.y + b.h / 2 - fy
            local ahead = ox * dx + oy * dy
            local sideways = math.abs(ox * dy) + math.abs(oy * dx)
            -- Buttons that line up at all count as straight ahead (the only straight thing in here)
            local reach = dy ~= 0 and (from.w + b.w) / 2 or (from.h + b.h) / 2
            local score = ahead + (sideways < reach and sideways * 0.05 or 1000 + sideways * 3)
            if ahead > 1 and (not best or score < bestScore) then
                best, bestScore = i, score
            end
        end
        if best then gui.selected = best end
    end

    -- Keyboard control, for when the game has the mouse on a leash
    local function updateKeyboard()
        if gui.binding then
            updateBinding()
            return
        end

        local dx, dy = 0, 0
        if pressed("keyLeft") then dx = -1
        elseif pressed("keyRight") then dx = 1
        elseif pressed("keyUp") then dy = -1
        elseif pressed("keyDown") then dy = 1 end

        local current = gui.buttons[gui.selected or 0]
        if dx ~= 0 and current and current.adjust then
            current.adjust(dx)
            gui.dirty = true
            saveSoon()
        elseif dx ~= 0 or dy ~= 0 then
            moveSelection(dx, dy)
            gui.dirty = true
        end

        if pressed("keySelect") and current and not current.held then
            local wasPicking = gui.picking
            current.action(current.x + current.w / 2)
            if gui.picking ~= wasPicking and gui.selected > #gui.tabs then
                gui.selected = #gui.tabs + 1 -- colour picker opened or closed: start at its first control
            end
            gui.dirty = true
            saveSoon()
        end
    end

    local function inside(b, x, y)
        return x >= b.x and x < b.x + b.w and y >= b.y and y < b.y + b.h
    end

    -- Call this every frame. She reads the keys and mouse, and redraws herself if something changed.
    function gui.update()
        local key = gui.keyActive(settings.keyMenu)
        if key and not wasKey and not gui.binding then
            gui.open = not gui.open
            gui.dirty = true
        end
        wasKey = key

        if gui.onKeys then gui.onKeys() end

        if gui.open then
            updateKeyboard()

            local mx, my = getMouse()
            cursor.Position = Vector2.new(mx, my)

            local down = mouseDown() and true or false
            local x, y = mx - gui.x, my - gui.y

            if down and not wasMouse then
                local onTop = false
                for _, b in ipairs(gui.buttons) do onTop = onTop or (b.top and inside(b, x, y)) end
                if not onTop and x >= 0 and x <= MENU_W and y >= 0 and y <= TITLE_H then
                    dragX, dragY = x, y
                else
                    for _, b in ipairs(gui.buttons) do
                        if inside(b, x, y) then
                            gui.binding = nil
                            gui.selected = nil -- using the mouse, so hide the keyboard outline
                            b.action(x)
                            if b.held then heldArea, heldX = b, x end
                            gui.dirty = true
                            saveSoon()
                            break
                        end
                    end
                end
            elseif not down then
                dragX, dragY = nil, nil
                heldArea = nil
            elseif heldArea and x ~= heldX then
                heldX = x
                heldArea.action(x)
                gui.dirty = true
                saveSoon()
            end

            local rightDown = iskeypressed(0x02) and true or false
            if rightDown and not wasRight and not gui.binding then
                for _, b in ipairs(gui.buttons) do
                    if b.right and inside(b, x, y) then
                        gui.selected = nil
                        b.right()
                        gui.dirty = true
                        break
                    end
                end
            end
            wasRight = rightDown

            if dragX and (mx - dragX ~= gui.x or my - dragY ~= gui.y) then
                gui.x, gui.y = mx - dragX, my - dragY
                gui.dirty = true
                saveSoon()
            end
            wasMouse = down
        else
            dragX, dragY = nil, nil
            heldArea = nil
        end
        cursor.Visible = gui.open and not gui.selected -- hidden while using the arrow keys, she's shy

        if gui.dirty then
            gui.dirty = false
            gui.draw()
        end
    end

    -- Takes everything off the screen for good. Makeup remover.
    function gui.remove()
        gui.open = false
        for _, pool in ipairs(gui.pools) do
            for _, d in ipairs(pool.items) do
                pcall(function() d.Visible = false end)
                pcall(function() d:Remove() end)
            end
            pool.items = {}
        end
        pcall(function() cursor.Visible = false end)
        pcall(function() cursor:Remove() end)
    end

    return gui
end

_G.PawssureGui = Gui
