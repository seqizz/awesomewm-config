local awful = require("awful")

local my_utils = {}

-- @Reference, not used
function my_utils.am_i_on_screen(screen_name)
    local answer = false
    for out,_ in pairs(awful.screen.focused().outputs) do
        if out == screen_name then
            answer = true
        end
    end
    return answer
end

function my_utils.dump(o, level)
  -- a shitty pretty print implementation
  level = level or 0
  if type(o) == 'table' then
    local l = string.rep('  ', level)
    local s = l .. '{\n'
    local c = l .. '}'
    for k,v in pairs(o) do
      if type(k) ~= 'number' then
        k = '"'..tostring(k)..'"'
      end
      s = s .. l .. '['..tostring(k)..'] = ' .. my_utils.dump(v, level + 1) .. ',\n'
    end
    return s .. c
   else
    return tostring(o)
   end
end

function my_utils.table_contains(table, element, check_key)
  check_key = check_key or false
  for key, value in pairs(table) do
    -- lua doesn't have ternary operator.. as expected
    if check_key then
      control_value = key
    else
      control_value = value
    end
    if control_value == element then
      return true
    end
  end
  return false
end

function my_utils.file_age(file, printmore)
  -- get seconds from file's last modification time
  local f = io.popen("stat -c %Y " .. file)
  local file_age = f:read()
  local myval = os.difftime(os.time(), file_age)
  debug_print("file_age: " .. myval .. " seconds", printmore)
  f:close()
  return myval
end

function my_utils.read_lines_from(file)
  if not my_utils.file_exists(file) then return {} end
  lines = {}
  for line in io.lines(file) do
    lines[#lines + 1] = line
  end
  return lines
end

function my_utils.table_removekey(inputtable, key)
  local e
  for i = 1, #inputtable do
      if (inputtable[i] == key) then
          e = i
      end
  end
  if e then table.remove(inputtable, e) end
end

function my_utils.table_length(inputtable)
  local count = 0
  for _ in pairs(inputtable) do count = count + 1 end
  return count
end

function my_utils.get_first_word(s)
  local spaces_removed = s:match("(%S+)")
  local under_removed = spaces_removed:match("([^_]+)")
  -- words[1], words[2] = s:match("(%w+)(%W+)")
  -- if under_removed == nil then under_removed = s end
  return under_removed
end

function my_utils.get_randomseed(b, m, r)
  urand = assert (io.open ('/dev/urandom', 'rb'))
  b = b or 4
  m = m or 256
  r = r or urand
  local n, s = 0, r:read (b)

  for i = 1, s:len () do
    n = m * n + s:byte (i)
  end

  return n
end

-- Make a raw string safe to hand to anything that parses pango markup.
-- A textbox fed invalid markup keeps whatever it was showing before, so an
-- unescaped '&' in a track title silently freezes the widget on the previous
-- value instead of failing loudly.
function my_utils.pango_escape(s)
  s = tostring(s or '')
  s = s:gsub('&', '&amp;')
  s = s:gsub('<', '&lt;')
  s = s:gsub('>', '&gt;')
  return s
end

function my_utils.create_markup(arg)
  arg.size = arg.size or "medium"
  arg.rise = arg.rise or "0"

  result = '<span size="' .. arg.size ..'" rise="' .. arg.rise .. '" '
  if arg.fg ~= nil then
    result = result .. 'foreground="' .. arg.fg .. '" '
  end
  if arg.bg ~= nil then
    result = result .. 'background="' .. arg.bg .. '" '
  end
  if arg.font ~= nil then
    result = result .. 'font="' .. arg.font .. '" '
  end

  result = result .. '>' .. arg.text .. '</span>'
  return result
end

function my_utils.file_exists(name)
   local f=io.open(name,"r")
   if f~=nil then io.close(f) return true else return false end
end

function my_utils.sleep(seconds)
  os.execute("sleep " .. seconds)
end

-- Returns true if one value is falsey and the other is truthy, returns false otherwise
function my_utils.xor(a, b)
  return a ~= b
end

function my_utils.find_screen_by_name(name)
  for s in screen do
    if my_utils.table_length(s.outputs) == 0 and name == "fake_screen" then
        return s
    end
    for screen_name, _ in pairs(s.outputs) do
      if screen_name == name then
        return s
      end
    end
  end
end

function my_utils.split_string(pString, pPattern)
   local Table = {n = 0}
   local fpat = "(.-)" .. pPattern
   local last_end = 1
   local s, e, cap = pString:find(fpat, 1)
   while s do
      if s ~= 1 or cap ~= "" then
     table.insert(Table,cap)
      end
      last_end = e+1
      s, e, cap = pString:find(fpat, last_end)
   end
   if last_end <= #pString then
      cap = pString:sub(last_end)
      table.insert(Table, cap)
   end
   return Table
end

local charset = {}  do -- [0-9a-zA-Z]
    for c = 48, 57  do table.insert(charset, string.char(c)) end
    for c = 65, 90  do table.insert(charset, string.char(c)) end
    for c = 97, 122 do table.insert(charset, string.char(c)) end
end

function my_utils.random_string(length)
    if not length or length <= 0 then return '' end
    math.randomseed(os.clock()^5)
    return my_utils.random_string(length - 1) .. charset[math.random(1, #charset)]
end

-- Build the CSS stylesheet that recolors an SVG icon, used by svg_icon and by
-- callers that recolor an existing imagebox dynamically (e.g. the battery
-- widget). Preferred over gears.color.recolor_image(), which rasterizes the SVG
-- first and then scales the raster, looking terrible.
--
-- mode:
--   'fill'   (default) filled icons: set fill, force stroke off so the icon
--            does not gain a bold outline. Matches feather-style filled glyphs.
--   'stroke' outline icons (fill="none" stroke="currentColor", e.g. the feather
--            battery icons): recolor the stroke instead. `line` is included
--            because those icons use it for the battery terminal.
function my_utils.svg_stylesheet(color, mode)
  local beautiful = require('beautiful')
  color = color or beautiful.fg_normal

  if mode == 'stroke' then
    return string.format(
      'path, polygon, rect, circle, line { stroke: %s; }',
      color
    )
  end

  return string.format(
    'path, polygon, rect, circle { fill: %s; stroke: none; }',
    color
  )
end

-- Build a recolored SVG imagebox using svg_stylesheet(). Optionally wraps the
-- icon in a bottom margin to lift it a hair for visual baseline alignment next
-- to text.
--
-- opts:
--   image  path to the svg
--   size   forced width/height (already dpi-adjusted by caller)
--   color  recolor color (default beautiful.fg_normal)
--   mode   'fill' (default) or 'stroke', see svg_stylesheet()
--   lift   optional bottom margin in raw px (dpi applied here); when set, the
--          lifted container is returned as the second value
--
-- Returns: image_widget, display_widget. display_widget is the lifted container
-- when opts.lift is set, otherwise the image itself, so callers can always drop
-- the second value into their layout regardless of lift.
function my_utils.svg_icon(opts)
  local wibox = require('wibox')
  local beautiful = require('beautiful')
  local dpi = beautiful.xresources.apply_dpi

  opts = opts or {}

  local image = wibox.widget({
    image = opts.image,
    resize = true,
    forced_width = opts.size,
    forced_height = opts.size,
    scaling_quality = 'best',
    stylesheet = my_utils.svg_stylesheet(opts.color, opts.mode),
    widget = wibox.widget.imagebox,
  })

  local display = image
  if opts.lift then
    display = wibox.container.margin(image, nil, nil, nil, dpi(opts.lift))
  end

  return image, display
end

-- triangle shape matching the transparent gap of gears.shape.parallelogram
-- (default base_width = width/3), so a bg color can fill just that gap and
-- bridge the separator to a colored neighbor (e.g. the low-battery red block)
-- instead of the slanted line leaving a transparent triangle against the
-- neighbor's square vertical edge.
local function parallelogram_gap_shape(side)
  return function(cr, width, height)
    local base = width / 3
    if side == 'left' then
      -- top-left triangle, left of the parallelogram's `/` left edge
      cr:move_to(0, 0)
      cr:line_to(width - base, 0)
      cr:line_to(0, height)
    else
      -- bottom-right triangle, right of the parallelogram's `\` right edge
      cr:move_to(width, 0)
      cr:line_to(width, height)
      cr:line_to(base, height)
    end
    cr:close_path()
  end
end

-- Tooltip in the wibar widgets' common style, attached to one widget.
function my_utils.get_tooltip(object_to_attach)
  local gears = require('gears')
  local my_theme = require('my_modules/my_theme')
  local dpi = require('beautiful').xresources.apply_dpi

  local tt = awful.tooltip({
    align = 'bottom_right',
    bg = my_theme.tooltip_bg,
    fg = my_theme.tooltip_fg,
    font = my_theme.font,
    margin_topbottom = dpi(5),
    objects = { object_to_attach },
    text = '',
    visible = false,
  })
  tt:set_shape(function(cr, width, height)
    gears.shape.partially_rounded_rect(cr, width, height, false, true, true, true, 30)
  end)
  return tt
end

function my_utils.create_separator(opts)
  local wibox = require('wibox')
  local gears = require('gears')
  local beautiful = require('beautiful')

  opts = opts or {}

  local separator = wibox.widget {
    widget = wibox.widget.separator,
    orientation = opts.orientation or "horizontal",
    forced_width = opts.width or 30,
    color = opts.color or beautiful.separator,
    span_ratio = opts.span_ratio,
  }

  -- Handle shape - either custom set_shape function or standard shape.
  -- Must call the setter (not assign the method), otherwise the separator
  -- method is shadowed and _private.shape stays nil, falling back to draw_line
  if opts.set_shape then
    separator:set_shape(opts.set_shape)
  elseif opts.shape then
    separator.shape = opts.shape
  else
    separator.shape = gears.shape.powerline
  end

  -- Optional side fill: color the transparent triangle gap on one side of the
  -- separator's parallelogram so it visually merges with a colored neighbor.
  -- Driven by a boolean signal (e.g. "widget::battery::low") so the fill only
  -- appears while the neighbor is actually in its colored state.
  if opts.bg_signal and (opts.bg_left or opts.bg_right) then
    local transparent = "#00000000"
    local sep_width = opts.width or 30

    -- wibox.widget.separator fills its shape with `color`; toggling between
    -- the real color and fully-transparent hides/shows the triangle fill
    local function make_fill(side, color)
      return wibox.widget {
        widget = wibox.widget.separator,
        orientation = opts.orientation or "horizontal",
        forced_width = sep_width,
        color = transparent,
        set_shape = parallelogram_gap_shape(side),
      }
    end

    local left_fill = opts.bg_left and make_fill('left', opts.bg_left) or nil
    local right_fill = opts.bg_right and make_fill('right', opts.bg_right) or nil

    local function apply(on)
      if left_fill then left_fill.color = on and opts.bg_left or transparent end
      if right_fill then right_fill.color = on and opts.bg_right or transparent end
    end
    awesome.connect_signal(opts.bg_signal, apply)
    -- start transparent; the signal source (e.g. battery) may re-emit on update
    apply(false)

    -- separator line is last so it draws on top of the side fills
    local children = {}
    if left_fill then table.insert(children, left_fill) end
    if right_fill then table.insert(children, right_fill) end
    table.insert(children, separator)
    children.layout = wibox.layout.stack
    return wibox.widget(children)
  end

  return separator
end

return my_utils
-- vim: set ts=2 sw=2 tw=0 et :
