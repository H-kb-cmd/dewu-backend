# Usage: .\test-cancel.ps1
# Runs the cancel-order test suite against a running instance on port 8080.
# The order number is fetched from MySQL automatically - no manual copy needed.
# Password is read from application.properties, same as db.ps1.

$root = $PSScriptRoot

$props = Join-Path $root "src\main\resources\application.properties"
if (-not (Test-Path $props)) {
    Write-Host "application.properties not found: $props" -ForegroundColor Red
    exit 1
}
$hit = Select-String -Path $props -Pattern '^\s*spring\.datasource\.password\s*=' | Select-Object -First 1
if ($null -eq $hit) {
    Write-Host "spring.datasource.password not found" -ForegroundColor Red
    exit 1
}
$dbPass = ($hit.Line -split '=', 2)[1].Trim()

# MYSQL_PWD avoids the "password on command line" warning on stderr.
function Invoke-Sql {
    param([string]$Sql)
    $tmp = Join-Path $root "_tmp_query.sql"
    Set-Content -Path $tmp -Value $Sql -Encoding ASCII

    docker cp $tmp mysql-comment:/tmp/_q.sql 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Host "docker cp failed - is container mysql-comment running?" -ForegroundColor Red
        Remove-Item $tmp -Force -ErrorAction SilentlyContinue
        return ""
    }

    $out = docker exec -e "MYSQL_PWD=$dbPass" mysql-comment mysql -uroot -N --default-character-set=utf8mb4 -e "source /tmp/_q.sql" 2>&1
    $code = $LASTEXITCODE
    Remove-Item $tmp -Force -ErrorAction SilentlyContinue
    if ($code -ne 0) {
        Write-Host "SQL failed: $out" -ForegroundColor Red
        return ""
    }
    return $out
}

$base = "http://localhost:8080/api/order/cancel"

Write-Host "=== cancel order test ===" -ForegroundColor Cyan
Write-Host ""

$waitPay = (Invoke-Sql "select order_number from dewudb.``order`` where status='WAIT_BUYER_PAY' limit 1;" | Select-Object -First 1)
if ([string]::IsNullOrWhiteSpace($waitPay)) {
    Write-Host "No WAIT_BUYER_PAY order found. Create one first via POST /api/order/add" -ForegroundColor Yellow
    exit 1
}
$waitPay = $waitPay.Trim()
Write-Host "target order: $waitPay" -ForegroundColor Cyan

$paid = (Invoke-Sql "select order_number from dewudb.``order`` where status='TRADE_PAID_SUCCESS' limit 1;" | Select-Object -First 1)
if ($null -eq $paid) { $paid = "" } else { $paid = $paid.Trim() }

$stockBefore = (Invoke-Sql "select stock from dewudb.product_detail where id=(select product_detail_id from dewudb.``order`` where order_number='$waitPay') limit 1;" | Select-Object -First 1)
if ($null -eq $stockBefore) { $stockBefore = "unknown" } else { $stockBefore = $stockBefore.Trim() }
Write-Host "stock before cancel: $stockBefore" -ForegroundColor Cyan

function Show-Case {
    param([string]$Title, [string]$Url)
    Write-Host ""
    Write-Host "[$Title]" -ForegroundColor Green
    Write-Host "  url: $Url" -ForegroundColor DarkGray
    curl.exe -sS -X POST $Url
    Write-Host ""
}

Show-Case "1 normal cancel (expect isSuccess true, TRADE_CLOSED)" "${base}?orderNumber=$waitPay"
Show-Case "2 cancel again (expect idempotent, still success)" "${base}?orderNumber=$waitPay"
Show-Case "3 order not exist (expect code 404)" "${base}?orderNumber=NOT_EXIST_123"
Show-Case "4 empty order number (expect code 400)" "${base}?orderNumber="

if (-not [string]::IsNullOrWhiteSpace($paid)) {
    Show-Case "5 cancel paid order (expect code 400, status not allowed)" "${base}?orderNumber=$paid"
} else {
    Write-Host ""
    Write-Host "[5 skipped] no TRADE_PAID_SUCCESS order found" -ForegroundColor Yellow
}

$stockAfter = (Invoke-Sql "select stock from dewudb.product_detail where id=(select product_detail_id from dewudb.``order`` where order_number='$waitPay') limit 1;" | Select-Object -First 1)
if ($null -eq $stockAfter) { $stockAfter = "unknown" } else { $stockAfter = $stockAfter.Trim() }
Write-Host ""
Write-Host "[6 stock after cancel] $stockAfter" -ForegroundColor Cyan
Write-Host "expected: $stockBefore (must be unchanged)" -ForegroundColor DarkGray
