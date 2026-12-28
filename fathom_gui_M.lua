-- FATHOM GUI for Matcha. See-through, all lowercase and a little sad. Literally me in 2019.
--
-- How to use her in any script:
--
--   loadstring(readfile("fathom_gui.lua"))()     -- Matcha throws away what a file returns, so she waits in _G
--   local settings = { fly = false, speed = 5, mode = "soft", flyKey = 0x46 }
--   local gui = _G.FathomGui.new({ title = "my script", subtitle = "view your options", settings = settings, file = "my_script.json" })
--
--   local page = gui.page("main")
--   page.toggle("fly", "fly")                                -- flips settings.fly
--   page.slider("speed", "speed", 1, 50, 1)                  -- lowest, highest, step
--   page.choice("mode", "mode", { "soft", "loud" })          -- one of these
--   page.key("fly key", "flyKey")                            -- click her, then press a key. Esc cancels.
--   page.button("say hi", function() print("hi cutie") end)
--   page.text(function() return "speed is " .. settings.speed end)   -- plain text works too
--   page.header = function() return "3/80 props" end         -- the big text on top, the page's name if you leave it out
--
--   while gui.alive do gui.update() task.wait(0.01) end      -- gui.remove() when you're done with her
--
-- Insert opens and closes her. Arrow keys and Enter, or the mouse. Pages with nothing on them say "none", like the game does.
-- file is optional, that's where your settings get remembered. gui.onChange(key) runs after every change, if you give her one.
-- She only redraws when something changed. Changed a setting yourself? Say gui.dirty = true.

local Gui = { VERSION = 1 }

-- ~ sizes (measured from the game's own inventory, then shrunk, like me in the wash) ~

local W, H = 640, 406
local TOP = 84                                       -- everything above the panels, that's where you drag her
local SIDE_X, SIDE_W, MAIN_X, MAIN_W = 22, 140, 171, 449
local PANEL_Y, PANEL_H = 88, 298
local TAB_Y, TAB_STEP = 98, 24                       -- 12 pages fit, which is 11 more than my attention span
local ROW_X, ROW_W, ROW_Y, ROW_H, ROW_STEP, ROWS = 181, 412, 132, 26, 30, 8
local BAR_X = 606                                    -- the thin scroll line
local REPEAT_DELAY, REPEAT_RATE = 0.35, 0.07         -- holding an arrow key

-- ~ colours (fifty shades, but it's only the one) ~

function Gui.colors()
    return {
        back   = Color3.fromRGB(70, 70, 76),
        panel  = Color3.fromRGB(28, 28, 32),
        row    = Color3.fromRGB(16, 16, 19),
        glow   = Color3.fromRGB(255, 255, 255),
        text   = Color3.fromRGB(255, 255, 255),
        dim    = Color3.fromRGB(172, 172, 176),
        line   = Color3.fromRGB(140, 140, 146),
        backAlpha = 0.8, panelAlpha = 0.45, rowAlpha = 0.4, -- 1 is solid, 0 is a ghost
    }
end

local KEY_NAMES = {
    [0x08] = "backspace", [0x09] = "tab", [0x0D] = "enter", [0x10] = "shift", [0x11] = "ctrl", [0x12] = "alt", [0x14] = "caps lock",
    [0x20] = "space", [0x21] = "page up", [0x22] = "page down", [0x23] = "end", [0x24] = "home", [0x25] = "left", [0x26] = "up",
    [0x27] = "right", [0x28] = "down", [0x2D] = "insert", [0x2E] = "delete", [0x04] = "middle click", [0x05] = "mouse 4", [0x06] = "mouse 5",
    [0xBA] = ";", [0xBB] = "=", [0xBC] = ",", [0xBD] = "-", [0xBE] = ".", [0xBF] = "/", [0xC0] = "`", [0xDB] = "[", [0xDC] = "\\", [0xDD] = "]", [0xDE] = "'",
}
function Gui.keyName(code)
    if KEY_NAMES[code] then return KEY_NAMES[code] end
    if code >= 0x30 and code <= 0x39 or code >= 0x41 and code <= 0x5A then return string.lower(string.char(code)) end
    if code >= 0x60 and code <= 0x69 then return "num " .. (code - 0x60) end
    if code >= 0x70 and code <= 0x7B then return "f" .. (code - 0x6F) end
    return "key " .. code
end

local function font(name, spare)
    local ok, value = pcall(function() return Drawing.Fonts[name] end)
    return ok and value or spare
end

-- ~ the menu herself ~

function Gui.new(options)
    local settings, C = options.settings or {}, Gui.colors()
    local gui = {
        alive = true, open = options.open ~= false, dirty = true, settings = settings, colors = C,
        x = options.x or 120, y = options.y or 140, W = W, H = H, pages = {}, tab = 1, areas = {},
        keys = { menu = options.key or 0x2D, up = 0x26, down = 0x28, left = 0x25, right = 0x27, select = 0x0D },
    }
    for name, code in pairs(options.keys or {}) do gui.keys[name] = code end
    local PLAIN, BOLD = font("System", 1), font("SystemBold", 2)

    -- ~ saving (she remembers everything. everything.) ~

    local http = options.file and game:GetService("HttpService")
    local saveAt
    if http then
        pcall(function()
            if not isfile(options.file) then return end
            for key, value in pairs(http:JSONDecode(readfile(options.file))) do
                if type(settings[key]) == type(value) then settings[key] = value end -- only what your script knows about
            end
        end)
    end
    local function saveNow()
        saveAt = nil
        if http then pcall(function() writefile(options.file, http:JSONEncode(settings)) end) end
    end
    local function changed(key)
        gui.dirty, saveAt = true, os.clock() + 1 -- a second later, so dragging a slider isn't a hundred files
        if gui.onChange then gui.onChange(key) end
    end
    local function set(key, value)
        if settings[key] == value then return end
        settings[key] = value
        changed(key)
    end

    -- ~ drawings (made once and reused, we love a sustainable queen) ~

    local pools = {}
    local function newPool(kind)
        local pool = { kind = kind, used = 0, last = 0, items = {} }
        pools[#pools + 1] = pool
        return pool
    end
    local rects, texts = newPool("Square"), newPool("Text")
    local function take(pool)
        pool.used = pool.used + 1
        local d = pool.items[pool.used]
        if not d then
            d = Drawing.new(pool.kind)
            d.Visible = false
            if pool.kind == "Square" then d.Filled = true else d.Outline = false end
            pool.items[pool.used] = d
        end
        return d
    end

    function gui.rect(x, y, w, h, color, alpha, z)
        local d = take(rects)
        d.Position, d.Size = Vector2.new(gui.x + x, gui.y + y), Vector2.new(w, h)
        d.Color, d.Transparency, d.ZIndex = color, alpha or 1, 900 + (z or 1)
        d.Visible = true
    end
    local rect = gui.rect

    -- y is the middle of the text. Matcha centres centred text both ways, so the left aligned kind gets moved up by hand.
    function gui.label(x, y, str, size, color, centered, bold)
        local d = take(texts)
        d.Font, d.Text, d.Center = bold and BOLD or PLAIN, str, centered == true
        d.Size = size
        d.Position = Vector2.new(gui.x + x, gui.y + (centered and y or y - math.floor(size / 2 + 0.5)))
        d.Color, d.ZIndex = color or C.text, 950
        d.Visible = true
    end
    local label = gui.label

    local function shorten(str, max)
        str = tostring(str)
        return #str > max and string.sub(str, 1, max - 2) .. ".." or str
    end
    local function read(thing, spare) -- text, or a function that knows the text
        if type(thing) ~= "function" then return thing or spare end
        local ok, value = pcall(thing)
        return ok and value ~= nil and tostring(value) or spare
    end

    -- ~ pages and rows ~

    function gui.page(name)
        local page = { name = name, rows = {}, scroll = 0 }
        gui.pages[#gui.pages + 1] = page
        gui.dirty = true
        local function add(row)
            page.rows[#page.rows + 1] = row
            gui.dirty = true
            return row
        end
        function page.text(str) return add({ kind = "text", text = str }) end
        function page.button(str, action) return add({ kind = "button", text = str, press = action }) end
        function page.toggle(str, key)
            return add({ kind = "toggle", text = str, key = key, press = function() set(key, not settings[key]) end })
        end
        function page.slider(str, key, low, high, step, format)
            step = step or 1
            local row = { kind = "slider", text = str, key = key, low = low, high = high, format = format or (step % 1 == 0 and "%.0f" or "%.2f") }
            function row.put(value)
                value = low + math.floor((value - low) / step + 0.5) * step
                set(key, math.max(low, math.min(high, value)))
            end
            function row.adjust(direction) row.put(settings[key] + direction * step) end
            return add(row)
        end
        function page.choice(str, key, list)
            local row = { kind = "choice", text = str, key = key, list = list }
            function row.adjust(direction)
                local at = 1
                for i, value in ipairs(list) do if value == settings[key] then at = i end end
                set(key, list[(at - 1 + direction) % #list + 1])
            end
            row.press = function() row.adjust(1) end
            return add(row)
        end
        function page.key(str, key) return add({ kind = "key", text = str, key = key, press = function() gui.binding = key end }) end
        function page.clear() page.rows, page.scroll, gui.row, gui.dirty = {}, 0, nil, true end
        return page
    end

    function gui.show(name) -- open a page by her name
        for i, page in ipairs(gui.pages) do
            if page.name == name then gui.tab, gui.row, gui.binding, gui.dirty = i, nil, nil, true end
        end
    end

    local function area(id, x, y, w, h, press, hold)
        gui.areas[#gui.areas + 1] = { id = id, x = x, y = y, w = w, h = h, press = press, hold = hold }
    end
    local function current() return gui.pages[gui.tab] end
    local function canPick(row) return row and row.kind ~= "text" end

    -- ~ drawing her ~

    local LINE_X, LINE_W = ROW_X + 200, 140 -- the slider's own little line
    local function drawRow(row, index, y)
        local mid, right = y + ROW_H / 2, ROW_X + ROW_W - 40
        local id = "row" .. index
        if row.kind == "text" then
            row.shown = read(row.text, "")
            return label(ROW_X + 4, mid, shorten(row.shown, 62), 15, C.dim)
        end
        rect(ROW_X, y, ROW_W, ROW_H, C.row, C.rowAlpha, 3)
        if gui.row == index then rect(ROW_X, y, ROW_W, ROW_H, C.glow, 0.2, 4)
        elseif not gui.row and gui.over == id then rect(ROW_X, y, ROW_W, ROW_H, C.glow, 0.08, 4) end
        row.shown = read(row.text, "")
        if row.kind == "button" then label(ROW_X + ROW_W / 2, mid, shorten(row.shown, 50), 16, C.text, true)
        else label(ROW_X + 10, mid, shorten(row.shown, row.kind == "slider" and 25 or 34), 16) end

        local value = row.key and settings[row.key]
        if row.kind == "toggle" then
            label(right, mid, value and "on" or "off", 16, value and C.text or C.dim, true, value)
        elseif row.kind == "choice" then
            label(right - 40, mid, "<  " .. shorten(value, 16) .. "  >", 16, C.text, true)
        elseif row.kind == "key" then
            local waiting = gui.binding == row.key
            label(right - 40, mid, waiting and "press a key" or "[" .. (value and Gui.keyName(value) or "none") .. "]", 16, waiting and C.dim or C.text, true)
        elseif row.kind == "slider" then
            local part = math.max(0, math.min(1, (value - row.low) / math.max(0.0001, row.high - row.low)))
            rect(LINE_X, mid - 1, LINE_W, 2, C.line, 0.6, 5)
            rect(LINE_X, mid - 1, LINE_W * part, 2, C.text, 1, 6)
            rect(LINE_X + LINE_W * part - 3, mid - 6, 6, 12, C.text, 1, 7)
            label(right + 6, mid, string.format(row.format, value), 16, C.text, true)
            local function drag(mouseX) row.put(row.low + math.max(0, math.min(1, (mouseX - LINE_X) / LINE_W)) * (row.high - row.low)) end
            area(id, LINE_X - 10, y, LINE_W + 20, ROW_H, drag, drag) -- on top of the row, so a click next to it does nothing silly
        end
        area(id, ROW_X, y, ROW_W, ROW_H, row.press)
    end

    local function draw()
        for _, pool in ipairs(pools) do pool.used = 0 end
        gui.areas = {}
        if gui.open then
            rect(0, 0, W, H, C.back, C.backAlpha, 0)
            rect(SIDE_X, PANEL_Y, SIDE_W, PANEL_H, C.panel, C.panelAlpha, 1)
            rect(MAIN_X, PANEL_Y, MAIN_W, PANEL_H, C.panel, C.panelAlpha, 1)
            gui.titleShown, gui.subShown = read(options.title, "menu"), read(options.subtitle, "")
            label(13, 31, shorten(gui.titleShown, 34), 31, C.text)
            label(16, 60, shorten(gui.subShown, 60), 17, C.dim)
            label(612, 31, "X", 28, gui.over == "close" and not gui.row and C.dim or C.text, true)
            area("close", 592, 12, 40, 40, function() gui.open = false end)

            for i, page in ipairs(gui.pages) do
                local y = TAB_Y + (i - 1) * TAB_STEP
                local here = i == gui.tab
                if not gui.row and gui.over == "tab" .. i then rect(SIDE_X, y - 3, SIDE_W, TAB_STEP, C.glow, 0.08, 2) end
                label(SIDE_X + SIDE_W / 2, y + 9, shorten(page.name, 17), 18, C.text, true, here)
                area("tab" .. i, SIDE_X, y - 3, SIDE_W, TAB_STEP, function() gui.tab, gui.row, gui.binding = i, nil, nil end)
            end
            if gui.side then rect(SIDE_X, TAB_Y + (gui.tab - 1) * TAB_STEP - 3, SIDE_W, TAB_STEP, C.glow, 0.2, 2) end

            local page = current()
            if page then
                page.shown = read(page.header, page.name)
                label(178, 109, shorten(page.shown, 40), 22)
                if #page.rows == 0 then label(MAIN_X + MAIN_W / 2, PANEL_Y + PANEL_H / 2, "none", 22, C.dim, true) end
                local most = math.max(0, #page.rows - ROWS)
                page.scroll = math.max(0, math.min(most, page.scroll))
                for i = 1, math.min(ROWS, #page.rows) do
                    drawRow(page.rows[page.scroll + i], page.scroll + i, ROW_Y + (i - 1) * ROW_STEP)
                end
                local long = ROW_STEP * ROWS - 4
                rect(BAR_X, ROW_Y, 1, long, C.line, 0.7, 3)
                if most > 0 then
                    local size = math.max(24, long * ROWS / #page.rows)
                    rect(BAR_X - 1, ROW_Y + (long - size) * page.scroll / most, 3, size, C.text, 1, 4)
                    local function drag(_, mouseY)
                        local scroll = math.floor((mouseY - ROW_Y - size / 2) / (long - size) * most + 0.5)
                        page.scroll = math.max(0, math.min(most, scroll))
                    end
                    area("bar", BAR_X - 8, ROW_Y, 18, long, drag, drag)
                end
            end
        end
        for _, pool in ipairs(pools) do -- whoever isn't needed goes back in the closet. Temporarily.
            for i = pool.used + 1, pool.last do pool.items[i].Visible = false end
            pool.last = pool.used
        end
    end

    -- ~ input (gentle taps only) ~

    local wasDown, nextPress, held, ignore = {}, {}, nil, {}
    local function inFront() return not isrbxactive or isrbxactive() end
    local function down(code)
        local is = iskeypressed(code) and true or false
        if ignore[code] then -- just got bound, so she doesn't count until you let go
            if not is then ignore[code] = nil end
            return false
        end
        return is
    end
    local function tapped(name, again)
        local code, now = gui.keys[name], os.clock()
        if not down(code) then nextPress[name] = nil return false end
        if not nextPress[name] then nextPress[name] = now + REPEAT_DELAY return true end
        if again and now >= nextPress[name] then nextPress[name] = now + REPEAT_RATE return true end
        return false
    end

    local function bind()
        local first = not gui.bindOld
        if first then gui.bindOld = {} end -- keys that were already down don't count, Enter opened this after all
        for code = 0x04, 0xDE do
            if not iskeypressed(code) then gui.bindOld[code] = nil
            elseif first then gui.bindOld[code] = true
            elseif not gui.bindOld[code] then
                local key = gui.binding
                gui.binding, gui.bindOld, gui.dirty, ignore[code] = nil, nil, true, true
                if code ~= 0x1B then set(key, code) end
                return
            end
        end
    end

    local function run(action, ...)
        if not action then return end
        action(...) -- no pcall: your button may want to task.wait, and Matcha breaks that inside one
        gui.dirty = true
    end

    -- side = the arrow keys are on the page names, row = they're on that row. Neither? Then you're using the mouse.
    local function keyboard()
        local page = current()
        if not page then return end
        local dy = tapped("down", true) and 1 or tapped("up", true) and -1 or 0
        local dx = tapped("right", true) and 1 or tapped("left", true) and -1 or 0
        local enter = tapped("select")
        if dx == 0 and dy == 0 and not enter then return end
        gui.dirty = true
        if not gui.side and not gui.row then
            gui.side = true
            if dy == 0 and dx == 0 then return end
        end
        if gui.side then
            if dy ~= 0 then gui.tab = (gui.tab - 1 + dy) % #gui.pages + 1
            elseif dx > 0 or enter then
                for i, row in ipairs(page.rows) do
                    if canPick(row) then gui.side, gui.row, page.scroll = nil, i, math.max(0, i - ROWS) break end
                end
            end
            return
        end
        local row = page.rows[gui.row]
        if dy ~= 0 then
            local at = gui.row + dy
            while page.rows[at] and not canPick(page.rows[at]) do at = at + dy end
            if page.rows[at] then gui.row = at
            elseif dy < 0 then page.scroll = 0 end -- nothing to pick up there, but maybe something to read
            if gui.row <= page.scroll then page.scroll = gui.row - 1 elseif gui.row > page.scroll + ROWS then page.scroll = gui.row - ROWS end
        elseif dx ~= 0 then
            if row and row.adjust then row.adjust(dx) elseif dx < 0 then gui.side, gui.row = true, nil end
        elseif enter then
            if row and row.adjust and not row.press or not row then return end
            run(row.press)
        end
    end

    local cursor = Drawing.new("Circle") -- where she thinks your mouse is
    cursor.Visible, cursor.Radius, cursor.Filled, cursor.Color, cursor.ZIndex = false, 3, true, C.text, 1000

    local function mouse()
        gui.mouse = gui.mouse or game:GetService("Players").LocalPlayer:GetMouse()
        local mx, my = gui.mouse.X + (options.offsetX or 0), gui.mouse.Y + (options.offsetY or 0)
        local x, y = mx - gui.x, my - gui.y
        local moved = mx ~= gui.mouseX or my ~= gui.mouseY
        gui.mouseX, gui.mouseY = mx, my
        if moved then cursor.Position = Vector2.new(mx, my) end

        local over
        for _, a in ipairs(gui.areas) do
            if x >= a.x and x < a.x + a.w and y >= a.y and y < a.y + a.h then over = a break end
        end
        local id = over and over.id
        if id ~= gui.over then gui.over, gui.dirty = id, true end

        local pressed = ismouse1pressed()
        if pressed and not wasDown.mouse then
            if over then
                gui.row, gui.side = nil, nil
                gui.binding, gui.bindOld = nil, nil
                held = over.hold and { hold = over.hold } or nil
                wasDown.mouse = true
                run(over.press, x, y)
            elseif x >= 0 and x <= W and y >= 0 and y <= TOP then held = { x = x, y = y } end
        elseif pressed and held and moved then
            if held.hold then held.hold(x, y) else gui.x, gui.y = mx - held.x, my - held.y end
            gui.dirty = true
        elseif not pressed then held = nil end
        wasDown.mouse = pressed
    end

    -- Text that comes from a function gets checked a few times a second, and only redrawn if it's really different
    local nextRead = 0
    local function fresh()
        if os.clock() < nextRead then return end
        nextRead = os.clock() + 0.25
        local page = current()
        if read(options.title, "menu") ~= gui.titleShown or read(options.subtitle, "") ~= gui.subShown then gui.dirty = true end
        if not page then return end
        if read(page.header, page.name) ~= page.shown then gui.dirty = true end
        for i = page.scroll + 1, math.min(#page.rows, page.scroll + ROWS) do
            if read(page.rows[i].text, "") ~= page.rows[i].shown then gui.dirty = true end
        end
    end

    -- Call this over and over. She reads your keys and mouse, and only does her makeup when something changed.
    function gui.update()
        if not gui.alive then return end
        if inFront() then
            if gui.binding then bind()
            else
                if tapped("menu") then gui.open, gui.dirty = not gui.open, true end
                if gui.open then keyboard() end
            end
            if gui.alive and gui.open then mouse() end
        end
        if not gui.alive then return end -- one of your buttons might have been the breakup button
        if not gui.open then held, gui.binding, gui.bindOld = nil, nil, nil else fresh() end
        local show = gui.open and not gui.row and not gui.side
        if show ~= gui.dot then gui.dot, cursor.Visible = show, show end
        if saveAt and os.clock() >= saveAt then saveNow() end
        if gui.dirty then
            gui.dirty = false
            draw()
        end
    end

    -- Takes her off the screen for good. It's not you, it's the script.
    function gui.remove()
        if not gui.alive then return end
        gui.alive, gui.open = false, false
        if saveAt then saveNow() end
        for _, pool in ipairs(pools) do
            for _, d in ipairs(pool.items) do pcall(function() d.Visible = false d:Remove() end) end
            pool.items = {}
        end
        pcall(function() cursor.Visible = false cursor:Remove() end)
    end

    return gui
end

_G.FathomGui = Gui
