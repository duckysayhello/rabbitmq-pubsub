# Chạy toàn bộ kịch bản 5 câu hỏi và tự chụp màn hình vào thư mục screenshots\
# Cách chạy: nhấp đúp demo\run_demo.cmd
$ErrorActionPreference = "Continue"
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root
$Shots = Join-Path $Root "screenshots"
New-Item -ItemType Directory -Force $Shots | Out-Null
$Progress = Join-Path $PSScriptRoot "progress.txt"
Set-Content $Progress "" -Encoding UTF8
$env:PYTHONIOENCODING = "utf-8"
$env:PYTHONUTF8 = "1"
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$Host.UI.RawUI.WindowTitle = "Đăng ký (publisher) + kịch bản"

Add-Type @"
using System; using System.Runtime.InteropServices;
public class W {
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr h,int x,int y,int w,int hh,bool r);
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h,IntPtr a,int x,int y,int cx,int cy,uint f);
  [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  [DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr h, int a, out RECT r, int sz);
  public delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr l);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, System.Text.StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  public static IntPtr FindByPids(int[] pids) {
    IntPtr found = IntPtr.Zero;
    EnumWindows(delegate(IntPtr h, IntPtr l) {
      if (!IsWindowVisible(h)) return true;
      uint pid; GetWindowThreadProcessId(h, out pid);
      if (Array.IndexOf(pids, (int)pid) >= 0) { found = h; return false; }
      return true; }, IntPtr.Zero);
    return found;
  }
  public static string ListTitles() {
    var all = new System.Text.StringBuilder();
    EnumWindows(delegate(IntPtr h, IntPtr l) {
      if (!IsWindowVisible(h)) return true;
      var sb = new System.Text.StringBuilder(512); GetWindowText(h, sb, 512);
      uint pid; GetWindowThreadProcessId(h, out pid);
      if (sb.Length > 0) all.AppendLine("    " + pid + " | " + sb.ToString());
      return true; }, IntPtr.Zero);
    return all.ToString();
  }
  public static IntPtr FindByTitle(string part) {
    IntPtr found = IntPtr.Zero;
    EnumWindows(delegate(IntPtr h, IntPtr l) {
      if (!IsWindowVisible(h)) return true;
      var sb = new System.Text.StringBuilder(512); GetWindowText(h, sb, 512);
      if (sb.ToString().Contains(part)) { found = h; return false; }
      return true; }, IntPtr.Zero);
    return found;
  }
}
"@
[void][W]::SetProcessDPIAware()
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$WA = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
$SB = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$LeftW = [int]($WA.Width * 0.42)
$RW = [int](($WA.Width - $LeftW) / 2)
$RH = [int]($WA.Height / 2)
$Me = [W]::GetConsoleWindow()
[void][W]::MoveWindow($Me, $WA.X, $WA.Y, $LeftW, $WA.Height, $true)

$Py = Join-Path $Root ".venv\Scripts\python.exe"
$bd = 'Add-Type -AssemblyName System.Windows.Forms; $f = New-Object Windows.Forms.Form; $f.FormBorderStyle = "None"; $f.WindowState = "Maximized"; $f.BackColor = [Drawing.Color]::FromArgb(24,24,28); $f.ShowInTaskbar = $false; $f.Text = "backdrop"; [Windows.Forms.Application]::Run($f)'
$enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($bd))
$Backdrop = Start-Process powershell -WindowStyle Hidden -ArgumentList "-NoProfile -EncodedCommand $enc" -PassThru
Start-Sleep 2
[void][W]::SetWindowPos($Me, [IntPtr](-1), 0, 0, 0, 0, 0x43); [void][W]::SetWindowPos($Me, [IntPtr](-2), 0, 0, 0, 0, 0x43)
$Subs = @{}

function Step($m) { Write-Host ""; Write-Host $m -ForegroundColor Cyan; Add-Content $Progress "$(Get-Date -Format HH:mm:ss) $m" -Encoding UTF8 }
function Note($m) { Write-Host $m -ForegroundColor Yellow }

function Get-Tree($id) {
  $ids = @($id)
  Get-CimInstance Win32_Process -Filter "ParentProcessId=$id" -ErrorAction SilentlyContinue | ForEach-Object { $ids += Get-Tree $_.ProcessId }
  return $ids
}
function Find-Win($title, $rootId) {
  for ($i = 0; $i -lt 60; $i++) {
    $h = [W]::FindByTitle($title)
    if ($h -ne [IntPtr]::Zero) { return $h }
    $pids = [int[]]@(Get-Tree $rootId)
    $h = [W]::FindByPids($pids)
    if ($h -ne [IntPtr]::Zero) { return $h }
    Start-Sleep -Milliseconds 150
  }
  Add-Content $Progress ("  pids: " + ((Get-Tree $rootId) -join ",") + "`n" + [W]::ListTitles()) -Encoding UTF8
  return [IntPtr]::Zero
}
$script:N = 0
function Start-Sub($key, $title, $slot, $pyargs) {
  $script:N++; $title = "$title  (#$($script:N))"
  $c = $slot % 2; $r = [math]::Floor($slot / 2)
  $x = $WA.X + $LeftW + $c * $RW; $y = $WA.Y + $r * $RH; $w = $RW; $hh = $RH
  if ($slot -eq 8) { $x = $WA.X + $LeftW; $y = $WA.Y + $RH; $w = 2 * $RW }          # cả hàng dưới
  if ($slot -eq 9) { $x = $WA.X + $LeftW; $y = $WA.Y; $w = 2 * $RW; $hh = 2 * $RH }  # cả cột phải
  $cols = [math]::Max(40, [math]::Floor(($w - 50) / 9))
  $cmd = "cmd.exe /k chcp 65001>nul & mode con: cols=$cols lines=3000 & title $title & `"$Py`" -u $pyargs"
  $p = Start-Process conhost.exe -ArgumentList $cmd -WorkingDirectory $Root -PassThru
  $h = Find-Win $title $p.Id
  if ($h -ne [IntPtr]::Zero) {
    [void][W]::MoveWindow($h, $x, $y, $w, $hh, $true)
    [void][W]::SetWindowPos($h, [IntPtr](-1), 0, 0, 0, 0, 0x43)
    [void][W]::SetWindowPos($h, [IntPtr](-2), 0, 0, 0, 0, 0x43)
  } else { Add-Content $Progress "  (không tìm thấy cửa sổ $title)" -Encoding UTF8 }
  $Subs[$key] = [pscustomobject]@{ Id = $p.Id; H = $h }
}
function Kill-Tree($id) {
  Get-CimInstance Win32_Process -Filter "ParentProcessId=$id" -ErrorAction SilentlyContinue | ForEach-Object { Kill-Tree $_.ProcessId }
  Stop-Process -Id $id -Force -ErrorAction SilentlyContinue
}
function Stop-Sub($key) { if ($Subs.ContainsKey($key)) { Kill-Tree $Subs[$key].Id; $Subs.Remove($key) } }
function Stop-All { foreach ($k in @($Subs.Keys)) { Stop-Sub $k } }

function Snap($name) {
  Start-Sleep -Seconds 2
  $hs = @($Me) + @($Subs.Values | ForEach-Object { $_.H } | Where-Object { $_ -ne [IntPtr]::Zero })
  foreach ($h in $hs) { [void][W]::SetWindowPos($h, [IntPtr](-1), 0, 0, 0, 0, 0x43) }
  Start-Sleep -Milliseconds 700
  # chỉ chụp vùng bao quanh các cửa sổ terminal liên quan
  $L = [int]::MaxValue; $T = [int]::MaxValue; $R = [int]::MinValue; $B = [int]::MinValue
  foreach ($h in $hs) {
    $rc = New-Object W+RECT
    [void][W]::DwmGetWindowAttribute($h, 9, [ref]$rc, 16)
    if ($rc.L -lt $L) { $L = $rc.L }; if ($rc.T -lt $T) { $T = $rc.T }
    if ($rc.R -gt $R) { $R = $rc.R }; if ($rc.B -gt $B) { $B = $rc.B }
  }
  $bmp = New-Object System.Drawing.Bitmap ($R - $L), ($B - $T)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.CopyFromScreen($L, $T, 0, 0, $bmp.Size)
  $bmp.Save((Join-Path $Shots "$name.png"), [System.Drawing.Imaging.ImageFormat]::Png)
  $g.Dispose(); $bmp.Dispose()
  foreach ($h in $hs) { [void][W]::SetWindowPos($h, [IntPtr](-2), 0, 0, 0, 0, 0x43) }
  Add-Content $Progress "$(Get-Date -Format HH:mm:ss)   anh: $name.png" -Encoding UTF8
}

function Pub { Write-Host "> python publisher_dang_ky.py $args" -ForegroundColor DarkGray; & $Py publisher_dang_ky.py @args }
function Rmq { docker exec rabbit rabbitmqctl -q @args 2>$null }
function Show-Queues {
  Write-Host "> rabbitmqctl list_queues name messages_ready consumers" -ForegroundColor DarkGray
  Rmq list_queues name messages_ready consumers | Out-Host
}
function Last-EventId { (Get-Content (Join-Path $Root "sent_events.jsonl") -Tail 1 | ConvertFrom-Json).event_id }

try {
  # ---------- Chuẩn bị ----------
  Step "CHUẨN BỊ: Docker, RabbitMQ, Python"
  docker info *> $null
  if ($LASTEXITCODE -ne 0) {
    Note "Đang mở Docker Desktop..."
    Start-Process "$env:ProgramFiles\Docker\Docker\Docker Desktop.exe"
    for ($i = 0; $i -lt 100; $i++) { Start-Sleep 3; docker info *> $null; if ($LASTEXITCODE -eq 0) { break } }
  }
  docker info *> $null
  if ($LASTEXITCODE -ne 0) { throw "Docker chưa chạy được" }
  Step "docker pull rabbitmq:4-management"
  docker pull rabbitmq:4-management
  docker rm -f rabbit *> $null
  docker compose down -v *> $null
  docker compose up -d
  Step "Chờ RabbitMQ sẵn sàng"
  $ok = $false
  for ($i = 0; $i -lt 60; $i++) { Start-Sleep 3; docker exec rabbit rabbitmq-diagnostics -q check_running *> $null; if ($LASTEXITCODE -eq 0) { $ok = $true; break } }
  if (!$ok) { docker logs --tail 30 rabbit; throw "RabbitMQ không khởi động được" }
  Start-Sleep 3
  if (!(Test-Path $Py)) {
    Step "Tạo venv"
    py -3 -m venv .venv 2>$null
    if (!(Test-Path $Py)) { python -m venv .venv }
  }
  Step "pip install -r requirements.txt"
  & $Py -m pip install -q --disable-pip-version-check -r requirements.txt
  & $Py -c "import pika; print('pika', pika.__version__)"
  if ($LASTEXITCODE -ne 0) { throw "Không cài được pika" }

  # dọn dữ liệu cũ để kịch bản sạch
  foreach ($q in "q.chung", "q.thong-ke") { Rmq delete_queue $q | Out-Null }
  foreach ($q in "q.email", "q.hoc-phi", "q.tkb", "q.dead-letter") { Rmq purge_queue $q | Out-Null }
  Remove-Item (Join-Path $Root "*_state.json"), (Join-Path $Root "sent_events.jsonl") -ErrorAction SilentlyContinue
  Remove-Item (Join-Path $Shots "*.png") -ErrorAction SilentlyContinue

  # ---------- Câu 1 ----------
  Clear-Host
  Step "CÂU 1: Đăng ký 1 môn - Email, Học phí, TKB có đều nhận không?"
  Start-Sub email "Email - q.email" 0 "sub_email.py"
  Start-Sub hp "Học phí - q.hoc-phi" 1 "sub_hoc_phi.py --reset"
  Start-Sub tkb "TKB - q.tkb" 8 "sub_tkb.py --reset"
  Start-Sleep 5
  Pub SV001 INT3105 3
  Start-Sleep 3
  Snap "cau1"
  Clear-Host
  Step "CÂU 1 (bằng chứng): exchange dang-ky kiểu fanout, gắn với 3 queue"
  Write-Host "> rabbitmqctl list_exchanges name type" -ForegroundColor DarkGray
  Rmq list_exchanges name type | Where-Object { $_ -match "dang-ky|^name" } | Out-Host
  Write-Host "> rabbitmqctl list_bindings source_name destination_name" -ForegroundColor DarkGray
  Rmq list_bindings source_name destination_name | Where-Object { $_ -match "^dang-ky\s|^source" } | Out-Host
  Snap "cau1-bindings"

  # ---------- Câu 2 ----------
  Stop-All; Clear-Host
  Step "CÂU 2: Cả 3 chương trình cùng đọc MỘT hàng đợi (q.chung)"
  Start-Sub email "Email - q.chung" 0 "sub_email.py --queue q.chung"
  Start-Sub hp "Học phí - q.chung" 1 "sub_hoc_phi.py --queue q.chung --reset"
  Start-Sub tkb "TKB - q.chung" 8 "sub_tkb.py --queue q.chung --reset"
  Start-Sleep 5
  Pub SV002 INT1001 3; Start-Sleep 1
  Pub SV002 INT1002 2; Start-Sleep 1
  Pub SV002 INT1003 4
  Start-Sleep 3
  Note "=> Mỗi thông báo chỉ được MỘT chương trình xử lý (chia lần lượt)."
  Snap "cau2"
  Stop-All
  Rmq delete_queue q.chung | Out-Null

  # ---------- Câu 3 ----------
  Clear-Host
  foreach ($q in "q.email", "q.tkb", "q.hoc-phi") { Rmq delete_queue $q | Out-Null }
  Step "CÂU 3a: Học phí dùng hàng đợi TẠM (--temp) -> tắt, đăng ký 5 môn, bật lại"
  Start-Sub hp "Học phí - queue tạm" 9 "sub_hoc_phi.py --temp --reset"
  Start-Sleep 5
  Note "Tắt Học phí..."
  Stop-Sub hp; Start-Sleep 2
  1..5 | ForEach-Object { Pub SV003 "MON0$_" 3 }
  Show-Queues
  Note "Bật lại Học phí (queue tạm mới)..."
  Start-Sub hp "Học phí - queue tạm (bật lại)" 9 "sub_hoc_phi.py --temp"
  Start-Sleep 6
  Note "=> Học phí KHÔNG nhận được thông báo nào: 5 thông báo đã mất."
  Snap "cau3-mat"
  Stop-Sub hp

  Clear-Host
  foreach ($q in "q.email", "q.tkb", "q.hoc-phi") { Rmq delete_queue $q | Out-Null }
  Step "CÂU 3b: Học phí dùng queue DURABLE q.hoc-phi + message persistent + ack thủ công"
  Start-Sub hp "Học phí - q.hoc-phi" 9 "sub_hoc_phi.py --reset"
  Start-Sleep 5
  Note "Tắt Học phí..."
  Stop-Sub hp; Start-Sleep 2
  1..5 | ForEach-Object { Pub SV004 "MON0$_" 3 }
  Start-Sleep 1
  Show-Queues
  Note "=> q.hoc-phi đang giữ 5 message chờ (0 consumer)."
  Snap "cau3-queue-ready"
  Note "Bật lại Học phí..."
  Start-Sub hp "Học phí - q.hoc-phi (bật lại)" 9 "sub_hoc_phi.py"
  Start-Sleep 6
  Show-Queues
  Note "=> Học phí nhận đủ 5 thông báo, tổng 7,500,000 đ."
  Snap "cau3-du-5"

  # ---------- Câu 4 ----------
  Stop-All; Clear-Host
  foreach ($q in "q.email", "q.tkb", "q.hoc-phi") { Rmq purge_queue $q | Out-Null }
  Step "CÂU 4: Thêm Thống kê sĩ số (sub_thong_ke.py) - KHÔNG sửa publisher_dang_ky.py"
  Start-Sub email "Email - q.email" 0 "sub_email.py"
  Start-Sub hp "Học phí - q.hoc-phi" 1 "sub_hoc_phi.py --reset"
  Start-Sub tkb "TKB - q.tkb" 2 "sub_tkb.py --reset"
  Start-Sub tk "Thống kê - q.thong-ke (MỚI)" 3 "sub_thong_ke.py --reset"
  Start-Sleep 6
  Pub SV005 INT3105 3; Start-Sleep 1
  Pub SV006 INT3105 3; Start-Sleep 1
  Pub SV006 INT2208 3
  Start-Sleep 3
  Write-Host "> rabbitmqctl list_bindings (exchange dang-ky)" -ForegroundColor DarkGray
  Rmq list_bindings source_name destination_name | Where-Object { $_ -match "^dang-ky\s" } | Out-Host
  Snap "cau4"

  # ---------- Câu 5 ----------
  Stop-All; Clear-Host
  Rmq purge_queue q.hoc-phi | Out-Null
  Step "CÂU 5a: Gửi lại 1 thông báo - Học phí KHÔNG idempotent"
  Start-Sub hp "Học phí - KHÔNG idempotent" 9 "sub_hoc_phi.py --reset --no-idempotent"
  Start-Sleep 5
  Pub SV007 INT2208 3; Start-Sleep 1
  $id = Last-EventId
  Pub --resend $id
  Start-Sleep 3
  Note "=> Học phí bị cộng 2 lần: 3,000,000 đ thay vì 1,500,000 đ."
  Snap "cau5-cong-2-lan"
  Stop-Sub hp

  Clear-Host
  Rmq purge_queue q.hoc-phi | Out-Null
  Step "CÂU 5b: Gửi lại 1 thông báo - Học phí idempotent theo event_id"
  Start-Sub hp "Học phí - idempotent" 9 "sub_hoc_phi.py --reset"
  Start-Sleep 5
  Pub SV008 INT2208 3; Start-Sleep 1
  $id = Last-EventId
  Pub --resend $id
  Start-Sleep 3
  Note "=> Bản trùng bị bỏ qua, tổng vẫn 1,500,000 đ."
  Snap "cau5-idempotent"

  # ---------- Thêm: dead-letter ----------
  Clear-Host
  Step "THÊM: message hỏng -> q.dead-letter"
  Pub --bad
  Start-Sleep 3
  Show-Queues
  Snap "them-dead-letter"
  Stop-All
  Step "XONG - ảnh đã lưu trong thư mục screenshots"
}
catch {
  Step "LỖI: $_"
}
finally {
  Stop-Process -Id $Backdrop.Id -Force -ErrorAction SilentlyContinue
  Add-Content $Progress "DONE" -Encoding UTF8
}
