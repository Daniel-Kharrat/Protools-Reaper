-- Get cursor position
local old_cursor = reaper.GetCursorPosition()

-- Get horizontal scroll position
local view_start, view_end = reaper.GetSet_ArrangeView2(0, false, 0, 0)

-- Find view center
local view_length = view_end - view_start
local view_center = view_start + view_length/2


-- Edit cursor at the project start: zoom in and keep the view at the project start
if old_cursor <= 0.000001 then
  reaper.PreventUIRefresh(1)

  -- View: Zoom in horizontal
  reaper.Main_OnCommand(1012, 0)
  reaper.Main_OnCommand(1012, 0)

  -- Move the view so it starts at the project start (same zoom)
  local new_start, new_end = reaper.GetSet_ArrangeView2(0, false, 0, 0)
  reaper.GetSet_ArrangeView2(0, true, 0, 0, 0, new_end - new_start)

  reaper.PreventUIRefresh(-1)
  reaper.UpdateArrange()

-- Check if edit cursor is in the view
elseif old_cursor < view_end and old_cursor > view_start then
  -- View: Zoom in horizontal
  reaper.Main_OnCommand(1012, 0)
  reaper.Main_OnCommand(1012, 0)
  
else

  reaper.PreventUIRefresh(1)

  -- Move edit cursor to view center
  reaper.SetEditCurPos(view_center, false, false)

  -- View: Zoom in horizontal
  reaper.Main_OnCommand(1012, 0)
  reaper.Main_OnCommand(1012, 0)

  -- Restore cursor position
  reaper.SetEditCurPos(old_cursor, false, false)

  reaper.PreventUIRefresh(-1)
  reaper.UpdateArrange()
  
end
