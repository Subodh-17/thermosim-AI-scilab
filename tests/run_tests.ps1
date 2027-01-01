# Runs every test file in its own Scilab, four at a time: powershell -ExecutionPolicy Bypass -File tests\run_tests.ps1
param([string]$Scilab = (Get-ChildItem 'C:\Program Files\scilab-*\bin\WScilex-cli.exe' | Sort-Object FullName | Select-Object -Last 1).FullName, [string[]]$Skip = @())
if (-not $Scilab) { Write-Error 'Scilab not found; pass -Scilab <path to WScilex-cli.exe>'; exit 2 }
$jobs = @(); $failed = 0
foreach ($t in Get-ChildItem "$PSScriptRoot\test_*.sce" | Where-Object { $_.BaseName -notin $Skip }) {
    while (@($jobs | Where-Object { -not $_.P.HasExited }).Count -ge 4) { Start-Sleep -Milliseconds 300 }
    $out = Join-Path $env:TEMP ("thermosim_" + $t.BaseName + ".txt")
    $p = Start-Process $Scilab -ArgumentList '-nb', '-quit', '-f', "`"$($t.FullName)`"" -RedirectStandardOutput $out -WindowStyle Hidden -PassThru
    $null = $p.Handle   # keeps the exit code readable after the process ends
    $jobs += [pscustomobject]@{ Name = $t.BaseName; P = $p; Out = $out }
}
foreach ($j in $jobs) {
    $done = $j.P.WaitForExit(300000); if (-not $done) { $j.P.Kill() }
    $text = Get-Content $j.Out -Encoding UTF8; $ok = $done -and ($text -contains 'PASSED')
    if ($ok) { "PASS  $($j.Name)  ($(@($text -match '^  ok').Count) checks)" } else { $failed++; "FAIL  $($j.Name)"; $text | Where-Object { $_ -notmatch '^  ok' } | Select-Object -Last 25 }
}
exit $failed
