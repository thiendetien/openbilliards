# Nguồn âm thanh

- `cue-*`, `cushion-*`, `pocket-*`: xử lý từ các bản thu của dự án gốc trong
  `web/assets/sfx/` (tự thu cho dự án, không có âm thanh của bên thứ ba, giấy phép MIT của
  repo; xem `web/assets/sfx/CREDITS.md`).
- `ui-*`: chọn và cắt bằng `game/tools/ui_sfx.py` từ các gói CC0 trên OpenGameArt (không bắt buộc ghi tên, ghi để
  biết nguồn): Kenney "Interface Sounds", "51 UI sound effects", "54 Casino sound effects", "50 RPG sound effects",
  "85 Short music jingles"; "100 CC0 SFX"; "UI sound effects (button clicks, user feedback, notifications)";
  "Win Jingle". `ui-rack` ghép từ các `click-*` của mình.
- `click-*`, `break-*`, `roll`, `thud`: tự tổng hợp bằng `game/tools/condition_sfx.py`.
