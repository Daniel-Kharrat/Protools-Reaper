-- @description Copy to Send
-- @version 1.0
-- @author Daniel Kharrat
-- @about
--   Pro Tools-style "Copy to Send" for REAPER, with extras.
--   Copies the current value and/or the automation of the track Volume,
--   Pan and Mute to sends of the selected tracks.
--   - Pick which existing sends to change (by destination track).
--   - Add a send to another track or to a new track; missing sends are created.
--   Automation: inside the time selection if there is one, else the whole track.
--   Keys: Enter = OK, Esc = Cancel.

local r = reaper
local SCRIPT_TITLE = "Copy to Send"
local SKIP_NAME    = "Always Recording (auto)"
local SEP          = package.config:sub(1, 1)

if not r.ImGui_GetBuiltinPath then
  r.MB("This script needs ReaImGui 0.9.3 or newer.\nInstall it with ReaPack (Extensions > ReaPack > Browse packages).", SCRIPT_TITLE, 0)
  return
end
package.path = r.ImGui_GetBuiltinPath() .. '/?.lua'
local ImGui = require 'imgui' '0.9.3'

-- Running the action again closes the window.
if r.set_action_options then r.set_action_options(1) end

---------------------------------------------------------------------------
-- Settings (Data/Daniel Kharrat/Copy to Send.ini)
---------------------------------------------------------------------------
local DATA_DIR = r.GetResourcePath() .. SEP .. "Data" .. SEP .. "Daniel Kharrat"
local SET_FILE = DATA_DIR .. SEP .. "Copy to Send.ini"

-- to: comma-separated destination track GUIDs that were checked last time
local S = { cur = true, auto = false, vol = true, pan = true, mute = false, missing = false, mode = "default", adv = false, to = "" }
local KEYS = { "cur", "auto", "vol", "pan", "mute", "missing", "mode", "adv", "to" }

-- Send point for sends this script creates (I_SENDMODE). "default" = REAPER's preference.
local SEND_MODES = {
  { id = "default", label = "REAPER default" },
  { id = "post",    label = "Post-fader",           val = 0 },
  { id = "prefader", label = "Pre-fader (post-FX)", val = 3 },
  { id = "prefx",   label = "Pre-FX",               val = 1 },
}
local function send_mode(id)
  for _, m in ipairs(SEND_MODES) do if m.id == id then return m end end
  return SEND_MODES[1]
end

local function load_settings()
  local f = io.open(SET_FILE, "r"); if not f then return end
  for line in f:lines() do
    local k, v = line:match("^(%w+)=(.*)$")
    if k and S[k] ~= nil then
      if type(S[k]) == "boolean" then S[k] = (v == "1") else S[k] = v end
    end
  end
  f:close()
end

-- SAVED = what is on disk. OK saves everything; the mode switch and the
-- measured layout sizes are saved at once without touching the other options.
local SAVED = {}
local function save_settings(t)
  t = t or S
  for _, k in ipairs(KEYS) do SAVED[k] = t[k] end
  r.RecursiveCreateDirectory(DATA_DIR, 0)
  local f = io.open(SET_FILE, "w"); if not f then return end
  for _, k in ipairs(KEYS) do
    local v = SAVED[k]
    if type(v) == "boolean" then v = v and 1 or 0 end
    f:write(k, "=", tostring(v), "\n")
  end
  f:close()
end

---------------------------------------------------------------------------
-- Core
---------------------------------------------------------------------------
local PARAMS = {
  { id = "vol",  name = "Volume", trk_env = "<VOLENV2", send_env = "<VOLENV",  key = "D_VOL",  aux = "AUXVOLENV",  bri = 0 },
  { id = "pan",  name = "Pan",    trk_env = "<PANENV2", send_env = "<PANENV",  key = "D_PAN",  aux = "AUXPANENV",  bri = 1 },
  { id = "mute", name = "Mute",   trk_env = "<MUTEENV", send_env = "<MUTEENV", key = "B_MUTE", aux = "AUXMUTEENV", bri = 2 },
}

local function selected_tracks()
  local t = {}
  for i = 0, r.CountSelectedTracks(0) - 1 do
    local tr = r.GetSelectedTrack(0, i)
    local _, name = r.GetSetMediaTrackInfo_String(tr, "P_NAME", "", false)
    if name ~= SKIP_NAME then t[#t + 1] = tr end
  end
  return t
end

local function valid_env(env)
  return env and type(env) ~= "number" and r.ValidatePtr2(0, env, "TrackEnvelope*") and env or nil
end

-- cat: 0 = track send, 1 = hardware output
local function get_send_env(tr, si, p, cat)
  cat = cat or 0
  local ok, e = pcall(r.GetTrackSendInfo_Value, tr, cat, si, "P_ENV:" .. p.send_env)
  local env = ok and valid_env(e) or nil
  if not env and r.BR_GetMediaTrackSendInfo_Envelope then
    ok, e = pcall(r.BR_GetMediaTrackSendInfo_Envelope, tr, cat, si, p.bri)
    env = ok and valid_env(e) or nil
  end
  return env
end

-- Add an empty send envelope block to the receiving track's chunk.
local function create_send_env(tr, si, p)
  local dest = r.GetTrackSendInfo_Value(tr, 0, si, "P_DESTTRACK")
  if not dest or not r.ValidatePtr2(0, dest, "MediaTrack*") then return false end
  local k = 0
  for j = 0, si - 1 do
    if r.GetTrackSendInfo_Value(tr, 0, j, "P_DESTTRACK") == dest then k = k + 1 end
  end
  local recv_idx, seen
  seen = 0
  for j = 0, r.GetTrackNumSends(dest, -1) - 1 do
    if r.GetTrackSendInfo_Value(dest, -1, j, "P_SRCTRACK") == tr then
      if seen == k then recv_idx = j; break end
      seen = seen + 1
    end
  end
  if not recv_idx then return false end

  local ok, chunk = r.GetTrackStateChunk(dest, "", false)
  if not ok then return false end
  local lines = {}
  for l in (chunk .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = l end

  local n, pos = -1, nil
  for i, l in ipairs(lines) do
    if l:match("^%s*AUXRECV ") then
      n = n + 1
      if n == recv_idx then pos = i; break end
    end
  end
  if not pos then return false end
  -- skip envelope blocks already attached to this receive
  local i = pos + 1
  while lines[i] and lines[i]:match("^%s*<AUX") do
    local depth = 0
    repeat
      local l = lines[i]
      if l:match("^%s*<") then depth = depth + 1 elseif l:match("^%s*>") then depth = depth - 1 end
      i = i + 1
    until depth == 0 or not lines[i]
  end
  local block = {
    "<" .. p.aux,
    "EGUID " .. r.genGuid(""),
    "ACT 1 -1",
    "VIS 1 1 1",
    "LANEHEIGHT 0 0",
    "ARM 1",
    "DEFSHAPE " .. (p.id == "mute" and "1" or "0") .. " -1 -1",
  }
  if p.id == "vol" then block[#block + 1] = "VOLTYPE 1" end
  block[#block + 1] = ">"
  for b = #block, 1, -1 do table.insert(lines, i, block[b]) end
  return r.SetTrackStateChunk(dest, table.concat(lines, "\n"), false)
end

local function ensure_send_env(tr, si, p, cat)
  local env = get_send_env(tr, si, p, cat)
  if not env and (cat or 0) == 0 then
    if create_send_env(tr, si, p) then env = get_send_env(tr, si, p) end
  end
  if env then
    pcall(r.GetSetEnvelopeInfo_String, env, "ACTIVE", "1", true)
    pcall(r.GetSetEnvelopeInfo_String, env, "VISIBLE", "1", true)
  end
  return env
end

local function eval(env, t)
  local _, v = r.Envelope_Evaluate(env, t, 0, 0)
  return v
end

-- Copy envelope points src -> dst. t0/t1 nil = whole envelope.
local function copy_env(src, dst, p, t0, t1)
  local smode, dmode = r.GetEnvelopeScalingMode(src), r.GetEnvelopeScalingMode(dst)
  local function conv(v)
    if p.id == "vol" and smode ~= dmode then
      return r.ScaleToEnvelopeMode(dmode, r.ScaleFromEnvelopeMode(smode, v))
    end
    return v
  end
  local edge_shape = (p.id == "mute") and 1 or 0
  local EPS = 0.0001

  if not t0 then
    r.DeleteEnvelopePointRange(dst, -1e12, 1e12)
    for i = 0, r.CountEnvelopePoints(src) - 1 do
      local _, t, v, sh, ten = r.GetEnvelopePoint(src, i)
      r.InsertEnvelopePoint(dst, t, conv(v), sh, ten, false, true)
    end
  else
    local before, after = eval(dst, t0), eval(dst, t1)
    r.DeleteEnvelopePointRange(dst, t0 - EPS * 0.5, t1 + EPS * 1.5)
    if t0 > EPS then r.InsertEnvelopePoint(dst, t0 - EPS, before, edge_shape, 0, false, true) end
    r.InsertEnvelopePoint(dst, t0, conv(eval(src, t0)), edge_shape, 0, false, true)
    for i = 0, r.CountEnvelopePoints(src) - 1 do
      local _, t, v, sh, ten = r.GetEnvelopePoint(src, i)
      if t > t0 and t < t1 then r.InsertEnvelopePoint(dst, t, conv(v), sh, ten, false, true) end
    end
    r.InsertEnvelopePoint(dst, t1, conv(eval(src, t1)), edge_shape, 0, false, true)
    r.InsertEnvelopePoint(dst, t1 + EPS, after, edge_shape, 0, false, true)
  end
  r.Envelope_SortPoints(dst)
end

local function time_range()
  local st, en = r.GetSet_LoopTimeRange(false, false, 0, 0, false)
  if en > st then return st, en end
end


local function track_name(tr)
  local _, n = r.GetSetMediaTrackInfo_String(tr, "P_NAME", "", false)
  local num = math.floor(r.GetMediaTrackInfo_Value(tr, "IP_TRACKNUMBER"))
  if n == "" then n = "Track " .. num end
  return n, num
end

local function send_dest(tr, si)
  local d = r.GetTrackSendInfo_Value(tr, 0, si, "P_DESTTRACK")
  if d and r.ValidatePtr2(0, d, "MediaTrack*") then return d end
end

-- Hardware output id and label, from its first output channel and width.
local function hw_key(tr, si)
  local dc = math.floor(r.GetTrackSendInfo_Value(tr, 1, si, "I_DSTCHAN"))
  local ch = dc & 1023
  local mono = (dc & 1024) ~= 0
  local function out_name(i)
    local n = r.GetOutputChannelName and r.GetOutputChannelName(i)
    if n and n ~= "" then return n end
    return "Out " .. (i + 1)
  end
  local label
  if mono then label = "HW: " .. out_name(ch)
  else
    local a, b = out_name(ch), out_name(ch + 1)
    local na, nb = a:match("^Out (%d+)$"), b:match("^Out (%d+)$")
    label = (na and nb) and ("HW: Out " .. na .. "/" .. nb) or ("HW: " .. a .. " / " .. b)
  end
  return "HW:" .. dc, label, ch
end

-- Existing send destinations of the selected tracks, in track order
-- (hardware outputs at the end).
local function collect_dests(tracks)
  local list, by = {}, {}
  for _, tr in ipairs(tracks) do
    local seen = {}
    for si = 0, r.GetTrackNumSends(tr, 0) - 1 do
      local d = send_dest(tr, si)
      if d then
        local g = r.GetTrackGUID(d)
        if not by[g] then
          local name, num = track_name(d)
          by[g] = { guid = g, name = name, num = num, count = 0 }
          list[#list + 1] = by[g]
        end
        if not seen[g] then seen[g] = true; by[g].count = by[g].count + 1 end
      end
    end
    -- hardware outputs (only existing ones; never created by this script)
    for si = 0, r.GetTrackNumSends(tr, 1) - 1 do
      local g, name, ch = hw_key(tr, si)
      if not by[g] then
        by[g] = { guid = g, name = name, num = 1e6 + ch, count = 0, hw = true }
        list[#list + 1] = by[g]
      end
      if not seen[g] then seen[g] = true; by[g].count = by[g].count + 1 end
    end
  end
  table.sort(list, function(a, b) return a.num < b.num end)
  return list, by
end

-- Tracks that can get a new send: not selected, not already a destination.
local function collect_others(tracks, by)
  local sel, list = {}, {}
  for _, tr in ipairs(tracks) do sel[tr] = true end
  for i = 0, r.CountTracks(0) - 1 do
    local tr = r.GetTrack(0, i)
    local name, num = track_name(tr)
    if not sel[tr] and name ~= SKIP_NAME and not by[r.GetTrackGUID(tr)] then
      list[#list + 1] = { guid = r.GetTrackGUID(tr), name = name, num = num }
    end
  end
  return list
end

local function track_by_guid(g)
  for i = 0, r.CountTracks(0) - 1 do
    local tr = r.GetTrack(0, i)
    if r.GetTrackGUID(tr) == g then return tr end
  end
end

-- UI state (not saved)
local checked = {}         -- guid -> true
local add_mode = "none"    -- "none" | "track" | "new"
local add_guid = nil
local new_name = "Bus"
local focus_name = false

local function apply_params(tr, si, t0, t1, first, note, cat)
  cat = cat or 0
  local done = 0
  local tname = track_name(tr)
  for _, p in ipairs(PARAMS) do
    if S[p.id] then
      if S.cur then
        r.SetTrackSendInfo_Value(tr, cat, si, p.key, r.GetMediaTrackInfo_Value(tr, p.key))
        done = done + 1
      end
      if S.auto then
        local src = r.GetTrackEnvelopeByChunkName(tr, p.trk_env)
        if src and r.CountEnvelopePoints(src) > 0 then
          local dst = ensure_send_env(tr, si, p, cat)
          if dst then copy_env(src, dst, p, t0, t1); done = done + 1
          elseif cat == 1 then note(tname .. ": hardware output " .. p.name .. " automation is not available")
          else note(tname .. ": could not make the send " .. p.name .. " envelope") end
        elseif first then
          note(tname .. ": no " .. p.name .. " automation")
        end
      end
    end
  end
  return done
end

local function run_copy()
  local tracks = selected_tracks()
  local t0, t1 = time_range()
  local done, notes = 0, {}
  local function note(s) if #notes < 12 then notes[#notes + 1] = s end end

  r.Undo_BeginBlock()
  r.PreventUIRefresh(1)

  -- targets: guid -> create missing sends?
  local targets = {}
  for g in pairs(checked) do
    -- simple mode: track sends only, nothing is created
    if S.adv or g:sub(1, 3) ~= "HW:" then targets[g] = S.adv and S.missing end
  end
  if not S.adv then
    -- advanced options are off: ignore them
  elseif add_mode == "track" and add_guid then
    targets[add_guid] = true
  elseif add_mode == "new" then
    local idx = r.CountTracks(0)
    r.InsertTrackAtIndex(idx, true)
    local nt = r.GetTrack(0, idx)
    local name = new_name:match("^%s*(.-)%s*$")
    if name == "" then name = "Bus" end
    r.GetSetMediaTrackInfo_String(nt, "P_NAME", name, true)
    targets[r.GetTrackGUID(nt)] = true
  end

  for g, create in pairs(targets) do
    local dest = (g:sub(1, 3) ~= "HW:") and track_by_guid(g) or nil
    if g:sub(1, 3) == "HW:" then
      for _, tr in ipairs(tracks) do
        local n = 0
        for si = 0, r.GetTrackNumSends(tr, 1) - 1 do
          if hw_key(tr, si) == g then
            n = n + 1
            done = done + apply_params(tr, si, t0, t1, n == 1, note, 1)
          end
        end
      end
    elseif dest then
      for _, tr in ipairs(tracks) do
        local list = {}
        for si = 0, r.GetTrackNumSends(tr, 0) - 1 do
          if send_dest(tr, si) == dest then list[#list + 1] = si end
        end
        if #list == 0 and create then
          local si = r.CreateTrackSend(tr, dest)
          if si and si >= 0 then
            local m = send_mode(S.mode)
            if m.val then r.SetTrackSendInfo_Value(tr, 0, si, "I_SENDMODE", m.val) end
            list[1] = si
          end
        end
        for n, si in ipairs(list) do
          done = done + apply_params(tr, si, t0, t1, n == 1, note)
        end
      end
    end
  end

  r.PreventUIRefresh(-1)
  r.TrackList_AdjustWindows(false)
  r.UpdateArrange()
  r.Undo_EndBlock("Copy to Send", -1)

  if done == 0 then
    r.MB("Nothing was copied.\n\n" .. table.concat(notes, "\n"), SCRIPT_TITLE, 0)
  end
end

---------------------------------------------------------------------------
-- UI (Auto Mixer Panel style)
---------------------------------------------------------------------------
local C = {
  bg = 0x17171BFF, card = 0x222228FF, well = 0x131317FF, line = 0x2E2E36FF,
  text = 0xEDEDF2FF, muted = 0x8A8A96FF, dim = 0x5C5C68FF,
  key = 0x2F2F38FF, key_hov = 0x383842FF, key_edge = 0x45454FFF,
  accent = 0x5B9BF0FF, accent_hov = 0x6FAAF5FF, accent_act = 0x4C88DAFF,
}

local OS = r.GetOS()
local IS_WIN = OS:find("Win") ~= nil
local IS_MAC = (OS:find("OSX") or OS:find("mac")) ~= nil
local FAMILY = IS_WIN and "Segoe UI" or IS_MAC and "Helvetica Neue" or "DejaVu Sans"

local ctx    = ImGui.CreateContext(SCRIPT_TITLE)
local f_body = ImGui.CreateFont(FAMILY, 13);                       ImGui.Attach(ctx, f_body)
local f_lab  = ImGui.CreateFont(FAMILY, 12);                       ImGui.Attach(ctx, f_lab)
local f_bold = ImGui.CreateFont(FAMILY, 13, ImGui.FontFlags_Bold); ImGui.Attach(ctx, f_bold)

local CARD_W   = 270
local INNER_W  = CARD_W - 28
local BOX, ROW, GAP = 13, 22, 8
local MAX_ROWS = 5          -- track send list height in rows; scrolls when there are more
local HW_ROWS  = 3          -- hardware output list: minimum rows
local HW_BOX_H = 126        -- fixed height of the hardware list, so both columns end together
local finished = false

local COLORS = {
  { ImGui.Col_WindowBg, C.bg },          { ImGui.Col_ChildBg, C.card },
  { ImGui.Col_PopupBg, C.card },         { ImGui.Col_Border, C.line },
  { ImGui.Col_Text, C.text },            { ImGui.Col_TextDisabled, C.dim },
  { ImGui.Col_FrameBg, C.well },         { ImGui.Col_FrameBgHovered, 0x1A1A20FF },
  { ImGui.Col_FrameBgActive, 0x1A1A20FF },
  { ImGui.Col_Button, C.well },          { ImGui.Col_ButtonHovered, 0x1A1A20FF },
  { ImGui.Col_ButtonActive, C.well },
  { ImGui.Col_Header, C.key },           { ImGui.Col_HeaderHovered, C.key_hov },
  { ImGui.Col_HeaderActive, C.key },     { ImGui.Col_Separator, C.line },
  { ImGui.Col_ScrollbarBg, 0x00000000 }, { ImGui.Col_ScrollbarGrab, C.key },
  { ImGui.Col_ScrollbarGrabHovered, C.key_edge }, { ImGui.Col_ScrollbarGrabActive, C.key_edge },
  { ImGui.Col_TitleBg, C.bg },           { ImGui.Col_TitleBgActive, C.bg },
  { ImGui.Col_TitleBgCollapsed, C.bg },
}
local VARS = {
  { ImGui.StyleVar_WindowPadding, 12, 12 }, { ImGui.StyleVar_ItemSpacing, 8, 10 },
  { ImGui.StyleVar_FramePadding, 8, 4.5 },  -- 13 px font + 9 = 22 px, same as a row
  { ImGui.StyleVar_ChildRounding, 10 },     { ImGui.StyleVar_FrameRounding, 5 },
  { ImGui.StyleVar_PopupRounding, 6 },      { ImGui.StyleVar_WindowRounding, 8 },
  { ImGui.StyleVar_FrameBorderSize, 0 },    { ImGui.StyleVar_ChildBorderSize, 0 },
  { ImGui.StyleVar_PopupBorderSize, 1 },    { ImGui.StyleVar_ScrollbarSize, 8 },
  { ImGui.StyleVar_ScrollbarRounding, 4 },
}

local function push_style()
  for _, c in ipairs(COLORS) do ImGui.PushStyleColor(ctx, c[1], c[2]) end
  for _, v in ipairs(VARS) do
    if v[3] then ImGui.PushStyleVar(ctx, v[1], v[2], v[3]) else ImGui.PushStyleVar(ctx, v[1], v[2]) end
  end
end
local function pop_style()
  ImGui.PopStyleVar(ctx, #VARS)
  ImGui.PopStyleColor(ctx, #COLORS)
end

local function small_label(text)
  ImGui.PushFont(ctx, f_lab)
  ImGui.TextColored(ctx, C.muted, text)
  ImGui.PopFont(ctx)
end

local function card(id, label, body)
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_WindowPadding, 14, 12)
  local open = ImGui.BeginChild(ctx, id, CARD_W, 0,
      ImGui.ChildFlags_AutoResizeY | ImGui.ChildFlags_AlwaysUseWindowPadding)
  ImGui.PopStyleVar(ctx)
  if open then
    ImGui.PushStyleVar(ctx, ImGui.StyleVar_ItemSpacing, 8, 0)
    small_label(label)
    ImGui.Dummy(ctx, 0, 6)
    body()
    ImGui.PopStyleVar(ctx)
    ImGui.EndChild(ctx)
  end
end

local function gap(px) ImGui.Dummy(ctx, 0, px) end

-- Checkbox drawn by hand: 13 px box, 20 px row. Returns the new value.
-- tag: optional dim text at the right edge (width w).
local function checkbox(id, label, on, w, tag, disabled)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  local tw, th = ImGui.CalcTextSize(ctx, label)
  ImGui.InvisibleButton(ctx, id, w or (BOX + GAP + tw), ROW)
  local hov = not disabled and ImGui.IsItemHovered(ctx)
  if not disabled and ImGui.IsItemClicked(ctx) then on = not on end
  if disabled then on = false end
  local dl = ImGui.GetWindowDrawList(ctx)
  local bx, by = math.floor(x), math.floor(y + (ROW - BOX) / 2)
  if on then
    ImGui.DrawList_AddRectFilled(dl, bx, by, bx + BOX, by + BOX, hov and C.accent_hov or C.accent, 3)
    ImGui.DrawList_AddLine(dl, bx + 3.0, by + 6.6, bx + 5.6, by + 9.2, 0xFFFFFFFF, 1.7)
    ImGui.DrawList_AddLine(dl, bx + 5.6, by + 9.2, bx + 10.2, by + 3.8, 0xFFFFFFFF, 1.7)
  else
    ImGui.DrawList_AddRectFilled(dl, bx, by, bx + BOX, by + BOX, hov and 0x1A1A20FF or C.well, 3)
    ImGui.DrawList_AddRect(dl, bx + 0.5, by + 0.5, bx + BOX - 0.5, by + BOX - 0.5, hov and C.muted or C.key_edge, 3, 0, 1)
  end
  local ty = math.floor(y + (ROW - th) / 2)
  local max_tx = w and (x + w - (tag and (ImGui.CalcTextSize(ctx, tag) + 10) or 0)) or nil
  if max_tx then ImGui.DrawList_PushClipRect(dl, bx + BOX + GAP, y, max_tx, y + ROW, true) end
  ImGui.DrawList_AddText(dl, bx + BOX + GAP, ty, disabled and C.dim or (on and C.text or C.muted), label)
  if max_tx then ImGui.DrawList_PopClipRect(dl) end
  if tag then
    local gw = ImGui.CalcTextSize(ctx, tag)
    ImGui.DrawList_AddText(dl, x + w - gw, ty, C.dim, tag)
  end
  return on
end

local function check(label, key)
  S[key] = checkbox("##" .. key, label, S[key])
end

-- One line of text centred on a 20 px row.
local function line(col, t)
  local _, th = ImGui.CalcTextSize(ctx, t)
  local cx, cy = ImGui.GetCursorScreenPos(ctx)
  ImGui.DrawList_AddText(ImGui.GetWindowDrawList(ctx), cx, math.floor(cy + (ROW - th) / 2), col, t)
  ImGui.Dummy(ctx, INNER_W, ROW)
end

-- Small text button (All / None).
local function link(id, text)
  local tw = ImGui.CalcTextSize(ctx, text)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  ImGui.InvisibleButton(ctx, id, tw, 16)
  local hov = ImGui.IsItemHovered(ctx)
  ImGui.PushFont(ctx, f_lab)
  ImGui.DrawList_AddText(ImGui.GetWindowDrawList(ctx), x, y, hov and C.accent_hov or C.accent, text)
  ImGui.PopFont(ctx)
  return ImGui.IsItemClicked(ctx)
end

-- Support (Ko-fi): same heart as the Auto Mixer Panel. Coral heart; on hover a faint
-- coral rounded square behind it and a tooltip.
local HEART_COL = 0xF2788A
local function rgba(rgb, a) return (rgb << 8) | math.floor(a * 255 + 0.5) end
local function kofi_heart(h)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  local size = h
  ImGui.InvisibleButton(ctx, "##kofi", size, size)
  local hov = ImGui.IsItemHovered(ctx)
  if ImGui.IsItemClicked(ctx) then
    local url = "https://ko-fi.com/danielkharrat"
    if r.CF_ShellExecute then r.CF_ShellExecute(url)
    elseif IS_WIN then os.execute('start "" "' .. url .. '"')
    elseif IS_MAC then os.execute('open "' .. url .. '"')
    else os.execute('xdg-open "' .. url .. '" &') end
  end
  if hov then ImGui.SetTooltip(ctx, "Support Copy to Send: buy me a coffee\nko-fi.com/danielkharrat") end
  local dl = ImGui.GetWindowDrawList(ctx)
  if hov then ImGui.DrawList_AddRectFilled(dl, x, y, x + size, y + size, rgba(HEART_COL, 0.18), 6) end
  local col = rgba(HEART_COL, hov and 1 or 0.8)
  local cx, cy = x + size / 2, y + size / 2
  ImGui.DrawList_AddCircleFilled(dl, cx - 2.6, cy - 1.2, 3.1, col)
  ImGui.DrawList_AddCircleFilled(dl, cx + 2.6, cy - 1.2, 3.1, col)
  ImGui.DrawList_AddTriangleFilled(dl, cx - 5.6, cy - 0.2, cx + 5.6, cy - 0.2, cx, cy + 5.6, col)
end

local function finish(apply)
  if apply then
    local g = {}
    for k in pairs(checked) do
      if k:sub(1, 3) ~= "HW:" then g[#g + 1] = k end -- hardware outputs are never remembered
    end
    S.to = table.concat(g, ",")
    save_settings()
    run_copy()
  end
  finished = true
end

-- Two-part switch "Simple | Advanced" (same idea as the Colour / Name switch).
local function mode_switch(w)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  local h = ROW + 2
  local dl = ImGui.GetWindowDrawList(ctx)
  ImGui.DrawList_AddRectFilled(dl, x, y, x + w, y + h, C.well, 6)
  local half = w / 2
  local labels = { "Simple", "Advanced" }
  for i = 1, 2 do
    local sx = x + (i - 1) * half
    ImGui.SetCursorScreenPos(ctx, sx, y)
    ImGui.InvisibleButton(ctx, "##mode" .. i, half, h)
    local hov = ImGui.IsItemHovered(ctx)
    if ImGui.IsItemClicked(ctx) and S.adv ~= (i == 2) then
      S.adv = (i == 2)
      local t = {}
      for _, k in ipairs(KEYS) do t[k] = SAVED[k] end
      t.adv = S.adv
      save_settings(t)  -- remember the mode at once, even without OK
    end
    local on = (S.adv and i == 2) or (not S.adv and i == 1)
    if on then
      ImGui.DrawList_AddRectFilled(dl, sx + 2, y + 2, sx + half - 2, y + h - 2, C.key, 5)
      ImGui.DrawList_AddRect(dl, sx + 2.5, y + 2.5, sx + half - 2.5, y + h - 2.5, C.key_edge, 5, 0, 1)
    end
    local tw, th = ImGui.CalcTextSize(ctx, labels[i])
    ImGui.DrawList_AddText(dl, sx + math.floor((half - tw) / 2), y + math.floor((h - th) / 2),
      on and C.text or (hov and C.muted or C.dim), labels[i])
  end
  ImGui.SetCursorScreenPos(ctx, x, y + h)
  ImGui.Dummy(ctx, w, 0)
end

-- A fixed-height scroll box of send checkboxes, so the window keeps the same size
-- when the track selection changes.
local function send_box(id, list, rows, empty_msg, n, hw, box_h)
  box_h = box_h or (rows * ROW + 8)
  local inner_h = box_h - 8
  local scroll = #list * ROW > inner_h
  ImGui.PushStyleColor(ctx, ImGui.Col_ChildBg, C.well)
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_ChildRounding, 5)
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_WindowPadding, 8, 4)
  if ImGui.BeginChild(ctx, id, INNER_W, box_h, ImGui.ChildFlags_AlwaysUseWindowPadding) then
    if #list == 0 then
      local tw, th = ImGui.CalcTextSize(ctx, empty_msg)
      local bx, by = ImGui.GetCursorScreenPos(ctx)
      ImGui.DrawList_AddText(ImGui.GetWindowDrawList(ctx),
        bx + math.floor((INNER_W - 16 - tw) / 2), by + math.floor((inner_h - th) / 2), C.dim, empty_msg)
    else
      local w = INNER_W - 16 - (scroll and 12 or 0)
      for _, d in ipairs(list) do
        local tag = n > 1 and (d.count .. "/" .. n) or nil
        local label = hw and d.name:gsub("^HW: ", "") or (d.num .. ": " .. d.name)
        checked[d.guid] = checkbox("##d" .. d.guid, label, checked[d.guid] == true, w, tag) or nil
      end
    end
    ImGui.EndChild(ctx)
  end
  ImGui.PopStyleVar(ctx, 2)
  ImGui.PopStyleColor(ctx)
end

local COL_GAP = 10

local function draw()
  local tracks = selected_tracks()
  local n = #tracks
  local dests, by = collect_dests(tracks)
  local others = collect_others(tracks, by)
  for g in pairs(checked) do if not by[g] then checked[g] = nil end end
  if add_mode == "track" then
    local ok = false
    for _, o in ipairs(others) do if o.guid == add_guid then ok = true end end
    if not ok then add_mode, add_guid = "none", nil end
  end
  local t0 = time_range()

  local tdests, hdests = {}, {}
  for _, d in ipairs(dests) do
    if d.hw then hdests[#hdests + 1] = d else tdests[#tdests + 1] = d end
  end
  local partial = false
  for _, d in ipairs(tdests) do if checked[d.guid] and d.count < n then partial = true end end

  local total_w = S.adv and (CARD_W * 2 + COL_GAP) or CARD_W

  mode_switch(CARD_W)

  -- ===== Left column: the Pro Tools dialog =====
  ImGui.BeginGroup(ctx)
  card("##copy", "Copy", function()
    check("Current Value", "cur")
    check("Automation", "auto")
  end)
  card("##from", "From", function()
    check("Volume", "vol")
    check("Pan", "pan")
    check("Mute", "mute")
  end)
  card("##to", "To", function()
    send_box("##sendlist", tdests, MAX_ROWS, (n == 0) and "No tracks selected" or "No track sends", n)
    gap(6)
    local cx = ImGui.GetCursorPosX(ctx)
    if link("##all", "All") then for _, d in ipairs(tdests) do checked[d.guid] = true end end
    ImGui.SameLine(ctx, 0, 12)
    if link("##none", "None") then for _, d in ipairs(tdests) do checked[d.guid] = nil end end
    ImGui.SetCursorPosX(ctx, cx)
    gap(4)
    local info = "...of " .. n .. " selected track" .. (n == 1 and "" or "s")
    if S.auto then info = info .. "  ·  " .. (t0 and "time selection" or "whole track") end
    line(C.muted, info)
  end)
  ImGui.EndGroup(ctx)

  -- ===== Right column: advanced options =====
  if S.adv then
    ImGui.SameLine(ctx, 0, COL_GAP)
    ImGui.BeginGroup(ctx)

    card("##hw", "Hardware outputs", function()
      send_box("##hwlist", hdests, HW_ROWS, (n == 0) and "No tracks selected" or "No hardware outputs", n, true, HW_BOX_H)
      gap(4)
      line(C.dim, "Checked one by one. Never created.")
    end)

    card("##create", "Create sends", function()
      -- greyed when not needed, so the height never changes
      local m = checkbox("##missing", "Create missing sends", S.missing, nil, nil, not partial)
      if partial then S.missing = m end
      if ImGui.IsItemHovered(ctx) then
        ImGui.SetTooltip(ctx, "Add the checked track sends to selected tracks that do not have them")
      end

      gap(10)
      small_label("Add send to")
      gap(4)
      local preview = "None"
      if add_mode == "new" then preview = "New track..."
      elseif add_mode == "track" then
        for _, o in ipairs(others) do if o.guid == add_guid then preview = o.num .. ": " .. o.name end end
      end
      ImGui.BeginDisabled(ctx, n == 0)
      ImGui.SetNextItemWidth(ctx, INNER_W)
      ImGui.SetNextWindowSizeConstraints(ctx, 0, 0, INNER_W + 40, ROW * 12)
      if ImGui.BeginCombo(ctx, "##add", preview) then
        if ImGui.Selectable(ctx, "None", add_mode == "none") then add_mode, add_guid = "none", nil end
        if ImGui.Selectable(ctx, "New track...", add_mode == "new") then
          if add_mode ~= "new" then focus_name = true end
          add_mode, add_guid = "new", nil
        end
        if #others > 0 then ImGui.Separator(ctx) end
        for _, o in ipairs(others) do
          if ImGui.Selectable(ctx, o.num .. ": " .. o.name .. "##" .. o.guid, add_mode == "track" and add_guid == o.guid) then
            add_mode, add_guid = "track", o.guid
          end
        end
        ImGui.EndCombo(ctx)
      end
      ImGui.EndDisabled(ctx)

      -- name field always shown (greyed unless "New track...") so nothing jumps
      gap(10)
      small_label("New track name")
      gap(4)
      ImGui.BeginDisabled(ctx, add_mode ~= "new")
      if focus_name and add_mode == "new" then ImGui.SetKeyboardFocusHere(ctx); focus_name = false end
      ImGui.SetNextItemWidth(ctx, INNER_W)
      local hint = (add_mode == "new") and "Type a name for the new track" or "Pick \"New track...\" above"
      local shown = (add_mode == "new") and new_name or ""
      local _, v = ImGui.InputTextWithHint(ctx, "##newname", hint, shown, ImGui.InputTextFlags_AutoSelectAll)
      if add_mode == "new" then new_name = v end
      ImGui.EndDisabled(ctx)

      local creates = add_mode ~= "none" or (partial and S.missing)
      gap(10)
      small_label("Send point (new sends only)")
      gap(4)
      ImGui.BeginDisabled(ctx, not creates)
      ImGui.SetNextItemWidth(ctx, INNER_W)
      if ImGui.BeginCombo(ctx, "##sendmode", send_mode(S.mode).label) then
        for _, m2 in ipairs(SEND_MODES) do
          if ImGui.Selectable(ctx, m2.label, S.mode == m2.id) then S.mode = m2.id end
        end
        ImGui.EndCombo(ctx)
      end
      ImGui.EndDisabled(ctx)
    end)

    ImGui.EndGroup(ctx)
  end

  -- ===== Footer: heart left, Cancel / OK right =====
  local has_target = false
  for g in pairs(checked) do
    if S.adv or g:sub(1, 3) ~= "HW:" then has_target = true end
  end
  if S.adv and add_mode ~= "none" then has_target = true end
  local can = n > 0 and has_target and (S.cur or S.auto) and (S.vol or S.pan or S.mute)

  local bw, bh = 72, ImGui.GetFrameHeight(ctx)
  kofi_heart(bh)
  ImGui.SameLine(ctx, 12 + total_w - bw * 2 - 8)
  ImGui.PushStyleColor(ctx, ImGui.Col_Button, C.key)
  ImGui.PushStyleColor(ctx, ImGui.Col_ButtonHovered, C.key_hov)
  ImGui.PushStyleColor(ctx, ImGui.Col_ButtonActive, C.key)
  if ImGui.Button(ctx, "Cancel", bw, bh) then finish(false) end
  ImGui.PopStyleColor(ctx, 3)
  ImGui.SameLine(ctx, 0, 8)
  ImGui.BeginDisabled(ctx, not can)
  ImGui.PushStyleColor(ctx, ImGui.Col_Button, C.accent)
  ImGui.PushStyleColor(ctx, ImGui.Col_ButtonHovered, C.accent_hov)
  ImGui.PushStyleColor(ctx, ImGui.Col_ButtonActive, C.accent_act)
  ImGui.PushStyleColor(ctx, ImGui.Col_Text, 0xFFFFFFFF)
  ImGui.PushFont(ctx, f_bold)
  if ImGui.Button(ctx, "OK", bw, bh) then finish(true) end
  ImGui.PopFont(ctx)
  ImGui.PopStyleColor(ctx, 4)
  ImGui.EndDisabled(ctx)

  if ImGui.IsWindowFocused(ctx, ImGui.FocusedFlags_RootAndChildWindows)
     and not ImGui.IsPopupOpen(ctx, "", ImGui.PopupFlags_AnyPopupId)
     and not ImGui.IsAnyItemActive(ctx) then
    if ImGui.IsKeyPressed(ctx, ImGui.Key_Escape) then finish(false)
    elseif can and (ImGui.IsKeyPressed(ctx, ImGui.Key_Enter) or ImGui.IsKeyPressed(ctx, ImGui.Key_KeypadEnter)) then
      finish(true)
    end
  end
end

-- REAPER's main window rectangle in ImGui coordinates (fallback: main viewport).
local function main_rect()
  local main = r.GetMainHwnd()
  if r.JS_Window_GetRect and main then
    local ok, L, T, R, B = r.JS_Window_GetRect(main)
    if ok then
      if ImGui.PointConvertNative then
        local x1, y1 = ImGui.PointConvertNative(ctx, L, T, false)
        local x2, y2 = ImGui.PointConvertNative(ctx, R, B, false)
        return math.min(x1, x2), math.min(y1, y2), math.max(x1, x2), math.max(y1, y2)
      elseif not IS_MAC then
        return L, T, R, B
      end
    end
  end
  local vp = ImGui.GetMainViewport(ctx)
  local vx, vy = ImGui.Viewport_GetWorkPos(vp)
  local vw, vh = ImGui.Viewport_GetWorkSize(vp)
  return vx, vy, vx + vw, vy + vh
end

local MARGIN = 20
local first, user_moved = true, false
local function loop()
  local x1, y1, x2, y2 = main_rect()
  -- Keep the window's centre on REAPER's centre every frame (pivot 0.5, 0.5), so it
  -- grows evenly up and down. Stop once the user drags the window somewhere else.
  if not user_moved then
    ImGui.SetNextWindowPos(ctx, (x1 + x2) / 2, (y1 + y2) / 2, ImGui.Cond_Always, 0.5, 0.5)
  end
  if first then ImGui.SetNextWindowFocus(ctx); first = false end
  -- never taller than REAPER's window; the content scrolls if it does not fit
  ImGui.SetNextWindowSizeConstraints(ctx, 0, 0, 10000, math.max(240, (y2 - y1) - MARGIN * 2))
  push_style()
  ImGui.PushFont(ctx, f_body)
  local flags = ImGui.WindowFlags_AlwaysAutoResize | ImGui.WindowFlags_NoCollapse
              | ImGui.WindowFlags_NoDocking | ImGui.WindowFlags_NoSavedSettings
  local visible, open = ImGui.Begin(ctx, SCRIPT_TITLE, true, flags)
  if visible then
    -- title-bar drag = the user wants it elsewhere
    if not user_moved and ImGui.IsWindowHovered(ctx) and not ImGui.IsAnyItemHovered(ctx)
       and ImGui.IsMouseDragging(ctx, 0) then
      user_moved = true
    end
    draw()
    ImGui.End(ctx)
  end
  ImGui.PopFont(ctx)
  pop_style()
  if not open then finished = true end
  if not finished then r.defer(loop) end
end

load_settings()
for _, k in ipairs(KEYS) do SAVED[k] = S[k] end
for g in S.to:gmatch("[^,]+") do if g:sub(1, 3) ~= "HW:" then checked[g] = true end end
r.defer(loop)
