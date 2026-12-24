param(
    [int]$MaxLines = 650,
    [int]$WarnLines = 450,
    [string]$TargetPath = "lib"
)

$violations = @()
$warnings = @()

Get-ChildItem -Path $TargetPath -Recurse -Filter "*.dart" |
    Where-Object { $_.Name -notmatch '\.(g|freezed)\.dart$' } |
    ForEach-Object {
        $count = (Get-Content $_.FullName | Measure-Object -Line).Lines
        $rel = $_.FullName.Replace((Get-Location).Path + '\', '')
        if ($count -gt $MaxLines) {
            $violations += [PSCustomObject]@{ Lines = $count; File = $rel }
        } elseif ($count -ge $WarnLines) {
            $warnings += [PSCustomObject]@{ Lines = $count; File = $rel }
        }
    }

if ($warnings.Count -gt 0) {
    Write-Host "`n[WARN] Files >= $WarnLines lines (plan extraction):" -ForegroundColor Yellow
    $warnings | Sort-Object Lines -Descending | Format-Table -AutoSize
}

if ($violations.Count -gt 0) {
    Write-Host "`n[FAIL] Files exceeding $MaxLines-line ceiling:" -ForegroundColor Red
    $violations | Sort-Object Lines -Descending | Format-Table -AutoSize
    exit 1
}

Write-Host "`n[OK] All checked Dart files are within the $MaxLines-line ceiling." -ForegroundColor Green
exit 0
