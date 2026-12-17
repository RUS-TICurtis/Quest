param(
  [int]$MaxLines = 500
)

$root = (Get-Location).Path
$offenders = Get-ChildItem -Path "lib" -Recurse -Filter "*.dart" |
  Where-Object { $_.Name -notlike "*.g.dart" -and $_.Name -notlike "*.freezed.dart" } |
  ForEach-Object {
    $count = (Get-Content $_.FullName).Count
    if ($count -gt $MaxLines) {
      [PSCustomObject]@{
        Lines = $count
        File  = $_.FullName.Replace("$root\", "")
      }
    }
  } | Sort-Object Lines -Descending

if ($offenders.Count -eq 0) {
  Write-Host "All Dart files in lib/ are <= $MaxLines lines." -ForegroundColor Green
  exit 0
}

Write-Host "Files exceeding $MaxLines lines ($($offenders.Count) total):" -ForegroundColor Yellow
$offenders | Format-Table -AutoSize
exit 0
