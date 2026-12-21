# Two real programs on this PC play the demo's game over UDP, three matches at the same time (a good, a bad and a terrible network).
# In each match both must end with the same checksum. First build with run_windows.ps1 -Work <folder>.
#   powershell -ExecutionPolicy Bypass -File tools\windows\net_test.ps1 -Work <folder> [-Frames 1800]
# One side only, against another computer:  -One "player=1 peer=192.0.2.10:7810 lag=40"
param([Parameter(Mandatory = $true)][string]$Work, [int]$Frames = 1800, [int]$Seconds = 120, [string]$One = '')
$out = "$Work\out"; $bin = "$Work\bin"; $save = Join-Path $env:LOCALAPPDATA 'GMRollback'
$rt = (Get-ChildItem 'C:\ProgramData\GameMakerStudio2\Cache\runtimes' -Directory -Filter 'runtime-*' | Sort-Object { [version]($_.Name -replace 'runtime-', '') } -Descending | Select-Object -First 1).FullName
$runner = Join-Path $rt 'windows\x64\Runner.exe'
Remove-Item "$save\gmrollback_net_*", "$out\gmrollback_net_*" -Force -ErrorAction SilentlyContinue
$script:all = @()
function Start-Game([string]$Settings) {
    $script:all += Start-Process -FilePath $runner -ArgumentList "-game `"$bin\data.win`" net=udp frames=$Frames $Settings" -WorkingDirectory $bin -PassThru -RedirectStandardOutput "$out\net_$($script:all.Count).log"
}
function Start-Pair([string]$Tag, [int]$Port, [string]$Network) { Start-Game "tag=$Tag player=0 port=$Port $Network"; Start-Game "tag=$Tag player=1 peer=127.0.0.1:$Port $Network" }
if ($One) { Start-Game $One }
else { Start-Pair good 7811 ''; Start-Pair bad 7812 'lag=40 jitter=30 loss=0.1'; Start-Pair terrible 7813 'lag=80 jitter=60 loss=0.25' }
$end = (Get-Date).AddSeconds($Seconds)
foreach ($p in $script:all) { $left = [int][Math]::Max(0, ($end - (Get-Date)).TotalMilliseconds); if (-not $p.WaitForExit($left)) { $p.Kill(); 'TIMEOUT' } }
Copy-Item "$save\gmrollback_net_*" $out -Force -ErrorAction SilentlyContinue
$files = @(Get-ChildItem $out -Filter 'gmrollback_net_*.txt')
foreach ($f in $files) { "--- $($f.Name)"; Get-Content $f.FullName }
if ($One) { exit 0 }
$good = $files.Count -eq 6
foreach ($t in 'good', 'bad', 'terrible') { if ((Get-Content "$out\gmrollback_net_${t}0.txt" -TotalCount 1) -ne (Get-Content "$out\gmrollback_net_${t}1.txt" -TotalCount 1)) { $good = $false } }
foreach ($f in $files) { if (-not (Select-String -Path $f.FullName -Pattern 'RESULT=PASS' -Quiet)) { $good = $false } }
if ($good) { 'NET TEST PASS' } else { 'NET TEST FAIL'; exit 1 }
